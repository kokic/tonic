///|
/// One rendered atom in a math list. `atom_type` is `None` for glue-like
/// nodes (explicit spaces, kerns, break markers) that do not participate in
/// TeX's atom-pair spacing rules.
priv struct ExpressionItem {
  box : Box
  atom_type : String?
  scale : Double
  tight : Bool
}

///|
fn expression_spacing_spec() -> @backend.SpacingSpec {
  { thick: "5", medium: "4", thin: "3", operator: "3", }
}

///|
fn expression_mu(amount : String) -> Double {
  match amount {
    "5" => 5.0 / 18.0
    "4" => 4.0 / 18.0
    _ => 3.0 / 18.0
  }
}

///|
fn expression_spacing(left : String, right : String, tight : Bool) -> Double {
  match @backend.math_spacing(left, right, tight, expression_spacing_spec()) {
    Some(amount) => expression_mu(amount)
    None => 0.0
  }
}

///|
/// Joins already-rendered atoms, inserting TeX inter-atom glue. Binary atoms
/// are reclassified before joining so that `mbin` disappears at list edges
/// and next to relations, opens, operators, and punctuation.
fn expression_join(items : Array[ExpressionItem]) -> Box {
  guard items is [first, ..] else { return empty_box() }
  let types : Array[String?] = items.map(item => item.atom_type)
  let indices : Array[Int32] = []
  let spacables : Array[@backend.SpacableItem] = []
  for index, item in items {
    if item.atom_type is Some(atom_type) {
      indices.push(index)
      spacables.push({
        atom_type: Some(atom_type),
        text: index.to_string(),
        baseline: 0,
      })
    }
  }
  if !spacables.is_empty() {
    let cancelled = @backend.cancel_bin_atoms(spacables)
    for slot, index in indices {
      types[index] = cancelled[slot].atom_type
    }
  }
  let out = StringBuilder()
  let mut width = 0.0
  let mut height = first.box.h
  let mut depth = first.box.d
  let mut previous_type : String? = None
  for index, item in items {
    let current_type = types[index]
    if current_type is Some(current) && previous_type is Some(previous) {
      width = width +
        expression_spacing(previous, current, item.tight) * item.scale
    }
    out.write_string(placed(item.box, width, 0))
    width = width + item.box.w
    height = height.max(item.box.h)
    depth = depth.max(item.box.d)
    if current_type is Some(current) {
      previous_type = Some(current)
    }
  }
  { w: width, h: height, d: depth, svg: out.to_string(), }
}

///|
fn expression_style_level(style : @katex.StyleLevel) -> Int32 {
  match style {
    @katex.StyleLevel::DisplayStyle | @katex.StyleLevel::TextStyle => 0
    @katex.StyleLevel::ScriptStyle => 1
    @katex.StyleLevel::ScriptScriptStyle => 2
  }
}

///|
fn expression_math_choice_body(
  display : Array[@katex.ParseNode],
  text : Array[@katex.ParseNode],
  script : Array[@katex.ParseNode],
  scriptscript : Array[@katex.ParseNode],
  ctx : Context,
) -> Array[@katex.ParseNode] {
  if ctx.display {
    display
  } else if ctx.level <= 0 {
    text
  } else if ctx.level == 1 {
    script
  } else {
    scriptscript
  }
}

///|
/// `\displaystyle` and friends change both the style level and the physical
/// size inherited from the surrounding level.
fn expression_style_context(
  ctx : Context,
  style : @katex.StyleLevel,
  reset_font : Bool,
) -> (Context, Double) {
  let level = expression_style_level(style)
  let target = {
    ..ctx,
    display: style == @katex.StyleLevel::DisplayStyle,
    level,
  }
  let child = if reset_font { { ..target, variant: "auto", } } else { target }
  let factor = svg_level_scale(level) / svg_level_scale(ctx.level)
  (child, factor)
}

///|
fn expression_wrap_color(box : Box, color : String) -> Box {
  { ..box, svg: "<g fill=\"" + escape_xml(color) + "\">" + box.svg + "</g>", }
}

