///|
#derive(Debug)
pub(all) suberror RenderError {
  MissingGlyph(Char, String)
  Unsupported(String)
}

///|
/// `level` counts script reductions: 0 = text/display, 1 = script, 2 = scriptscript.
priv struct Context {
  display : Bool
  level : Int32
  cramped : Bool
  variant : String
  max_size : Double
  min_rule_thickness : Double
}

///|
impl Default for Context with fn default() {
  {
    display: false,
    level: 0,
    cramped: false,
    variant: "auto",
    max_size: 1.0 / 0.0,
    min_rule_thickness: 0.0,
  }
}

///|
fn Context::script(self : Context) -> Context {
  { ..self, display: false, level: (self.level + 1).min(2), }
}

///|
fn Context::fraction_child(self : Context) -> Context {
  if self.display {
    { ..self, display: false, }
  } else {
    self.script()
  }
}

///|
fn Context::cramp(self : Context) -> Context {
  { ..self, cramped: true, }
}

///|
fn measure(
  value : @katex.Measurement,
  ctx : Context,
) -> Double raise RenderError {
  let absolute_scale = svg_level_scale(ctx.level)
  let unit = match value.unit {
    "em" => 1.0
    "ex" => 0.431
    "mu" => 1.0 / 18
    "px" => 1.0 / 16 / absolute_scale
    unit => {
      let pt = match unit {
        "pt" => 1.0
        "pc" => 12.0
        "bp" => 72.27 / 72
        "in" => 72.27
        "cm" => 72.27 / 2.54
        "mm" => 72.27 / 25.4
        "dd" => 1238.0 / 1157
        "cc" => 14856.0 / 1157
        "nd" => 685.0 / 642
        "nc" => 1370.0 / 107
        "sp" => 1.0 / 65536
        _ => raise Unsupported("TeX unit: " + unit)
      }
      pt / 10 / absolute_scale
    }
  }
  // Shifts can move ink arbitrarily far in either direction.
  (value.number * unit).clamp(min=-ctx.max_size, max=ctx.max_size)
}

///|
fn render_node(node : @katex.ParseNode, ctx : Context) -> Box raise RenderError {
  if atom_node(node, ctx) is Some(box) {
    return box
  }
  if layout_node(node, ctx) is Some(box) {
    return box
  }
  if decor_node(node, ctx) is Some(box) {
    return box
  }
  raise Unsupported("unhandled parse node: " + node.to_json().stringify())
}

///|
/// A rendered SVG's children and viewport. Dimensions are in local em;
/// height is measured above the baseline, depth below it.
pub struct Fragment {
  width : Double
  height : Double
  depth : Double
  view_box : String
  content : String
}

///|
/// Limits apply in local em to explicit lengths and math rules, not to the
/// assembled fragment or to the diagram's arrow strokes.
pub fn render_fragment(
  nodes : Array[@katex.ParseNode],
  display_mode~ : Bool = false,
  max_size? : Double,
  min_rule_thickness? : Double,
) -> Fragment raise RenderError {
  let defaults : Context = Default::default()
  let limit = max_size.unwrap_or(defaults.max_size)
  let max_size = if limit > 0 { limit } else { 0.0 }
  let min_rule_thickness = min_rule_thickness.unwrap_or(
    defaults.min_rule_thickness,
  )
  let box = expression(nodes, {
    ..defaults,
    display: display_mode,
    max_size,
    min_rule_thickness,
  })
  let width = box.w.max(0)
  let total = (box.h + box.d).max(0)
  let view = "0 \{number(-1000 * box.h)} \{number((1000.0 * width).max(1))} \{number((1000.0 * total).max(1))}"
  {
    width,
    height: box.h,
    depth: box.d,
    view_box: view,
    content: "<g fill=\"currentColor\" transform=\"scale(1,-1)\">\{box.svg}</g>",
  }
}

///|
/// Produces a self-contained, baseline-aligned SVG using NewCM outlines.
/// Does not consult host fonts or load external images.
pub fn render(
  nodes : Array[@katex.ParseNode],
  display_mode~ : Bool = false,
) -> String raise RenderError {
  let fragment = render_fragment(nodes, display_mode~)
  let total = (fragment.height + fragment.depth).max(0)
  fn ex(em : Double) -> String {
    number(em / 0.442, precision=1000) + "ex"
  }
  "<svg xmlns=\"http://www.w3.org/2000/svg\" role=\"img\" width=\"\{ex(fragment.width)}\" height=\"\{ex(total)}\" viewBox=\"\{fragment.view_box}\" style=\"vertical-align:\{ex(-fragment.depth)};overflow:visible\">\{fragment.content}</svg>"
}
