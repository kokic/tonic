///|
struct Parser {
  mut mode : Mode
  gullet : MacroContext
  settings : Settings
  function_registry : FunctionRegistry
  environment_registry : EnvironmentRegistry
  tikz_context : TikzContext
  mut next_token : Token?
  mut leftright_depth : Int32
}

///|
fn Parser::make(
  input : String,
  settings : Settings,
  extra_specs~ : Array[FunctionSpec] = [],
  extra_env_specs~ : Array[EnvironmentSpec] = [],
) -> Parser {
  let registry = build_function_registry(extra_specs)
  {
    mode: Math,
    gullet: MacroContext::make(input, settings, registry),
    settings,
    function_registry: registry,
    environment_registry: build_environment_registry(extra_env_specs),
    tikz_context: Outside,
    next_token: None,
    leftright_depth: 0,
  }
}

///|
pub fn parse(
  input : String,
  settings~ : Settings = Default::default(),
  extra_specs~ : Array[FunctionSpec] = [],
  extra_env_specs~ : Array[EnvironmentSpec] = [],
) -> Array[ParseNode] raise ParseFailure {
  let parser = Parser::make(input, settings, extra_specs~, extra_env_specs~)
  parser.gullet.macros.set("\\df@tag", None)
  let body = parser.parse()
  let body = if parser.gullet.macros.get("\\df@tag") is Some(_) {
    guard settings.display_mode else {
      raise InvalidArgument(
        message="\\tag works only in display equations",
        loc=None,
      )
    }
    [Tag(mode=Text, body~, tag=parser.subparse([Token::make("\\df@tag")]))]
  } else {
    body
  }
  parser.gullet.macros.set("\\current@color", None)
  parser.gullet.macros.set("\\color", None)

  guard settings.display_mode else { body }
  [Styling(mode=Math, body~, style=DisplayStyle, reset_font=true)]
}

///|
pub fn Parser::mode(self : Parser) -> Mode {
  self.mode
}

///|
pub fn Parser::settings(self : Parser) -> Settings {
  self.settings
}

///|
pub fn Parser::is_trusted(self : Parser, context : TrustContext) -> Bool {
  self.settings.is_trusted(context)
}

///|
/// Expands macros once for this position. `next` consumes the cached result.
pub fn Parser::peek(self : Parser) -> Token raise ParseFailure {
  match self.next_token {
    Some(token) => token
    None => {
      let token = self.gullet.expand_next_token()
      self.next_token = Some(token)
      token
    }
  }
}

///|
fn Parser::consume(self : Parser) -> Unit {
  self.next_token = None
}

///|
pub fn Parser::next(self : Parser) -> Token raise ParseFailure {
  let token = self.peek()
  self.consume()
  token
}

///|
/// The expander has already advanced past a cached token. Raw access here
/// would skip it, and pushing it back could expand it twice.
fn Parser::raw(self : Parser) -> MacroContext raise ParseFailure {
  if self.next_token is Some(token) {
    raise InvalidArgument(
      message="Consume the expanded lookahead with next() before raw token access",
      loc=token.loc,
    )
  }
  self.gullet
}

///|
pub fn Parser::peek_raw(self : Parser) -> Token raise ParseFailure {
  self.raw().peek_raw()
}

///|
pub fn Parser::next_raw(self : Parser) -> Token raise ParseFailure {
  self.raw().next_raw()
}

///|
pub fn Parser::push_raw(
  self : Parser,
  token : Token,
) -> Unit raise ParseFailure {
  self.raw().push_raw(token)
}

///|
pub fn Parser::consume_spaces_raw(self : Parser) -> Unit raise ParseFailure {
  self.raw().consume_spaces_raw()
}

///|
pub fn Parser::consume_macro_arg(
  self : Parser,
) -> Array[Token] raise ParseFailure {
  self.raw().consume_macro_arg()
}

///|
pub fn Parser::expand_tokens(
  self : Parser,
  tokens : Array[Token],
) -> Array[Token] raise ParseFailure {
  self.gullet.expand_tokens(tokens)
}

///|
pub fn Parser::get_macro(self : Parser, name : String) -> MacroDefinition? {
  self.gullet.get_macro(name)
}

