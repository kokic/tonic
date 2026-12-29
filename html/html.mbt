///|
/// Requires KaTeX CSS to visually hide the MathML branch. An annotation-only
/// branch supports copy-tex but does not provide formula semantics for accessibility.
/// Use `render_with_tikzcd` for diagrams; this entry point omits the SVG fonts.
pub fn render(
  nodes : Array[@katex.ParseNode],
  config~ : RenderConfig = Default::default(),
) -> String {
  render_html(nodes, config, (_, options) => {
    tikzcd_error("Use render_with_tikzcd to render diagrams", options)
  })
}

///|
fn render_html(
  nodes : Array[@katex.ParseNode],
  config : RenderConfig,
  tikzcd : (@katex.ParseNode, Options) -> HtmlNode,
) -> String {
  let options = Options::make(
    tikzcd~,
    display_mode=config.display_mode,
    max_size=config.max_size,
    min_rule_thickness=config.min_rule_thickness,
  )
  let (body, options) = match nodes {
    [Styling(style=DisplayStyle, reset_font=true, body~, ..)] =>
      (body, options.with_style(0))
    _ => (nodes, options)
  }
  let mathml = render_mathml(nodes, config)
  let html = build_html(body, options).to_markup()
  let rendered = "<span class=\"katex\">\{mathml}\{html}</span>"
  guard config.display_mode else { rendered }
  let classes = ["katex-display"]
  if config.leqno {
    classes.push("leqno")
  }
  if config.fleqn {
    classes.push("fleqn")
  }
  "<span class=\"\{class_string(classes)}\">\{rendered}</span>"
}

///|
fn render_mathml(
  nodes : Array[@katex.ParseNode],
  config : RenderConfig,
) -> String {
  guard config.mathml || config.annotation is Some(_) else { return "" }
  let mathml = @mathml.render(
    if config.mathml {
      nodes
    } else {
      []
    },
    config=@mathml.RenderConfig::make(
      display_mode=config.display_mode,
      annotation?=config.annotation,
    ),
  )
  "<span class=\"katex-mathml\">\{mathml}</span>"
}

///|
fn size_strut(strut : HtmlNode, body : HtmlNode) -> Unit {
  strut.set_style("height", make_em(body.height + body.depth))
  if body.depth != 0.0 {
    strut.set_style("vertical-align", make_em(-body.depth))
  }
}

///|
fn build_unbreakable(children : Array[HtmlNode], options : Options) -> HtmlNode {
  let body = make_span(["katex-base"], children, options~)
  let strut = make_span(["katex-strut"], [])
  size_strut(strut, body)
  body.children.insert(0, strut)
  body
}

///|
fn build_html(nodes : Array[@katex.ParseNode], options : Options) -> HtmlNode {
  let (nodes, tag) : (Array[@katex.ParseNode], Array[@katex.ParseNode]?) = match
    nodes {
    [Tag(body~, tag~, ..)] => (body, Some(tag))
    _ => (nodes, None)
  }
  let expression = build_expression(nodes, options, root=true)
  let equation_number = match expression {
    [_, number] if number.has_class("katex-tag") => expression.pop()
    _ => None
  }
  let children : Array[HtmlNode] = []
  let mut parts : Array[HtmlNode] = []
  fn flush() -> Unit {
    guard !parts.is_empty() else { return }
    children.push(build_unbreakable(parts, options))
    parts = []
  }
  let mut rest = expression[:]
  while rest is [node, .. tail] {
    rest = tail
    let breakable = node.has_class("mbin") ||
      node.has_class("mrel") ||
      node.has_class("allowbreak")
    if !breakable && node.has_class("katex-newline") {
      flush()
      children.push(node)
      continue
    }
    parts.push(node)
    guard breakable else { continue }
    let mut prevent_break = false
    while rest is [space, .. next] &&
          space.has_class("mspace") &&
          !space.has_class("katex-newline") {
      rest = next
      parts.push(space)
      prevent_break = prevent_break || space.has_class("nobreak")
    }
    if !prevent_break {
      flush()
    }
  }
  flush()
  let tag_child = tag.map(tag => {
    let child = build_unbreakable(build_expression(tag, options), options)
    child.classes = ["katex-tag"]
    children.push(child)
    child
  })
  if tag_child is None && equation_number is Some(number) {
    children.push(number)
  }
  let html = make_span(["katex-html"], children)
  html.set_attribute("aria-hidden", "true")
  if tag_child is Some(child) {
    size_strut(child.children[0], html)
  }
  html
}

///|
fn build_group(
  node : @katex.ParseNode,
  options : Options,
  base_options? : Options,
) -> HtmlNode {
  let group = build_node(node, options)
  // A standalone base (e.g. under scripts) has no enclosing spacing pass.
  // A lone atom keeps its class until the outer expression is laid out.
  if group.is_transparent() && group.single_atom() is None {
    space_expression(group.children, options)
  }
  guard base_options is Some(base) && options.size != base.size else { group }
  let sized = make_span(options.sizing_classes(base), [group], options~)
  let multiplier = options.size_multiplier / base.size_multiplier
  sized.height *= multiplier
  sized.depth *= multiplier
  sized
}

///|
fn atom_class(family : @katex.AtomFamily) -> String {
  @backend.atom_family_name(family)
}

///|
fn style_id(style : @katex.StyleLevel) -> Int32 {
  match style {
    DisplayStyle => 0
    TextStyle => 2
    ScriptStyle => 4
    ScriptScriptStyle => 6
  }
}