///|
fn expression_wrap_href(box : Box, href : String) -> Box {
  { ..box, svg: "<a href=\"" + escape_xml(href) + "\">" + box.svg + "</a>", }
}

///|
fn expression_transform(
  items : Array[ExpressionItem],
  transform : (Box) -> Box,
) -> Array[ExpressionItem] {
  items.map(item => { ..item, box: transform(item.box), })
}

///|
fn expression_scale_items(
  items : Array[ExpressionItem],
  factor : Double,
) -> Array[ExpressionItem] {
  items.map(item => {
    ..item,
    box: scaled(item.box, factor),
    scale: item.scale * factor,
  })
}

///|
/// Renders a node that KaTeX treats as a transparent wrapper. Its children
/// stay in the surrounding math list so atom spacing crosses the wrapper.
fn expression_collect(
  nodes : Array[@katex.ParseNode],
  ctx : Context,
) -> Array[ExpressionItem] raise RenderError {
  let items : Array[ExpressionItem] = []
  let mut index = 0
  while index < nodes.length() {
    let node = nodes[index]
    // `\not` is a marker for the following relation, not a glyph of its own.
    if is_not_marker(node) {
      if index + 1 < nodes.length() {
        let target = nodes[index + 1]
        items.push({
          box: not_negated_box(target, ctx),
          atom_type: node_atom_type(target),
          scale: 1.0,
          tight: !ctx.display && ctx.level >= 1,
        })
        index += 2
      } else {
        items.push({
          box: not_alone_box(),
          atom_type: Some("mrel"),
          scale: 1.0,
          tight: !ctx.display && ctx.level >= 1,
        })
        index += 1
      }
      continue
    }
    match node {
      @katex.ParseNode::Styling(body~, style~, reset_font~, ..) => {
        let (child, factor) = expression_style_context(ctx, style, reset_font)
        items.append(
          expression_scale_items(expression_collect(body, child), factor),
        )
      }
      @katex.ParseNode::Sizing(body~, size~, ..) =>
        items.append(
          expression_scale_items(
            expression_collect(body, ctx),
            @backend.katex_size_multiplier(size),
          ),
        )
      @katex.ParseNode::Color(body~, color~, ..) =>
        items.append(
          expression_transform(expression_collect(body, ctx), box => {
            expression_wrap_color(box, color)
          }),
        )
      @katex.ParseNode::HBox(body~, ..) =>
        items.append(expression_collect(body, { ..ctx, variant: "normal", }))
      @katex.ParseNode::Href(href~, body~, ..) =>
        items.append(
          expression_transform(expression_collect(body, ctx), box => {
            expression_wrap_href(box, href)
          }),
        )
      @katex.ParseNode::Html(body~, ..) =>
        items.append(expression_collect(body, ctx))
      @katex.ParseNode::MathChoice(display~, text~, script~, scriptscript~, ..) =>
        items.append(
          expression_collect(
            expression_math_choice_body(
              display, text, script, scriptscript, ctx,
            ),
            ctx,
          ),
        )
      @katex.ParseNode::HtmlMathML(html~, mathml~, ..) =>
        if uses_semantic_mathml(mathml) {
          items.push({
            box: html_mathml_box(html, mathml, ctx),
            atom_type: node_atom_type(node),
            scale: 1.0,
            tight: !ctx.display && ctx.level >= 1,
          })
        } else {
          items.append(expression_collect(html, ctx))
        }
      @katex.ParseNode::OrdGroup(body~, semisimple=true, ..) =>
        items.append(expression_collect(body, ctx))
      @katex.ParseNode::Phantom(body~, ..) =>
        items.append(
          expression_collect(body, ctx).map(item => {
            ..item,
            box: { ..item.box, svg: "", },
          }),
        )
      _ =>
        items.push({
          box: render_node(node, ctx),
          atom_type: node_atom_type(node),
          scale: 1.0,
          tight: !ctx.display && ctx.level >= 1,
        })
    }
    index += 1
  }
  items
}

///|
/// Renders a math list in the current style. Spacing is based on the outer
/// atom class of each child, as in TeX's math-list-to-hlist conversion.
fn expression(
  nodes : Array[@katex.ParseNode],
  ctx : Context,
) -> Box raise RenderError {
  expression_join(expression_collect(nodes, ctx))
}