///|
pub fn Parser::set_macro(
  self : Parser,
  name : String,
  definition : MacroDefinition?,
  global~ : Bool = false,
) -> Unit {
  self.gullet.macros.set(name, definition, global~)
}

///|
pub fn Parser::is_expandable(self : Parser, name : String) -> Bool {
  self.gullet.is_expandable(name)
}

///|
pub fn Parser::expect(
  self : Parser,
  text : String,
  consume~ : Bool = true,
) -> Unit raise ParseFailure {
  let token = self.peek()
  guard token.text == text else {
    raise ExpectedToken(expected=text, actual=Diagnostic::from_token(token))
  }
  if consume {
    self.consume()
  }
}

///|
fn Parser::parse(self : Parser) -> Array[ParseNode] raise ParseFailure {
  if !self.settings.global_group {
    self.gullet.begin_group()
  }
  if self.settings.color_is_text_color {
    self.gullet.macros.set(
      "\\color",
      Some(MacroDefinition::text("\\textcolor")),
    )
  }
  defer {
    self.gullet.end_groups()
    if self.settings.global_group {
      self.persist_user_macros()
    }
  }
  let body = self.parse_expression()
  self.expect("EOF")
  body
}

///|
/// Copies the macros defined during parsing back into the caller's macro
/// store, so `\newcommand` in a `global_group` parse survives the parse.
fn Parser::persist_user_macros(self : Parser) -> Unit {
  guard self.settings.macro_store is Some(macros) else { return }
  for name, definition in self.gullet.macros.current {
    if !builtin_static_macro_definitions.contains(name) {
      macros.0[name] = definition
    }
  }
}

///|
fn Parser::subparse(
  self : Parser,
  tokens : Array[Token],
) -> Array[ParseNode] raise ParseFailure {
  let old_token = self.next_token
  self.consume()
  self.gullet.push_raw(Token::make("}"))
  self.gullet.push_tokens(tokens)
  defer {
    self.next_token = old_token
  }
  let body = self.parse_expression(break_on_token_text="}")
  self.expect("}")
  body
}

///|
pub fn Parser::parse_math_mode(
  self : Parser,
  close : String,
) -> Array[ParseNode] raise ParseFailure {
  let outer_mode = self.mode
  self.switch_mode(Math)
  defer self.switch_mode(outer_mode)
  let body = self.parse_expression(break_on_token_text=close)
  self.expect(close)
  body
}

///|
pub fn Parser::current_color(self : Parser) -> String? raise ParseFailure {
  match self.gullet.macros.get("\\current@color") {
    None => None
    Some(Text(color)) => Some(color)
    Some(Expansion(_) | Dynamic(_)) =>
      raise InvalidArgument(
        message="\\current@color set to non-string in \\right",
        loc=None,
      )
  }
}

///|
pub fn Parser::in_left_right(self : Parser) -> Bool {
  self.leftright_depth > 0
}

///|
pub fn Parser::parse_left_right(
  self : Parser,
  left : String,
) -> ParseNode raise ParseFailure {
  self.leftright_depth = self.leftright_depth + 1
  defer {
    self.leftright_depth = self.leftright_depth - 1
  }
  let body = self.parse_expression()
  self.expect("\\right", consume=false)
  guard self.parse_function(None, None)
    is Some(LeftRightRight(delim=right, color~, ..)) else {
    raise InternalInvariant(
      message="\\right did not produce a closing delimiter",
    )
  }
  LeftRight(mode=self.mode, body~, left~, right~, right_color=color)
}

