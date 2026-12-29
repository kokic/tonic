///|
/// Renders parsed KaTeX nodes as Typst math source.
///
/// The output is a fragment of Typst math-mode syntax (the content that would
/// appear between `$...$`). Embed it in a block equation (`$ … $`) when
/// the nodes were parsed with `display_mode=true`, otherwise in an inline one.
/// Approximations are allowed and documented in the emission sites; no layout
/// or measurement is performed here.
pub fn render(nodes : Array[@katex.ParseNode]) -> String {
  match nodes {
    // The parser marks the equation's own style with a font reset, unlike
    // an explicit `\displaystyle` or `\dfrac` in an inline equation.
    [Styling(mode=Math, style=DisplayStyle, reset_font=true, body~)] =>
      render_nodes(body, RenderState::at(DisplayStyle))
    _ => render_nodes(nodes, RenderState::at(TextStyle))
  }
}

///|
priv struct RenderState {
  tex : @katex.StyleLevel
  typst : @katex.StyleLevel
  in_arg : Bool
}

///|
fn RenderState::at(style : @katex.StyleLevel) -> RenderState {
  { tex: style, typst: style, in_arg: false, }
}

///|
fn render_nodes(nodes : Array[@katex.ParseNode], state : RenderState) -> String {
  let pairs = norm_pairs(nodes)
  fn render_range(start : Int32, end : Int32) -> String {
    let items = []
    for i = start; i < end; {
      if pairs.get(i) is Some(close) {
        let body = render_range(i + 1, close)
        let norm = math_fn("norm", if body == "" { "#[]" } else { body })
        items.push(
          match nodes[close] {
            SupSub(sup~, sub~, ..) => with_scripts(norm, sup, sub, state)
            _ => norm
          },
        )
        continue close + 1
      }
      items.push(render_node(nodes[i], state))
      continue i + 1
    }
    join_math(items)
  }
  render_range(0, nodes.length())
}

///|
/// Joins rendered items, dropping the space around `(` `)` `[` `]` boundaries
/// (`f ( x )` reads better as `f(x)`, and Typst absorbs such spaces anyway).
/// Spaces between letters stay (`a b`), since `ab` would parse as a single
/// multi-letter variable; code-mode calls (`#h(...)`) keep their spaces.
fn join_math(items : Array[String]) -> String {
  let sb = StringBuilder()
  let mut prev = ""
  for i = 0; i < items.length(); {
    let (text, count) = match items[i:] {
      ["", ..] => continue i + 1
      // `\not` contributes a combining long solidus through its MathML branch.
      ["\u{0338}", next, ..] if next.length() == 1 && next != "\\" =>
        ("cancel(\{next})", 2)
      // Postfix primes on a base are handled separately by `script_marks`.
      ["′", ..] => {
        let mut end = i + 1
        while end < items.length() && items[end] == "′" {
          end = end + 1
        }
        ("′".repeat(end - i), end - i)
      }
      _ => (items[i], 1)
    }
    if !prev.is_empty() && !no_space_between(prev, text) {
      sb.write_string(" ")
    }
    sb.write_string(text)
    prev = text
    continue i + count
  }
  sb.to_string()
}

///|
fn no_space_between(left : String, right : String) -> Bool {
  !left.has_prefix("#") &&
  !right.has_prefix("#") &&
  (left is ("(" | "[") || right is ("(" | "[" | ")" | "]"))
}

///|
/// Match directed boundaries before both become `‖`. For neutral `\Vert`
/// retain the existing nonempty-pair convention within each directed scope.
fn norm_pairs(nodes : Array[@katex.ParseNode]) -> Map[Int32, Int32] {
  let pairs = Map([])
  let opens : Array[(Int32, Int32?)] = []
  let mut neutral = None
  for i, node in nodes {
    match node {
      Atom(family=Mopen, text="\\lVert", ..) => {
        opens.push((i, neutral))
        neutral = None
      }
      Atom(family=Mclose, text="\\rVert", ..)
      | SupSub(base=Some(Atom(family=Mclose, text="\\rVert", ..)), ..) =>
        if opens.pop() is Some((open, previous)) {
          pairs[open] = i
          neutral = previous
        }
      TextOrd(text~, ..) if @backend.resolve_symbol(text) == "‖" =>
        match neutral {
          Some(open) if i > open + 1 => {
            pairs[open] = i
            neutral = None
          }
          None => neutral = Some(i)
          _ => ()
        }
      _ => ()
    }
  }
  pairs
}