///|
/// The atom class used for TeX spacing. `None` marks glue and structural
/// nodes that do not take part in atom-pair spacing.
fn node_atom_type(node : @katex.ParseNode) -> String? {
  match node {
    @katex.ParseNode::Atom(family~, ..) =>
      Some(@backend.atom_family_name(family))
    @katex.ParseNode::MClass(mclass~, ..)
    | @katex.ParseNode::Pmb(mclass~, ..)
    | @katex.ParseNode::DelimSizing(mclass~, ..) =>
      Some(@backend.atom_family_name(mclass))
    @katex.ParseNode::MathOrd(..)
    | @katex.ParseNode::TextOrd(..)
    | @katex.ParseNode::Raw(..)
    | @katex.ParseNode::ColorToken(..)
    | @katex.ParseNode::AccentToken(..)
    | @katex.ParseNode::Text(..)
    | @katex.ParseNode::Verb(..)
    | @katex.ParseNode::OrdGroup(..)
    | @katex.ParseNode::MathChoice(..)
    | @katex.ParseNode::Size(..)
    | @katex.ParseNode::Url(..)
    | @katex.ParseNode::ReflectBox(..)
    | @katex.ParseNode::Rule(..)
    | @katex.ParseNode::IncludeGraphics(..)
    | @katex.ParseNode::Tag(..)
    | @katex.ParseNode::Sqrt(..)
    | @katex.ParseNode::GenFrac(..)
    | @katex.ParseNode::Overline(..)
    | @katex.ParseNode::Underline(..)
    | @katex.ParseNode::Phantom(..)
    | @katex.ParseNode::VPhantom(..)
    | @katex.ParseNode::HorizBrace(..)
    | @katex.ParseNode::Enclose(..)
    | @katex.ParseNode::Array(..)
    | @katex.ParseNode::CdLabel(..) => Some("mord")
    @katex.ParseNode::OperatorToken(..)
    | @katex.ParseNode::Op(..)
    | @katex.ParseNode::OperatorName(..) => Some("mop")
    @katex.ParseNode::LeftRight(..)
    | @katex.ParseNode::LeftRightRight(..)
    | @katex.ParseNode::Middle(..) => Some("minner")
    @katex.ParseNode::HtmlMathML(mathml~, ..) =>
      if is_not_mathml(mathml) {
        Some("mrel")
      } else {
        match mathml {
          [single] => node_atom_type(single)
          _ => Some("mord")
        }
      }
    @katex.ParseNode::XArrow(..) => Some("mrel")
    @katex.ParseNode::Font(body~, ..)
    | @katex.ParseNode::VCenter(body~, ..)
    | @katex.ParseNode::RaiseBox(body~, ..)
    | @katex.ParseNode::Lap(body~, ..)
    | @katex.ParseNode::Smash(body~, ..) => node_atom_type(body)
    @katex.ParseNode::Accent(base~, ..) => node_atom_type(base)
    @katex.ParseNode::AccentUnder(base~, ..) => node_atom_type(base)
    @katex.ParseNode::CdParent(fragment~, ..) => node_atom_type(fragment)
    @katex.ParseNode::SupSub(base=None, ..) => Some("mord")
    @katex.ParseNode::SupSub(base=Some(base), ..) => node_atom_type(base)
    @katex.ParseNode::Styling(body~, ..)
    | @katex.ParseNode::Sizing(body~, ..)
    | @katex.ParseNode::Color(body~, ..)
    | @katex.ParseNode::HBox(body~, ..)
    | @katex.ParseNode::Href(body~, ..)
    | @katex.ParseNode::Html(body~, ..) =>
      match body.filter(n => node_atom_type(n) is Some(_)) {
        [single] => node_atom_type(single)
        _ => Some("mord")
      }
    @katex.ParseNode::Spacing(..)
    | @katex.ParseNode::Kern(..)
    | @katex.ParseNode::Cr(..)
    | @katex.ParseNode::Infix(..)
    | @katex.ParseNode::Internal(..)
    | @katex.ParseNode::EnvironmentEnd(..) => None
  }
}
