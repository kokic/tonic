///|
fn render_styling(
  body : Array[@katex.ParseNode],
  style : @katex.StyleLevel,
  parent : RenderState,
) -> String {
  let content = render_nodes(body, { ..parent, tex: style, typst: style, })
  guard style != parent.typst && content != "" else { return content }
  let name = match style {
    DisplayStyle => "display"
    TextStyle => "inline"
    ScriptStyle => "script"
    ScriptScriptStyle => "sscript"
  }
  math_fn(name, content)
}

///|
fn RenderState::script(self : RenderState) -> RenderState {
  {
    ..self,
    tex: @backend.script_style(self.tex),
    typst: @backend.script_style(self.typst),
  }
}

///|
fn RenderState::reduced(self : RenderState) -> RenderState {
  {
    ..self,
    tex: @backend.fraction_child_style(self.tex),
    typst: @backend.fraction_child_style(self.typst),
  }
}

///|
fn render_sizing(
  size : Int32,
  body : Array[@katex.ParseNode],
  state : RenderState,
) -> String {
  let em = @backend.katex_size_multiplier(size)
  "text(size: #\{em}em, \{render_nodes(body, state)})"
}

///|
fn render_sup_sub(
  base : @katex.ParseNode?,
  sup : @katex.ParseNode?,
  sub : @katex.ParseNode?,
  state : RenderState,
) -> String {
  guard base is Some(node) else { return with_scripts("zws", sup, sub, state) }
  fn attach(base : String, top : String, bottom : String) -> String {
    "attach(\{base}\{attach_arg(top, sup, state)}\{attach_arg(bottom, sub, state)})"
  }
  match node {
    HorizBrace(..) => attach(render_node(node, state), "t", "b")
    XArrow(..) => attach(render_node(node, state), "tr", "br")
    // `\dddot`/`\ddddot` expand to
    // `\overset{\raisebox{-0.1ex}{\normalsize ...}}{x}`; recognize that
    // shape and emit the native dot accents instead of the generic
    // `attach` fallback.
    Op(content=BodyOperator(body), limits=true, ..) if sup.bind(dddot_dots)
      is Some(count) =>
      "accent(\{wrap_arg(render_nodes(body, state))}, \{dddot_symbol(count)})"
    Op(always_handle_sup_sub=true, limits~, ..) => {
      let base = render_node(node, state)
      let positioned = if !limits {
        "scripts(\{base})"
      } else if state.typst is DisplayStyle {
        "limits(\{base})"
      } else {
        "limits(\{base}, inline: #true)"
      }
      with_scripts(positioned, sup, sub, state)
    }
    // `attach` alone would place the limits next to the operator.
    Op(content=BodyOperator(_), limits=true, ..)
    | OperatorName(limits=true, ..) =>
      with_scripts("limits(\{render_node(node, state)})", sup, sub, state)
    _ => {
      let base = Operand(render_node(node, state))
      // A postfix script binds only to the last atom of a flattened group.
      guard base.group_script || base.text.has_suffix("'") else {
        with_scripts(base.text, sup, sub, state)
      }
      attach(base.as_arg(), "t", "b")
    }
  }
}

///|
fn with_scripts(
  base : String,
  sup : @katex.ParseNode?,
  sub : @katex.ParseNode?,
  state : RenderState,
) -> String {
  "\{base}\{script_marks('^', sup, state)}\{script_marks('_', sub, state)}"
}

///|
/// Renders a `^`/`_` script marker with its content, wrapping the content in
/// parentheses when it needs grouping (see `wrap_script`).
fn script_marks(
  mark : Char,
  node : @katex.ParseNode?,
  state : RenderState,
) -> String {
  guard node is Some(node) else { return "" }
  if mark == '^' &&
    node is OrdGroup(body~, loc=None, ..) &&
    !body.is_empty() &&
    body.all(n => n is TextOrd(text="\\prime", ..)) {
    return "'".repeat(body.length())
  }
  "\{mark}\{wrap_script(render_node(node, state.script()))}"
}

///|
/// Script operands may be wrapped in parentheses: Typst strips them in `^`/`_`
/// position, so they are a safe way to group content containing separators or
/// multiple items (a top-level space means the operand spans several atoms and
/// would otherwise bind only the first one).
fn wrap_script(content : String) -> String {
  guard Operand(content).group_script else { content }
  "(\{content})"
}

///|
/// Renders an `attach(...)` named argument (`, t: ...` / `, b: ...`) when the
/// node is present, or nothing.
fn attach_arg(
  name : String,
  node : @katex.ParseNode?,
  state : RenderState,
) -> String {
  node.map_or("", node => {
    ", \{name}: \{wrap_arg(render_node(node, state.script()))}"
  })
}

///|
fn render_genfrac(
  numer : @katex.ParseNode,
  denom : @katex.ParseNode,
  has_bar_line : Bool,
  left_delim : String?,
  right_delim : String?,
  state : RenderState,
) -> String {
  let child = { ..state.reduced(), in_arg: state.in_arg || !has_bar_line, }
  let num = render_node(numer, child)
  let den = render_node(denom, child)
  let left = left_delim.unwrap_or(".")
  let right = right_delim.unwrap_or(".")
  guard !has_bar_line else {
    return wrap_lr("\{wrap_frac(num)} / \{wrap_frac(den)}", left, right)
  }
  let args = "\{wrap_arg(num)}, \{wrap_arg(den)}"
  guard left != "(" || right != ")" else { "binom(\{args})" }
  "vec(\{args}, delim: \{mat_delim(left, right)})"
}

///|
/// Typst's `/` is the fraction operator; numerator/denominator containing a
/// top-level `+`/`-`/space (i.e. multiple atoms) need parentheses, since
/// `a + 1 / b` would parse as `a + (1/b)`.
fn wrap_frac(content : String) -> String {
  guard Operand(content).group_frac else { content }
  "(\{content})"
}

///|
fn render_spacing(text : String) -> String {
  match text {
    "\\nobreak" | "\\allowbreak" => ""
    _ => " "
  }
}

///|
fn render_kern(dimension : @katex.Measurement) -> String {
  let amount = match dimension.unit {
    "fill" => "1fr"
    "mu" if @backend.em_value(dimension) is Some(em) => em_string(em)
    _ => render_measurement(dimension)
  }
  "#h(\{amount})"
}
