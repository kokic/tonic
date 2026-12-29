///|
/// Embeds tikzcd diagrams as inline SVG. Using this entry point links the
/// NewCM outlines. Unsupported diagram content is marked in the HTML.
pub fn render_with_tikzcd(
  nodes : Array[@katex.ParseNode],
  config~ : RenderConfig = Default::default(),
) -> String {
  render_html(nodes, config, render_tikzcd)
}

///|
fn tikzcd_error(reason : String, options : Options) -> HtmlNode {
  let message = html_node("symbol", text="[unsupported: tikzcd]")
  let result = make_span(["mord", "katex-error"], [message], options~)
  result.set_attribute("title", reason)
  result.height = 0.75
  result.depth = 0.25
  result.max_font_size = options.size_multiplier
  result
}

///|
fn render_tikzcd(node : @katex.ParseNode, options : Options) -> HtmlNode {
  let fragment = @svg.render_fragment(
    [node],
    max_size=options.max_size,
    min_rule_thickness=options.min_rule_thickness,
  ) catch {
    @svg.RenderError::MissingGlyph(ch, variant) =>
      return tikzcd_error("Missing glyph: \{ch} (\{variant})", options)
    @svg.RenderError::Unsupported(reason) =>
      return tikzcd_error(reason, options)
  }
  let svg = make_svg([], [("viewBox", fragment.view_box), ("role", "img")])
  svg.text = fragment.content
  // KaTeX positions stretchy SVGs absolutely and forces them to fill a wrapper.
  svg.set_style("position", "static")
  svg.set_style("display", "inline-block")
  svg.set_style("stroke", "none")
  svg.set_style("overflow", "visible")
  svg.set_style("width", make_em(fragment.width))
  svg.set_style("height", make_em(fragment.height + fragment.depth))
  svg.set_style("vertical-align", make_em(-fragment.depth))
  svg.width = fragment.width
  svg.height = fragment.height
  svg.depth = fragment.depth
  svg.max_font_size = options.size_multiplier
  let result = make_span(["mord", "tikzcd"], [svg], options~)
  if options.phantom {
    result.set_style("visibility", "hidden")
  }
  result
}