///|
/// Leaves the terminating token in lookahead. In an environment handler,
/// leave `\end` there for the parser to match against the opening name.
pub fn Parser::parse_expression(
  self : Parser,
  break_on_infix~ : Bool = false,
  break_on_token_text? : String,
) -> Array[ParseNode] raise ParseFailure {
  let body : Array[ParseNode] = []
  for ;; {
    if self.mode == Math {
      self.consume_spaces()
    }
    let token = self.peek()
    if self.should_break_expression(
        token.text,
        break_on_infix,
        break_on_token_text,
      ) {
      break
    }
    // A style declaration inherits the cell's stop token; groups, arguments
    // and nested matrices have their own and must not consume diagram syntax.
    if self.tikz_context is Cell(cell) &&
      break_on_token_text is Some(stop) &&
      stop == cell.separator {
      if token.text == "\\\\" {
        break
      }
      if cell.consume_arrow(self, token) {
        continue
      }
    }
    match self.parse_group(None, break_on_token_text) {
      None => break
      Some(Internal(..)) => continue
      Some(node) if self.mode == Text => body.push(node)
      Some(node) => body.push(self.parse_scripts(node))
    }
  }
  self.handle_infix_nodes(
    if self.mode == Text {
      form_text_ligatures(body)
    } else {
      body
    },
  )
}

///|
/// True when the token ends the current expression: a group- or
/// environment-ending token, the caller's explicit stop token, or an infix
/// function (`\over`, `\atop`, ...) when the caller breaks on those.
fn Parser::should_break_expression(
  self : Parser,
  text : String,
  break_on_infix : Bool,
  break_on_token_text : String?,
) -> Bool {
  text is ("}" | "\\endgroup" | "\\end" | "\\right" | "&") ||
  (break_on_token_text is Some(stop) && text == stop) ||
  (
    break_on_infix &&
    self.function_registry.get(text) is Some(spec) &&
    spec.infix
  )
}

///|
pub fn Parser::consume_spaces(self : Parser) -> Unit raise ParseFailure {
  for ;; {
    guard self.peek().text == " " else { break }
    self.consume()
  }
}

///|
fn Parser::parse_scripts(
  self : Parser,
  base : ParseNode,
) -> ParseNode raise ParseFailure {
  let mut base = base
  let mut sup : ParseNode? = None
  let mut sub : ParseNode? = None
  for ;; {
    self.consume_spaces()
    let token = self.peek()
    match token.text {
      "\\limits" | "\\nolimits" => {
        base = set_limits(base, token.text == "\\limits", token.loc)
        self.consume()
      }
      "^" | "'" if sup is Some(_) => raise DoubleSuperscript(loc=token.loc)
      "_" if sub is Some(_) => raise DoubleSubscript(loc=token.loc)
      "^" => sup = Some(self.handle_sup_subscript("superscript"))
      "'" => sup = Some(self.parse_prime_run())
      "_" => sub = Some(self.handle_sup_subscript("subscript"))
      _ => {
        guard lookup_unicode_script(token.text) is Some(first) else { break }
        let group = self.parse_unicode_script_run(first)
        match first.kind {
          UnicodeSubscript => sub = Some(group)
          UnicodeSuperscript => sup = Some(group)
        }
      }
    }
  }
  match (sup, sub) {
    (None, None) => base
    _ => SupSub(mode=self.mode, base=Some(base), sup~, sub~)
  }
}

///|
/// Rewrites an operator node so that its scripts are drawn as limits above
/// and below. Only `Op` and `\operatorname*` nodes accept limit controls.
fn set_limits(
  base : ParseNode,
  limits : Bool,
  loc : SourceLocation?,
) -> ParseNode raise ParseFailure {
  match base {
    Op(mode~, parent_is_sup_sub~, suppress_base_shift~, content~, ..) =>
      Op(
        mode~,
        limits~,
        always_handle_sup_sub=true,
        parent_is_sup_sub~,
        suppress_base_shift~,
        content~,
      )
    OperatorName(
      mode~,
      body~,
      always_handle_sup_sub=true,
      parent_is_sup_sub~,
      ..
    ) =>
      OperatorName(
        mode~,
        body~,
        always_handle_sup_sub=true,
        limits~,
        parent_is_sup_sub~,
      )
    _ =>
      raise InvalidArgument(
        message="Limit controls must follow a math operator",
        loc~,
      )
  }
}

///|
/// Consumes a run of consecutive `'` primes (followed by an optional `^`
/// script) and returns them as a single `OrdGroup` superscript.
fn Parser::parse_prime_run(self : Parser) -> ParseNode raise ParseFailure {
  let primes : Array[ParseNode] = []
  while self.peek().text == "'" {
    primes.push(TextOrd(mode=self.mode, loc=self.next().loc, text="\\prime"))
  }
  if self.peek().text == "^" {
    primes.push(self.handle_sup_subscript("superscript"))
  }
  OrdGroup(mode=self.mode, loc=None, body=primes, semisimple=false)
}

