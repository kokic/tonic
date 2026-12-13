///|
/// Text uses the same #1..#9 templates as string macros. Tokens are already
/// substituted, in source order, and keep their original locations.
pub(all) enum MacroReplacement {
  Text(String)
  Tokens(Array[Token])
}

///|
priv enum ExpansionStep {
  NotExpanded
  Expanded
}

///|
pub type MacroHandler = (MacroContext) -> MacroReplacement raise ParseFailure

///|
struct MacroContext {
  settings : Settings
  mut expansion_count : Int32
  lexer : Lexer
  macros : Namespace[MacroDefinition]
  stack : Array[Token]
  mut mode : Mode
  report_nonstrict : LexerReporter
  functions : FunctionRegistry
  math_symbol_group : MathSymbolGroupResolver
  macro_reporter : MacroReporter
}

///|
fn MacroContext::make(
  input : String,
  settings : Settings,
  functions : FunctionRegistry,
) -> MacroContext {
  let report_nonstrict : LexerReporter = (code, message) => {
    settings.report_nonstrict(code, message, None)
  }
  {
    settings,
    expansion_count: 0,
    lexer: Lexer::make(input, report_nonstrict~),
    macros: Namespace::make(
      builtin_macro_definitions,
      settings.dynamic_macros.map((_, handler) => Dynamic(handler)),
      settings.macro_definitions(),
    ),
    stack: [],
    mode: Math,
    report_nonstrict,
    functions,
    math_symbol_group: default_math_symbol_group,
    macro_reporter: default_macro_reporter,
  }
}

///|
pub fn MacroContext::mode(self : MacroContext) -> Mode {
  self.mode
}

///|
/// Reads one unexpanded argument in source order, without its outer braces.
pub fn MacroContext::consume_macro_arg(
  self : MacroContext,
) -> Array[Token] raise ParseFailure {
  self.consume_arg([]).tokens
}

///|
fn MacroContext::begin_group(self : MacroContext) -> Unit {
  self.macros.begin_group()
}

///|
fn MacroContext::end_group(self : MacroContext) -> Unit raise ParseFailure {
  self.macros.end_group()
}

///|
fn MacroContext::end_groups(self : MacroContext) -> Unit {
  self.macros.end_groups()
}

///|
pub fn MacroContext::peek_raw(self : MacroContext) -> Token raise ParseFailure {
  if self.stack.is_empty() {
    let token = self.lexer.lex()
    self.stack.push(token)
    token
  } else {
    guard self.stack.last() is Some(token) else {
      raise InternalInvariant(message="Empty token stack")
    }
    token
  }
}

///|
pub fn MacroContext::next_raw(self : MacroContext) -> Token raise ParseFailure {
  let _ = self.peek_raw()
  guard self.stack.pop() is Some(token) else {
    raise InternalInvariant(message="Empty token stack")
  }
  token
}

///|
pub fn MacroContext::push_raw(self : MacroContext, token : Token) -> Unit {
  self.stack.push(token)
}

///|
fn MacroContext::push_tokens(
  self : MacroContext,
  tokens : Array[Token],
) -> Unit {
  // Only the expansion stack is reversed; every API uses source order.
  tokens.rev_each(token => self.stack.push(token))
}

///|
pub fn MacroContext::consume_spaces_raw(
  self : MacroContext,
) -> Unit raise ParseFailure {
  for ;; {
    let token = self.peek_raw()
    guard token.text == " " else { break }
    guard self.stack.pop() is Some(_) else {
      raise InternalInvariant(message="Empty token stack")
    }
    continue
  }
}

///|
fn MacroContext::scan_argument(
  self : MacroContext,
  optional : Bool,
) -> Token? raise ParseFailure {
  guard optional else {
    let arg = self.consume_arg([])
    Some(self.push_argument_job(arg.start, arg))
  }
  self.consume_spaces_raw()
  guard self.peek_raw().text == "[" else { None }
  let start = self.next_raw()
  Some(self.push_argument_job(start, self.consume_arg(["]"])))
}

///|
fn MacroContext::push_argument_job(
  self : MacroContext,
  start : Token,
  arg : MacroArgument,
) -> Token {
  self.push_raw(Token::make("EOF", loc?=arg.end.loc))
  self.push_tokens(arg.tokens)
  start.range(arg.end, "")
}