///|
fn render_node(node : @katex.ParseNode, state : RenderState) -> String {
  match node {
    Internal(..) | EnvironmentEnd(..) => ""
    Raw(string~, ..) => render_symbol(string)
    ColorToken(color~, ..) => render_symbol(color)
    TextOrd(text~, ..)
    | MathOrd(text~, ..)
    | AccentToken(text~, ..)
    | OperatorToken(text~, ..)
    | Atom(text~, ..) => render_symbol(text, in_arg=state.in_arg)
    Spacing(text~, ..) => render_spacing(text)
    Size(value~, ..) => render_measurement(value)
    Url(url~, ..) => url
    Styling(body~, style~, ..) => render_styling(body, style, state)
    Sqrt(body~, index~, ..) => render_sqrt(index, body, state)
    Infix(..) => unsupported_comment("\\over/\\atop infix")
    GenFrac(numer~, denom~, has_bar_line~, left_delim~, right_delim~, ..) =>
      render_genfrac(numer, denom, has_bar_line, left_delim, right_delim, state)
    Text(body~, font~, ..) => render_text(body, font)
    Font(font~, body~, ..) => render_font(font, body, state)
    Op(content~, ..) => render_op(content, state)
    OperatorName(body~, limits~, ..) => render_operatorname(body, limits, state)
    Overline(body~, ..) => math_fn("overline", render_node(body, state))
    Underline(body~, ..) => math_fn("underline", render_node(body, state))
    Smash(body~, ..) | VCenter(body~, ..) => render_node(body, state)
    Phantom(..) | VPhantom(..) => "#box(height: 0.5em)"
    Rule(width~, height~, ..) =>
      "#rect(width: \{render_measurement(width)}, height: \{render_measurement(height)})"
    RaiseBox(dy~, body~, ..) =>
      "#place(dy: \{render_measurement(dy)}, $\{render_node(body, state)}$)"
    // Preserve the body while explicitly marking unsupported mirroring.
    ReflectBox(body~, ..) =>
      "\{unsupported_comment("\\reflectbox/\\mathreflectbox mirroring")}\{render_node(body, state)}"
    Lap(..) => unsupported_comment("\\llap/\\rlap/\\clap")
    MathChoice(display~, text~, script~, scriptscript~, ..) =>
      render_nodes(
        @backend.math_choice_variant(
          display,
          text,
          script,
          scriptscript,
          state.tex,
        ),
        state,
      )
    Sizing(size~, body~, ..) => render_sizing(size, body, state)
    HorizBrace(label~, base~, ..) => render_horiz_brace(label, base, state)
    XArrow(label~, body~, below~, ..) =>
      render_xarrow(label, body, below, state)
    AccentUnder(label~, base~, ..) => render_accent_under(label, base, state)
    DelimSizing(size~, delim~, ..) => render_delim_sizing(size, delim)
    LeftRightRight(delim~, ..) => render_delimiter(delim)
    LeftRight(body~, left~, right~, ..) =>
      render_left_right(body, left, right, state)
    Middle(delim~, ..) => math_fn("mid", render_delimiter(delim))
    Kern(dimension~, ..) => render_kern(dimension)
    Enclose(label~, body~, background_color~, border_color~, ..) =>
      render_enclose(label, body, background_color, border_color, state)
    Href(href~, body~, ..) =>
      "#link(\"\{escape_string(href)}\")[$\{render_nodes(body, state)}$]"
    IncludeGraphics(width~, height~, src~, ..) =>
      "#image(\"\{escape_string(src)}\", width: \{render_measurement(width)}, height: \{render_measurement(height)})"
    Array(..) => render_array(node, state)
    TikzCd(..) => unsupported_comment("tikzcd environment")
    CdLabel(..) | CdParent(..) | Cr(..) => unsupported_comment("cd environment")
    // Equation numbering belongs to the enclosing equation, not this fragment.
    Tag(body~, ..)
    | HtmlMathML(mathml=body, ..)
    | OrdGroup(body~, ..)
    | Html(body~, ..)
    | HBox(body~, ..)
    | MClass(body~, ..)
    | Pmb(body~, ..) => render_nodes(body, state)
    SupSub(base~, sup~, sub~, ..) => render_sup_sub(base, sup, sub, state)
    Accent(label~, base~, ..) => render_accent(label, base, state)
    Verb(body~, ..) => "#raw(\"\{escape_string(body)}\")"
    Color(color~, body~, ..) => render_color(color, body, state)
  }
}