///|
fn Parser::parse_unicode_script_run(
  self : Parser,
  first : UnicodeScript,
) -> ParseNode raise ParseFailure {
  let tokens = [Token::make(first.replacement)]
  self.consume()
  for ;; {
    guard lookup_unicode_script(self.peek().text) is Some(script) &&
      script.kind == first.kind else {
      break
    }
    tokens.push(Token::make(script.replacement))
    self.consume()
  }
  OrdGroup(mode=Math, loc=None, body=self.subparse(tokens), semisimple=false)
}

///|
fn Parser::handle_sup_subscript(
  self : Parser,
  name : String,
) -> ParseNode raise ParseFailure {
  let token = self.next()
  self.consume_spaces()
  for ;; {
    match self.parse_group(Some(name), None) {
      Some(Internal(..)) => continue
      Some(group) => break group
      None => raise ExpectedGroupAfter(symbol=token.text, loc=token.loc)
    }
  }
}

///|
fn Parser::parse_group(
  self : Parser,
  argument : String?,
  break_on_token_text : String?,
) -> ParseNode? raise ParseFailure {
  let token = self.peek()
  if token.text is ("{" | "\\begingroup") {
    return Some(self.parse_group_body(token))
  }
  if self.parse_function(break_on_token_text, argument) is Some(result) {
    return Some(result)
  }
  match self.parse_symbol(token) {
    Some(node) => Some(node)
    None => self.handle_undefined_control(token)
  }
}

///|
/// Parses the body of a `{...}` or `\begingroup...\endgroup` group into an
/// `OrdGroup` node whose source span covers the whole group.
fn Parser::parse_group_body(
  self : Parser,
  first_token : Token,
) -> ParseNode raise ParseFailure {
  self.consume()
  let semisimple = first_token.text == "\\begingroup"
  let group_end = if semisimple { "\\endgroup" } else { "}" }
  self.gullet.begin_group()
  defer self.gullet.end_group()
  let body = self.parse_expression(break_on_token_text=group_end)
  let last = self.peek()
  self.expect(group_end)
  let loc = if first_token.loc is Some(start_loc) && last.loc is Some(end_loc) {
    Some(SourceLocation::range(start_loc, end_loc))
  } else {
    None
  }
  OrdGroup(mode=self.mode, loc~, body~, semisimple~)
}

///|
/// Reports a token that parsed neither as a function nor as a symbol: a
/// backslash command that is not implicitly recognized is an undefined
/// control sequence (raised when `throw_on_error`, otherwise rendered as an
/// `error_color` span); anything else is not a group at all.
fn Parser::handle_undefined_control(
  self : Parser,
  token : Token,
) -> ParseNode? raise ParseFailure {
  let text = token.text
  guard text.has_prefix("\\") && !is_implicit_command(text) else { None }
  guard self.settings.throw_on_error else {
    self.consume()
    Some(format_unsupported_command(self.mode, self.settings, text))
  }
  raise UndefinedControlSequence(name=text, loc=token.loc)
}

///|
fn Parser::parse_function(
  self : Parser,
  break_on_token_text : String?,
  argument : String?,
) -> ParseNode? raise ParseFailure {
  let token = self.peek()
  let func_name = token.text
  guard self.function_registry.get(func_name) is Some(spec) else { None }
  self.consume()
  let forbidden = match (argument, self.mode) {
    (Some(arg), _) if !spec.allowed_in_argument => Some(arg)
    (_, Text) if !spec.allowed_in_text => Some("text mode")
    (_, Math) if !spec.allowed_in_math => Some("math mode")
    _ => None
  }
  if forbidden is Some(context) {
    raise FunctionNotAllowed(func_name~, context~, loc=token.loc)
  }
  let (args, opt_args) = self.parse_arguments(func_name, spec)
  let context : FunctionContext = {
    parser: self,
    func_name,
    token: Some(token),
    break_on_token_text,
  }
  Some(context.call(spec.handler, args, opt_args))
}

