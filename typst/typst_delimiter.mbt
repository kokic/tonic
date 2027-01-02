///|
fn render_left_right(
  body : Array[@katex.ParseNode],
  left : String,
  right : String,
  state : RenderState,
) -> String {
  match body {
    [Array(..) as array] => render_array(array, state, delims=(left, right))
    // A visible middle still needs an `lr` scope to stretch against the body.
    _ if @backend.is_null_delimiter(left) &&
      @backend.is_null_delimiter(right) &&
      body.any(node => node is Middle(delim~, ..) && delim != ".") =>
      math_fn("lr", render_nodes(body, state))
    _ => wrap_lr(render_nodes(body, state), left, right)
  }
}

///|
/// Both delimiters belong to the same `lr` as the body, even when one side
/// is invisible: its height comes from the body, not a fixed size.
fn wrap_lr(content : String, left : String, right : String) -> String {
  let l = render_lr_delim(left)
  let r = render_lr_delim(right)
  guard l != "" || r != "" else { return content }
  "lr(\{[l, wrap_arg(content), r].filter(s => s != "").join(" ")})"
}

///|
fn render_delim_sizing(size : Int32, delim : String) -> String {
  guard !@backend.is_null_delimiter(delim) else { return "" }
  // KaTeX `\big`..`\Bigg` carry sizes 1..4, indexing the em table 0-based.
  let sizes = [1.2, 1.8, 2.4, 3.0]
  let em = sizes.get(size - 1).unwrap_or(1.2)
  "lr(size: #\{em}em, \{render_lr_delim(delim)})"
}

///|
fn render_delimiter(delim : String) -> String {
  match render_lr_delim(delim) {
    "|" => "∣"
    symbol => symbol
  }
}

///|
/// TeX permits unmatched fences. Even Unicode opening brackets start a
/// group in Typst, so escape the resolved glyph, not just literal TeX input.
fn render_lr_delim(delim : String) -> String {
  guard !@backend.is_null_delimiter(delim) else { "" }
  let symbol = delim_symbol(delim)
  match symbol {
    "(" | ")" | "[" | "]" | "{" | "}" | "⟨" | "⟩" | "⌊" | "⌋" | "⌈" | "⌉"
    | "⟮" | "⟯" | "⎰" | "⎱" => "\\\{symbol}"
    _ => escape_math(symbol)
  }
}

///|
fn delim_symbol(delim : String) -> String {
  match delim {
    "<" | "\\lt" => "⟨"
    ">" | "\\gt" => "⟩"
    "|" | "\\vert" | "\\lvert" | "\\rvert" => "|"
    _ => @backend.resolve_symbol(delim)
  }
}