///|
/// A `\sqrt` node renders as Typst `sqrt(...)`; with an index it becomes a
/// two-argument `root(index, body)`.
fn render_sqrt(
  index : @katex.ParseNode?,
  body : @katex.ParseNode,
  state : RenderState,
) -> String {
  let arg = { ..state, in_arg: true, }
  let radicand = render_node(body, arg)
  guard index is Some(index) else { return math_fn("sqrt", radicand) }
  let index_state = { ..arg, tex: ScriptScriptStyle, typst: ScriptScriptStyle, }
  "root(\{wrap_arg(render_node(index, index_state))}, \{wrap_arg(radicand)})"
}

///|
/// A single-argument Typst math function call.
fn math_fn(name : String, content : String) -> String {
  "\{name}(\{wrap_arg(content)})"
}

///|
/// Escapes characters that have special meaning in Typst math mode. Always
/// applied to symbol text; a bare `/` would otherwise parse as a fraction and
/// a bare `$` would terminate the surrounding equation.
fn escape_math(text : String) -> String {
  text
  .replace(old="\\", new="\\u{5c}")
  .replace(old="/", new="\\/")
  .replace(old="#", new="\\#")
  .replace(old="&", new="\\&")
  .replace(old="%", new="\\%")
  .replace(old="$", new="\\$")
}

///|
/// Escapes a double-quoted Typst string literal.
fn escape_string(text : String) -> String {
  text.replace(old="\\", new="\\\\").replace(old="\"", new="\\\"")
}

///|
fn quote_string(text : String) -> String {
  "\"\{escape_string(text)}\""
}

///|
/// Renders a length for use inside `#...(...)` calls (code mode), where the
/// `ex` unit is not lexable (`0.1ex` reads as the float `0.1e`). `ex` is
/// converted to `em` with the standard x-height ratio of 0.5.
fn render_measurement(measurement : @katex.Measurement) -> String {
  guard measurement.unit == "ex" && @backend.em_value(measurement) is Some(em) else {
    return "\{measurement.number}\{measurement.unit}"
  }
  em_string(em)
}

///|
/// Formats an em-valued length, rounding to three decimals. Shared by the
/// `ex` and `mu` unit conversions.
fn em_string(em : Double) -> String {
  "\{(em * 1000.0).round() / 1000.0}em"
}

///|
/// A script base can also become the first argument of `attach`. Only
/// unescaped separators outside strings and bracket groups affect binding.
priv struct Operand {
  text : String
  group_arg : Bool
  group_script : Bool
  group_frac : Bool
}

///|
fn Operand::Operand(text : String) -> Operand {
  let mut depth = 0
  let mut in_string = false
  let mut escaped = false
  let mut group_arg = false
  let mut group_script = false
  let mut group_frac = false
  for c in text {
    match c {
      _ if escaped => escaped = false
      '\\' => escaped = true
      '"' => in_string = !in_string
      _ if in_string => ()
      '(' | '[' | '{' => depth = depth + 1
      ')' | ']' | '}' => depth = depth - 1
      _ if depth != 0 => ()
      ',' | ';' | ':' => group_arg = true
      '^' | '_' => group_script = true
      '+' | '-' => group_frac = true
      ' ' | '=' => {
        group_script = true
        group_frac = true
      }
      _ => ()
    }
  }
  { text, group_arg, group_script: group_script || group_arg, group_frac, }
}

///|
/// Pass a sequence as one argument without visible delimiters or a nested equation.
fn Operand::as_arg(self : Operand) -> String {
  guard self.group_arg else { self.text }
  "#($\{self.text}$.body)"
}

///|
fn wrap_arg(content : String) -> String {
  Operand(content).as_arg()
}

///|
fn unsupported_comment(reason : String) -> String {
  "/* unsupported: \{reason} */"
}
