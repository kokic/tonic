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
  let global = prefix is ("\\global" | "\\\\globallong")
  match next {
    "\\global" | "\\\\globallong" | "\\gdef" | "\\xdef" => Some(next)
    "\\long" => Some(if global { "\\\\globallong" } else { next })
    "\\def" => Some(if global { "\\gdef" } else { next })
    "\\edef" => Some(if global { "\\xdef" } else { next })
    "\\let" => Some(if global { "\\\\globallet" } else { next })
    "\\futurelet" => Some(if global { "\\\\globalfuture" } else { next })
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
  let (delimiters, insert) = scan_definition_parameters(context.parser)
  let tokens = expand_definition_body(context, insert)
  let num_args = delimiters.length() - 1
  let definition = MacroExpansion::make(tokens, num_args~, delimiters~)
  context.parser.set_macro(
    name,
    Some(Expansion(definition)),
    global=context.func_name is ("\\gdef" | "\\xdef"),
  )
  internal_node(context)
}

///|
/// The prefix occupies slot zero; each `#n` opens slot n for its delimiter.
/// In `#{`, the brace ends the delimiter and still opens the macro body.
fn scan_definition_parameters(
  parser : Parser,
) -> (Array[Array[String]], Token?) raise ParseFailure {
  let delimiters : Array[Array[String]] = [[]]
  while parser.peek_raw().text != "{" {
    let token = parser.next_raw()
    guard token.text != "EOF" else {
      raise InvalidArgument(
        message="Expected a macro definition",
        loc=token.loc,
      )
    }
    let delimiter = delimiters[delimiters.length() - 1]
    guard token.text == "#" else {
      delimiter.push(token.text)
      continue
    }
    let next = parser.peek_raw()
    if next.text == "{" {
      delimiter.push("{")
      return (delimiters, Some(next))
    }
    let number = parser.next_raw()
    guard number.text is [digit] && placeholder_number(digit) is Some(index) else {
      raise InvalidArgument(
        message="Invalid argument number \"\{number.text}\"",
        loc=number.loc,
      )
    }
    guard index == delimiters.length() else {
      raise InvalidArgument(
        message="Argument number \"\{number.text}\" out of order",
        loc=number.loc,
      )
    }
    delimiters.push([])
  }
  (delimiters, None)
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
  if context.func_name is ("\\edef" | "\\xdef") {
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
  let token = parser.next_raw()
  guard token.text == "=" else { token }
  let rhs = parser.next_raw()
  if rhs.text == " " {
    parser.next_raw()
  } else {
    rhs
  }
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
      Expansion(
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