///|
fn FunctionContext::call(
  self : FunctionContext,
  handler : FunctionHandler?,
  args : Array[ParseNode],
  opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  guard handler is Some(handler) else {
    raise MissingFunctionHandler(func_name=self.func_name, loc=None)
  }
  handler(self, args, opt_args)
}

///|
pub fn Parser::parse_environment(
  self : Parser,
  name : String,
) -> ParseNode raise ParseFailure {
  guard self.environment_registry.get(name) is Some(spec) else {
    raise InvalidArgument(message="No such environment: \{name}", loc=None)
  }
  let gullet = self.raw()
  gullet.begin_group()
  defer gullet.end_group()
  let arguments = FunctionSpec::make(
    [],
    spec.num_args,
    num_optional_args=spec.num_optional_args,
    arg_types=spec.arg_types,
  )
  let (args, opt_args) = self.parse_arguments("\\begin{\{name}}", arguments)
  let context : EnvironmentContext = { parser: self, env_name: name, }
  let result = (spec.handler)(context, args, opt_args)
  self.expect("\\end", consume=false)
  match self.parse_function(None, None) {
    Some(EnvironmentEnd(name=end_name, ..)) if end_name == name => result
    Some(EnvironmentEnd(name=end_name, ..)) =>
      raise InvalidArgument(
        message="Mismatch: \\begin{\{name}} matched by \\end{\{end_name}}",
        loc=None,
      )
    _ => raise InternalInvariant(message="Expected environment end")
  }
}

///|
pub fn Parser::parse_matrix_alignment(
  self : Parser,
) -> String? raise ParseFailure {
  self.consume_spaces()
  guard self.peek().text == "[" else { None }
  self.consume()
  self.consume_spaces()
  let token = self.peek()
  guard token.text is ("l" | "c" | "r") else {
    raise InvalidArgument(message="Expected l or c or r", loc=token.loc)
  }
  self.consume()
  self.consume_spaces()
  self.expect("]")
  Some(token.text)
}

///|
pub fn Parser::parse_prefixed_function(
  self : Parser,
  name : String,
) -> ParseNode raise ParseFailure {
  self.push_raw(Token::make(name))
  guard self.parse_function(None, None) is Some(node) else {
    raise InternalInvariant(message="Expected function after macro prefix")
  }
  node
}

///|
/// Parses a single token into a symbol node: structural tokens (`^`, `_`,
/// braces, `&`, EOF) are not symbols, verb tokens are parsed as `Verb` nodes,
/// and everything else goes through `parse_symbol_text`.
fn Parser::parse_symbol(
  self : Parser,
  token : Token,
) -> ParseNode? raise ParseFailure {
  match token.text {
    "EOF" | "^" | "_" | "{" | "}" | "&" => None
    text if text.length() > 5 &&
      text.has_prefix("\\verb") &&
      !is_ascii_alphabetic(text[5]) => {
      self.consume()
      Some(parse_verb_token(text))
    }
    _ => self.parse_symbol_text(token)
  }
}

