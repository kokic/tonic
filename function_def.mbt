///|
fn internal_node(context : FunctionContext) -> ParseNode {
  Internal(mode=context.parser.mode)
}

///|
fn check_control_sequence(token : Token) -> String raise ParseFailure {
  match token.text {
    "\\" | "{" | "}" | "$" | "&" | "#" | "^" | "_" | "EOF" =>
      raise InvalidArgument(
        message="Expected a control sequence",
        loc=token.loc,
      )
    name => name
  }
}

///|
fn macro_prefix_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\global", "\\long", "\\\\globallong"],
    0,
    allowed_in_text=true,
    handler=macro_prefix_handler,
  )
}

///|
fn prefixed_macro_name(prefix : String, next : String) -> String? {
  let global = prefix == "\\global" || prefix == "\\\\globallong"
  match next {
    "\\global" => Some("\\global")
    "\\long" => Some(if global { "\\\\globallong" } else { "\\long" })
    "\\\\globallong" => Some("\\\\globallong")
    "\\def" => Some(if global { "\\gdef" } else { "\\def" })
    "\\gdef" => Some("\\gdef")
    "\\edef" => Some(if global { "\\xdef" } else { "\\edef" })
    "\\xdef" => Some("\\xdef")
    "\\let" => Some(if global { "\\\\globallet" } else { "\\let" })
    "\\futurelet" =>
      Some(if global { "\\\\globalfuture" } else { "\\futurelet" })
    _ => None
  }
}

///|
fn macro_prefix_handler(
  context : FunctionContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  context.parser.consume_spaces_raw()
  let token = context.parser.next_raw()
  guard prefixed_macro_name(context.func_name, token.text) is Some(name) else {
    raise InvalidArgument(
      message="Invalid token after macro prefix",
      loc=token.loc,
    )
  }
  context.parser.parse_prefixed_function(name)
}

///|
fn definition_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\def", "\\gdef", "\\edef", "\\xdef"],
    0,
    allowed_in_text=true,
    primitive=true,
    handler=definition_handler,
  )
}

///|
fn definition_handler(
  context : FunctionContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let name = check_control_sequence(context.parser.next_raw())
  let (delimiters, count, insert) = scan_definition_parameters(context.parser)
  let tokens = expand_definition_body(context, insert)
  let definition = MacroDefinition::expansion(
    MacroExpansion::make(tokens, num_args=count, delimiters~),
  )
  context.parser.set_macro(
    name,
    Some(definition),
    global=context.func_name == "\\gdef" || context.func_name == "\\xdef",
  )
  internal_node(context)
}

///|
/// Scans the `#1`/`#2`/... parameter declarations between the macro name and
/// the opening body brace. Returns the per-parameter delimiter tokens, the
/// number of parameters, and the `{` token to insert before the body (for
/// `\def\foo#{...}`).
fn scan_definition_parameters(
  parser : Parser,
) -> (Array[Array[String]], Int32, Token?) raise ParseFailure {
  let delimiters : Array[Array[String]] = [[]]
  let mut count = 0
  let mut insert : Token? = None
  while parser.peek_raw().text != "{" {
    let token = parser.next_raw()
    if token.text == "#" {
      let next = parser.peek_raw()
      if next.text == "{" {
        delimiters[count].push("{")
        insert = Some(next)
        break
      }
      let number = parser.next_raw()
      guard is_definition_arg_number(number) else {
        raise InvalidArgument(
          message="Invalid argument number \"\{number.text}\"",
          loc=number.loc,
        )
      }
      guard number.text[0].to_int() - ('0' : UInt16).to_int() == count + 1 else {
        raise InvalidArgument(
          message="Argument number \"\{number.text}\" out of order",
          loc=number.loc,
        )
      }
      count = count + 1
      delimiters.push([])
    } else if token.text == "EOF" {
      raise InvalidArgument(
        message="Expected a macro definition",
        loc=token.loc,
      )
    } else {
      delimiters[count].push(token.text)
    }
  }
  (delimiters, count, insert)
}

///|
fn is_definition_arg_number(token : Token) -> Bool {
  token.text.length() == 1 && token.text[0] >= '1' && token.text[0] <= '9'
}

///|
/// Consumes the macro body, inserting the `{` captured by the parameter scan,
/// and fully expands the body for `\edef`/`\xdef`.
fn expand_definition_body(
  context : FunctionContext,
  insert : Token?,
) -> Array[Token] raise ParseFailure {
  let tokens = context.parser.consume_macro_arg()
  if insert is Some(token) {
    tokens.push(token)
  }
  if context.func_name == "\\edef" || context.func_name == "\\xdef" {
    context.parser.expand_tokens(tokens)
  } else {
    tokens
  }
}

///|
fn let_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\let", "\\\\globallet"],
    0,
    allowed_in_text=true,
    primitive=true,
    handler=let_handler,
  )
}

///|
fn let_rhs(parser : Parser) -> Token raise ParseFailure {
  let mut token = parser.next_raw()
  if token.text == "=" {
    token = parser.next_raw()
    if token.text == " " {
      token = parser.next_raw()
    }
  }
  token
}

///|
fn assign_let(
  context : FunctionContext,
  name : String,
  token : Token,
  global : Bool,
) -> Unit {
  let definition = match context.parser.get_macro(token.text) {
    Some(value) => value
    None =>
      MacroDefinition::expansion(
        MacroExpansion::make(
          [{ ..token, noexpand: true, }],
          unexpandable=!context.parser.is_expandable(token.text),
        ),
      )
  }
  context.parser.set_macro(name, Some(definition), global~)
}

///|
fn let_handler(
  context : FunctionContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let parser = context.parser
  let name = check_control_sequence(parser.next_raw())
  parser.consume_spaces_raw()
  assign_let(
    context,
    name,
    let_rhs(parser),
    context.func_name == "\\\\globallet",
  )
  internal_node(context)
}

///|
fn futurelet_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\futurelet", "\\\\globalfuture"],
    0,
    allowed_in_text=true,
    primitive=true,
    handler=futurelet_handler,
  )
}

///|
fn futurelet_handler(
  context : FunctionContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let parser = context.parser
  let name = check_control_sequence(parser.next_raw())
  let middle = parser.next_raw()
  let token = parser.next_raw()
  assign_let(context, name, token, context.func_name == "\\\\globalfuture")
  parser.push_raw(token)
  parser.push_raw(middle)
  internal_node(context)
}
