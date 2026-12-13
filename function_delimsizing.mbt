///|
fn delimiter_sizing(
  func_name : String,
) -> (Int32, AtomFamily) raise ParseFailure {
  let (name, family) = match func_name {
    [.. name, 'l'] => (name, Mopen)
    [.. name, 'r'] => (name, Mclose)
    [.. name, 'm'] => (name, Mrel)
    _ => (func_name[:], Mord)
  }
  match name {
    "\\big" => (1, family)
    "\\Big" => (2, family)
    "\\bigg" => (3, family)
    "\\Bigg" => (4, family)
    _ =>
      raise InternalInvariant(
        message="Unknown delimiter sizing function \{func_name}",
      )
  }
}

///|
fn delimiter_text(node : ParseNode) -> String? {
  match node {
    Atom(text~, ..)
    | MathOrd(text~, ..)
    | TextOrd(text~, ..)
    | Spacing(text~, ..)
    | AccentToken(text~, ..)
    | OperatorToken(text~, ..) => Some(text)
    _ => None
  }
}

///|
fn is_delimiter(text : String) -> Bool {
  match text {
    "("
    | "\\lparen"
    | ")"
    | "\\rparen"
    | "["
    | "\\lbrack"
    | "]"
    | "\\rbrack"
    | "\\{"
    | "\\lbrace"
    | "\\}"
    | "\\rbrace"
    | "\\lfloor"
    | "\\rfloor"
    | "⌊"
    | "⌋"
    | "\\lceil"
    | "\\rceil"
    | "⌈"
    | "⌉"
    | "<"
    | ">"
    | "\\langle"
    | "⟨"
    | "\\rangle"
    | "⟩"
    | "\\lt"
    | "\\gt"
    | "\\lvert"
    | "\\rvert"
    | "\\lVert"
    | "\\rVert"
    | "\\lgroup"
    | "\\rgroup"
    | "⟮"
    | "⟯"
    | "\\lmoustache"
    | "\\rmoustache"
    | "⎰"
    | "⎱"
    | "/"
    | "\\backslash"
    | "|"
    | "\\vert"
    | "\\|"
    | "\\Vert"
    | "\\uparrow"
    | "\\Uparrow"
    | "\\downarrow"
    | "\\Downarrow"
    | "\\updownarrow"
    | "\\Updownarrow"
    | "." => true
    _ => false
  }
}

///|
fn FunctionContext::delimiter(
  self : FunctionContext,
  args : Array[ParseNode],
) -> String raise ParseFailure {
  let func_name = self.func_name
  match delimiter_text(require_function_arg(args, 0, func_name)) {
    Some(text) if is_delimiter(text) => text
    Some(text) =>
      raise InvalidArgument(
        message="Invalid delimiter '\{text}' after '\{func_name}'",
        loc=None,
      )
    None =>
      raise InvalidArgument(
        message="Invalid delimiter type after '\{func_name}'",
        loc=None,
      )
  }
}

///|
fn delim_sizing_spec() -> FunctionSpec {
  FunctionSpec::make(
    [
      "\\bigl", "\\Bigl", "\\biggl", "\\Biggl", "\\bigr", "\\Bigr", "\\biggr", "\\Biggr",
      "\\bigm", "\\Bigm", "\\biggm", "\\Biggm", "\\big", "\\Big", "\\bigg", "\\Bigg",
    ],
    1,
    arg_types=[PrimitiveArg],
    handler=delim_sizing_handler,
  )
}

///|
fn delim_sizing_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let (size, mclass) = delimiter_sizing(context.func_name)
  DelimSizing(
    mode=context.parser.mode,
    size~,
    mclass~,
    delim=context.delimiter(args),
  )
}

///|
fn left_right_closing_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\right"],
    1,
    arg_types=[PrimitiveArg],
    primitive=true,
    handler=left_right_closing_handler,
  )
}

///|
fn left_right_closing_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  LeftRightRight(
    mode=context.parser.mode,
    delim=context.delimiter(args),
    color=context.parser.current_color(),
  )
}

///|
fn left_right_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\left"],
    1,
    arg_types=[PrimitiveArg],
    primitive=true,
    handler=left_right_handler,
  )
}

///|
fn left_right_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  context.parser.parse_left_right(context.delimiter(args))
}

///|
fn middle_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\middle"],
    1,
    arg_types=[PrimitiveArg],
    primitive=true,
    handler=middle_handler,
  )
}

///|
fn middle_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let delim = context.delimiter(args)
  guard context.parser.in_left_right() else {
    raise InvalidArgument(message="\\middle without preceding \\left", loc=None)
  }
  Middle(mode=context.parser.mode, delim~)
}