///|
/// An empty delimiter consumes one token or balanced group, skipping spaces.
/// Delimiters match at depth zero, except `{` just inside the group it opens.
fn MacroContext::consume_arg(
  self : MacroContext,
  delimiters : ArrayView[String],
) -> MacroArgument raise ParseFailure {
  if delimiters.is_empty() {
    self.consume_spaces_raw()
  }
  let start = self.peek_raw()
  let tokens : Array[Token] = []
  let mut depth = 0
  let end = for remaining = delimiters {
    let token = self.next_raw()
    tokens.push(token)
    match token.text {
      "{" => depth += 1
      "}" if depth == 0 =>
        raise InvalidArgument(message="Extra }", loc=token.loc)
      "}" => depth -= 1
      "EOF" => {
        let expected = remaining.get(0).unwrap_or("}")
        raise InvalidArgument(
          message="Unexpected end of input in a macro argument, expected '\{expected}'",
          loc=token.loc,
        )
      }
      _ => ()
    }
    match remaining {
      [] if depth == 0 => break token
      [expected, .. rest] if token.text == expected &&
        (depth == 0 || (depth == 1 && expected == "{")) => {
        guard rest.is_empty() else { continue rest }
        tokens.truncate(tokens.length() - delimiters.length())
        break token
      }
      _ => continue delimiters
    }
  }
  let tokens = match tokens {
    [{ text: "{", .. }, .. inner, { text: "}", .. }] => inner.to_owned()
    _ => tokens
  }
  { start, end, tokens, }
}

///|
fn MacroContext::consume_args(
  self : MacroContext,
  num_args : Int32,
  delimiters : Array[Array[String]]?,
) -> Array[Array[Token]] raise ParseFailure {
  guard delimiters is Some(values) else {
    let args : Array[Array[Token]] = []
    for _ in 0..<num_args {
      args.push(self.consume_macro_arg())
    }
    return args
  }
  guard values.length() == num_args + 1 else {
    raise InvalidArgument(
      message="The length of delimiters doesn't match the number of args!",
      loc=None,
    )
  }
  guard values is [prefix, .. parameters] else { [] }
  for expected in prefix {
    let token = self.next_raw()
    guard token.text == expected else {
      raise InvalidArgument(
        message="Use of the macro doesn't match its definition",
        loc=token.loc,
      )
    }
  }
  [
    for delimiter in parameters => self.consume_arg(delimiter[:]).tokens
  ]
}

///|
fn MacroContext::count_expansion(
  self : MacroContext,
  amount : Int32,
) -> Unit raise ParseFailure {
  self.expansion_count = self.expansion_count + amount
  if self.expansion_count > self.settings.max_expand {
    raise TooManyExpansions(limit=self.settings.max_expand)
  }
}

///|
fn placeholder_number(digit : Char) -> Int32? {
  guard digit is '1'..<='9' else { None }
  Some(digit.to_int() - '0')
}

///|
/// Substitutes `#1`..`#9` placeholders in a macro body with the consumed
/// arguments. `##` is an escaped placeholder. Raises when a placeholder
/// is incomplete, unnumbered, or references a missing argument.
fn substitute_macro_arguments(
  tokens : Array[Token],
  args : Array[Array[Token]],
) -> Array[Token] raise ParseFailure {
  let output : Array[Token] = []
  for rest = tokens[:] {
    guard rest is [token, .. tail] else { break output }
    guard token.text == "#" else {
      output.push(token)
      continue tail
    }
    guard tail is [next, .. tail] else {
      raise InvalidArgument(
        message="Incomplete placeholder at end of macro body",
        loc=token.loc,
      )
    }
    if next.text == "#" {
      output.push(next)
    } else {
      guard next.text is [digit] && placeholder_number(digit) is Some(number) &&
        args.get(number - 1) is Some(argument) else {
        raise InvalidArgument(
          message="Not a valid argument number",
          loc=next.loc,
        )
      }
      output.append(argument)
    }
    continue tail
  }
}

///|
fn MacroContext::expand_once(
  self : MacroContext,
  expandable_only~ : Bool = false,
) -> ExpansionStep raise ParseFailure {
  let top_token = self.next_raw()
  let expansion = if top_token.noexpand {
    None
  } else {
    self.get_expansion(top_token.text, expandable_only)
  }
  match expansion {
    None =>
      if expandable_only &&
        top_token.text.length() > 0 &&
        top_token.text[0] == '\\' &&
        !self.is_defined(top_token.text) {
        raise UndefinedControlSequence(name=top_token.text, loc=None)
      } else {
        self.push_raw(top_token)
        NotExpanded
      }
    Some(value) => {
      let args = self.consume_args(value.num_args, value.delimiters)
      let tokens = if value.num_args == 0 {
        value.tokens
      } else {
        substitute_macro_arguments(value.tokens, args)
      }
      self.push_tokens(tokens)
      Expanded
    }
  }
}