///|
fn make_null_delimiter(options : Options, classes : Array[String]) -> HtmlNode {
  make_span([..classes, "nulldelimiter", ..options.base_sizing_classes()], [])
}

///|
fn build_node(node : @katex.ParseNode, options : Options) -> HtmlNode {
  match node {
    MathOrd(..) | TextOrd(..) => make_ord(node, options)
    Atom(text~, mode~, family~, ..) =>
      make_math_symbol(text, mode, options, [atom_class(family)])
    OrdGroup(body~, semisimple~, ..) => {
      let inner = build_expression(body, options, real_group=!semisimple)
      guard !semisimple else { make_fragment(inner) }
      let group = make_span(["mord"], inner, options~)
      group.middle = Some(Group)
      group
    }
    Color(body~, color~, ..) =>
      make_fragment(
        build_expression(
          body,
          { ..options, color: Some(color), },
          real_group=false,
        ),
      )
    Sizing(body~, size~, ..) =>
      sizing_group(body, options.with_size(size), options)
    Styling(body~, style~, reset_font~, ..) => {
      let styled = options.with_style(style_id(style))
      let styled = if reset_font { { ..styled, font: "", } } else { styled }
      sizing_group(body, styled, options)
    }
    Font(body~, font~, ..) => build_node(body, { ..options, font, })
    Text(body~, font~, ..) => {
      let new_options = text_options(font, options)
      make_span(
        ["mord", "text"],
        build_expression(body, new_options),
        options=new_options,
      )
    }
    MClass(body~, mclass~, ..) =>
      make_span([atom_class(mclass)], build_expression(body, options), options~)
    HtmlMathML(html~, ..) =>
      make_fragment(build_expression(html, options, real_group=false))
    MathChoice(display~, text~, script~, scriptscript~, ..) => {
      let body = match options.style / 2 {
        0 => display
        1 => text
        2 => script
        _ => scriptscript
      }
      make_fragment(build_expression(body, options, real_group=false))
    }
    Kern(dimension~, ..) => make_glue(dimension, options)
    Spacing(text~, mode~, ..) => render_spacing_node(node, text, mode, options)
    Href(href~, body~, ..) => {
      let span = make_span(
        [],
        build_expression(body, options, real_group=false),
        options~,
      )
      let anchor = { ..span, kind: "a", }
      anchor.set_attribute("href", href)
      anchor
    }
    Html(tag~, attributes~, body~, ..) => {
      let span = make_span(
        [],
        build_expression(body, options, real_group=false),
        options~,
      )
      { ..span, kind: tag.name(), html_attributes: Some(attributes), }
    }
    TikzCd(..) => (options.tikzcd)(node, options)
    Internal(..) | EnvironmentEnd(..) => make_fragment([])
    _ => {
      if render_layout_node(node, options) is Some(result) {
        return result
      }
      render_extra_node(node, options).unwrap_or_else(() => {
        abort("Unexpected non-renderable KaTeX parse node")
      })
    }
  }
}

///|
fn sizing_group(
  nodes : Array[@katex.ParseNode],
  options : Options,
  base : Options,
) -> HtmlNode {
  let inner = build_expression(nodes, options, real_group=false)
  for node in inner {
    apply_sizing(node, options, base)
  }
  make_fragment(inner)
}

///|
fn apply_sizing(node : HtmlNode, options : Options, base : Options) -> Unit {
  // Nested sizing groups flatten into a single change of CSS em units.
  let inner = node.sizing.map_or(options, pair => pair.0)
  node.sizing = Some((inner, base))
  if node.classes.search("katex-sizing") is Some(position) {
    if node.classes[position + 1] == "reset-size\{options.size}" {
      node.classes[position + 1] = "reset-size\{base.size}"
    }
  } else {
    node.classes.append(options.sizing_classes(base))
  }
  let multiplier = options.size_multiplier / base.size_multiplier
  node.height *= multiplier
  node.depth *= multiplier
}

///|
fn text_options(font : String, options : Options) -> Options {
  match font {
    "\\textnormal" => { ..options, font: "", font_family: "textrm", }
    "\\textrm" | "\\textsf" | "\\texttt" =>
      { ..options, font: "", font_family: font[1:].to_owned(), }
    "\\textbf" | "\\textmd" =>
      { ..options, font: "", font_weight: font[1:].to_owned(), }
    "\\textit" | "\\textup" =>
      { ..options, font: "", font_shape: font[1:].to_owned(), }
    "\\emph" => {
      let font_shape = if options.font_shape == "textit" {
        "textup"
      } else {
        "textit"
      }
      { ..options, font: "", font_shape, }
    }
    _ => options
  }
}

///|
fn render_spacing_node(
  node : @katex.ParseNode,
  text : String,
  mode : @katex.Mode,
  options : Options,
) -> HtmlNode {
  let class_name = match text {
    "\\nobreak" | "\\allowbreak" =>
      return make_span(["mspace", text[1:].to_owned()], [], options~)
    "~" | "\\nobreakspace" => "nobreak"
    _ => ""
  }
  if mode == Text {
    let ord = make_ord(node, options)
    ord.classes.push(class_name)
    ord
  } else {
    make_span(
      ["mspace", class_name],
      [make_math_symbol(text, mode, options, [])],
      options~,
    )
  }
}

///|
fn make_glue(measurement : @katex.Measurement, options : Options) -> HtmlNode {
  let span = make_span(["mspace"], [], options~)
  span.set_style("margin-right", make_em(calculate_size(measurement, options)))
  span
}