///|
/// Parses a non-verb token as a symbol: normalizes it, splits off trailing
/// combining marks (with the `i`/`j` -> dotless forms), looks it up in the
/// symbol registry, and reports strict-mode warnings for text characters in
/// math mode. Unrecognized non-ASCII text becomes a `TextOrd` node.
fn Parser::parse_symbol_text(
  self : Parser,
  token : Token,
) -> ParseNode? raise ParseFailure {
  let original_text = token.text
  let normalized = normalize_unicode_symbol(self.mode, original_text)
  if self.mode == Math && normalized != original_text {
    self.settings.report_nonstrict(
      "unicodeTextInMathMode",
      "Accented Unicode text character \"\{original_text[0]}\" used in math mode",
      Some(token),
    )
  }
  let (text, marks) = split_combining_marks(normalized)
  match lookup_symbol(self.mode, text) {
    Some(spec) => {
      if self.mode == Math && text is ['Ð' | 'Þ' | 'þ', ..] {
        self.settings.report_nonstrict(
          "unicodeTextInMathMode",
          "Latin-1/Unicode text character \"\{text[0]}\" used in math mode",
          Some(token),
        )
      }
      self.consume()
      let base = make_symbol_node(self.mode, text, token.loc, spec)
      match marks {
        None => Some(base)
        Some(accents) =>
          Some(apply_unicode_accents(self.mode, token.loc, base, accents))
      }
    }
    None if !text.is_empty() && text[0] >= 0x80 => {
      // KaTeX Parser.ts: unrecognized Unicode characters
      if !supported_codepoint(text[0].to_int()) {
        self.settings.report_nonstrict(
          "unknownSymbol",
          "Unrecognized Unicode character \"\{text[0]}\" (\{text[0].to_int()})",
          Some(token),
        )
      } else if self.mode == Math {
        self.settings.report_nonstrict(
          "unicodeTextInMathMode",
          "Unicode text character \"\{text[0]}\" used in math mode",
          Some(token),
        )
      }
      self.consume()
      Some(TextOrd(mode=Text, loc=token.loc, text~))
    }
    None => None
  }
}

///|
/// Splits a normalized token text into a base without trailing combining
/// marks and the marks themselves. A base of `i`/`j` becomes its dotless form
/// (`ı`/`ȷ`) since the combining mark would otherwise render on the dot.
fn split_combining_marks(normalized : String) -> (String, String?) {
  match trailing_combining_mark_start(normalized) {
    None => (normalized, None)
    Some(start) => {
      let base = match normalized[:start] {
        "i" => "ı"
        "j" => "ȷ"
        base => base.to_owned()
      }
      (base, Some(normalized[start:].to_owned()))
    }
  }
}

///|
fn parse_verb_token(text : String) -> ParseNode raise ParseFailure {
  let star = text[5] == '*'
  let start = if star { 6 } else { 5 }
  let end = text.length() - 1
  guard start < end && text[start] == text[end] else {
    raise InternalInvariant(
      message="\\verb assertion failed -- please report what input caused this bug",
    )
  }
  // As in the lexer, delimiters are UTF-16 code units, not Unicode scalars.
  Verb(
    mode=Text,
    loc=None,
    body=text.unsafe_substring(start=start + 1, end~),
    star~,
  )
}

///|
fn apply_unicode_accents(
  mode : Mode,
  loc : SourceLocation?,
  base : ParseNode,
  accents : String,
) -> ParseNode raise ParseFailure {
  let mut result = base
  for accent in accents {
    let accent_text = String::from_array([accent])
    guard unicode_accent_command(mode, accent_text) is Some(label) else {
      raise InvalidArgument(message="Unknown accent ' \{accent_text}'", loc~)
    }
    result = Accent(
      mode~,
      loc~,
      label~,
      is_stretchy=false,
      is_shifty=true,
      base=result,
    )
  }
  result
}

///|
fn make_symbol_node(
  mode : Mode,
  text : String,
  loc : SourceLocation?,
  spec : SymbolSpec,
) -> ParseNode {
  match spec.group {
    AccentTokenGroup => AccentToken(mode~, loc~, text~)
    BinaryGroup => Atom(mode~, loc~, family=Mbin, text~)
    CloseGroup => Atom(mode~, loc~, family=Mclose, text~)
    InnerGroup => Atom(mode~, loc~, family=Minner, text~)
    MathOrdGroup => MathOrd(mode~, loc~, text~)
    OperatorTokenGroup => OperatorToken(mode~, loc~, text~)
    OpenGroup => Atom(mode~, loc~, family=Mopen, text~)
    PunctuationGroup => Atom(mode~, loc~, family=Mpunct, text~)
    RelationGroup => Atom(mode~, loc~, family=Mrel, text~)
    SpacingGroup => Spacing(mode~, loc~, text~)
    TextOrdGroup => TextOrd(mode~, loc~, text~)
  }
}

///|
fn format_unsupported_command(
  mode : Mode,
  settings : Settings,
  text : String,
) -> ParseNode {
  let body = [
    for ch in text => TextOrd(mode=Text, loc=None, text=ch.to_string())
  ]
  Color(mode~, color=settings.error_color, body~)
}
