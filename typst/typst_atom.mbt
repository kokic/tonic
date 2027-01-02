///|
/// Resolves a TeX symbol name (or a raw Unicode string) to its Unicode
/// rendering via the parser's public registry, then applies math escaping.
fn render_symbol(text : String, in_arg~ : Bool = false) -> String {
  let symbol = match text {
    "\\perp" => "⟂"
    "\\ncong" => "≇"
    _ => @backend.resolve_symbol(text)
  }
  match symbol {
    "," | ";" | ":" if in_arg => "\\\{symbol}"
    _ => escape_math(symbol)
  }
}

///|
fn render_op(content : @katex.OperatorContent, state : RenderState) -> String {
  match content {
    SymbolOperator(text) => render_symbol(text)
    NamedOperator(text) => render_named_operator(text)
    BodyOperator(body) => math_fn("op", render_nodes(body, state))
  }
}

///|
/// Typst predefines these operator names; emitting the bare name gives proper
/// limit placement in display mode. Others fall back to `op("...")`.
let typst_operator_names : Set[String] = Set([
  "arccos", "arcsin", "arctan", "arg", "cos", "cosh", "cot", "coth", "csc", "csch",
  "ctg", "deg", "det", "dim", "exp", "gcd", "hom", "id", "im", "inf", "ker", "lg",
  "lim", "liminf", "limsup", "ln", "log", "max", "min", "mod", "Pr", "sec", "sech",
  "sin", "sinc", "sinh", "sup", "tan", "tanh", "tg", "tr", "lcm",
])

///|
fn render_named_operator(text : String) -> String {
  let name = @backend.command_name(text)
  if typst_operator_names.contains(name) {
    name
  } else {
    "op(\"\{escape_string(name)}\")"
  }
}

///|
fn render_operatorname(
  body : Array[@katex.ParseNode],
  starred : Bool,
  state : RenderState,
) -> String {
  if starred &&
    body
    is [
      MathOrd(text="l", ..),
      MathOrd(text="i", ..),
      MathOrd(text="m", ..),
      Kern(dimension={ number: 3.0, unit: "mu", }, ..),
      a,
      b,
      c,
    ] {
    match plain_text_of([a, b, c]) {
      Some("sup") => return "limsup"
      Some("inf") => return "liminf"
      _ => ()
    }
  }
  let content = match plain_text_of(body) {
    Some(text) => quote_string(text)
    None => wrap_arg(render_nodes(body, state))
  }
  "op(\{content})"
}

///|
/// Collects the plain text of a list of purely textual nodes (text ordinals
/// and spaces), or `None` if it contains any math structure. Parts are joined
/// without separators; the result is always embedded in a quoted string, so
/// spaces are preserved verbatim.
fn plain_text_of(nodes : Array[@katex.ParseNode]) -> String? {
  let text = StringBuilder()
  for node in nodes {
    guard text_atom(node) is Some(part) else { return None }
    text.write_string(part)
  }
  Some(text.to_string())
}

///|
fn text_atom(node : @katex.ParseNode) -> String? {
  match node {
    TextOrd(mode=Text, text~, ..) =>
      Some(@katex.unicode_symbol_in_mode(text, Text).unwrap_or(text))
    TextOrd(text~, ..) | MathOrd(text~, ..) | Spacing(text~, ..) =>
      Some(@backend.resolve_symbol(text))
    _ => None
  }
}