///|
fn MacroContext::expand_after_future(
  self : MacroContext,
) -> Token raise ParseFailure {
  let _ = self.expand_once()
  self.peek_raw()
}

///|
fn MacroContext::expand_next_token(
  self : MacroContext,
) -> Token raise ParseFailure {
  for ;; {
    match self.expand_once() {
      Expanded => continue
      NotExpanded => {
        guard self.stack.pop() is Some(token) else {
          raise InternalInvariant(message="Empty token stack")
        }
        break if token.treat_as_relax {
          { ..token, text: "\\relax", }
        } else {
          token
        }
      }
    }
  }
}

///|
/// A macro may look ahead beyond the last supplied token. Give it a private
/// input ending at EOF, but keep the caller's definitions and expansion limit.
pub fn MacroContext::expand_tokens(
  self : MacroContext,
  tokens : Array[Token],
) -> Array[Token] raise ParseFailure {
  let nested = {
    ..self,
    stack: tokens.rev(),
    lexer: { ..self.lexer, input: "", offset: 0, },
  }
  defer {
    self.expansion_count = nested.expansion_count
  }
  let output : Array[Token] = []
  while !nested.stack.is_empty() {
    match nested.expand_once(expandable_only=true) {
      Expanded => ()
      NotExpanded => {
        let token = nested.next_raw()
        if token.text == "EOF" {
          break
        }
        if token.treat_as_relax {
          output.push({ ..token, noexpand: false, treat_as_relax: false, })
        } else {
          output.push(token)
        }
      }
    }
  }
  nested.count_expansion(output.length())
  output
}

///|
fn MacroContext::expand_macro(
  self : MacroContext,
  name : String,
) -> Array[Token]? raise ParseFailure {
  if self.get_macro(name) is None {
    None
  } else {
    Some(self.expand_tokens([Token::make(name)]))
  }
}

///|
fn MacroContext::expand_macro_as_text(
  self : MacroContext,
  name : String,
) -> String? raise ParseFailure {
  self.expand_macro(name).map(tokens_to_text)
}

///|
fn inferred_argument_count(expansion : String) -> Int32 {
  let seen = FixedArray::make(9, false)
  for rest = expansion[:] {
    // Consume the pair together so `##` cannot start another placeholder.
    guard rest.split_once("#") is Some((_, [ch, .. tail])) else { break }
    if placeholder_number(ch) is Some(number) {
      seen[number - 1] = true
    }
    continue tail
  }
  seen.search(false).unwrap_or(9)
}

///|
fn MacroContext::lex_macro_body(
  self : MacroContext,
  expansion : String,
) -> MacroExpansion raise ParseFailure {
  let lexer = Lexer::make(expansion, report_nonstrict=self.report_nonstrict)
  let tokens : Array[Token] = []
  for ;; {
    let token = lexer.lex()
    if token.text == "EOF" {
      break MacroExpansion::make(
        tokens,
        num_args=inferred_argument_count(expansion),
      )
    } else {
      tokens.push(token)
      continue
    }
  }
}

///|
pub fn MacroContext::get_macro(
  self : MacroContext,
  name : String,
) -> MacroDefinition? {
  self.macros.get(name)
}

///|
fn MacroContext::get_expansion(
  self : MacroContext,
  name : String,
  expandable_only : Bool,
) -> MacroExpansion? raise ParseFailure {
  if name.length() == 1 && self.lexer.catcode(name) is Some(code) && code != 13 {
    return None
  }
  guard self.get_macro(name) is Some(definition) else { return None }
  if expandable_only && definition is Expansion({ unexpandable: true, .. }) {
    return None
  }
  // A handler can trigger nested expansion before returning its replacement.
  self.count_expansion(1)
  Some(
    match definition {
      Text(text) => self.lex_macro_body(text)
      Expansion(value) => value
      Dynamic(handler) =>
        match handler(self) {
          Text(text) => self.lex_macro_body(text)
          Tokens(tokens) => MacroExpansion::make(tokens)
        }
    },
  )
}

///|
pub fn MacroContext::is_defined(self : MacroContext, name : String) -> Bool {
  self.get_macro(name) is Some(_) ||
  self.functions.get(name) is Some(_) ||
  is_registered_symbol(name) ||
  is_implicit_command(name)
}

///|
pub fn MacroContext::is_expandable(self : MacroContext, name : String) -> Bool {
  match self.get_macro(name) {
    Some(Expansion(value)) => !value.unexpandable
    Some(_) => true
    None => self.functions.get(name).map_or(false, spec => spec.is_expandable())
  }
}

///|
fn is_implicit_command(name : String) -> Bool {
  name == "^" || name == "_" || name == "\\limits" || name == "\\nolimits"
}
