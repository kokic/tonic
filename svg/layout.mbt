///|
/// SVG math layout: fractions, radicals, scripts/limits, large operators and
/// fences.  Metric and rule values follow MathJax 4.1.3 / NewCM; geometry is
/// expressed in the local em of `ctx`.

///|
/// MathJax's font parameters are global TeX fontdimens, not style-dependent,
/// so every metric has exactly one value in NewCM.  The `Context` argument is
/// kept because layout passes it through every call.
fn svg_metric(name : String, _ctx : Context) -> Double {
  match name {
    "xHeight" => 0.442
    "num1" => 0.676
    "num2" => 0.394
    "num3" => 0.444
    "denom1" => 0.686
    "denom2" => 0.345
    "sup1" => 0.413
    "sup2" => 0.363
    "sup3" => 0.289
    "sub1" => 0.15
    "sub2" => 0.247
    "supDrop" => 0.386
    "subDrop" => 0.05
    "axisHeight" => 0.25
    "ruleThickness" => 0.06
    "surdHeight" => 0.06
    "bigOpSpacing1" => 0.111
    "bigOpSpacing2" => 0.167
    "bigOpSpacing3" => 0.2
    "bigOpSpacing4" => 0.6
    "bigOpSpacing5" => 0.1
    "scriptspace" => 0.05
    "nulldelimiterspace" => 0.12
    "extraIc" => 0.033
    _ => 0.0
  }
}

///|
fn svg_is_display(ctx : Context) -> Bool {
  ctx.display && ctx.level == 0
}

///|
fn svg_level_scale(level : Int32) -> Double {
  if level <= 0 {
    1.0
  } else if level == 1 {
    0.7071067811865476
  } else {
    0.5
  }
}

///|
fn svg_scale_child(box : Box, parent : Context, child : Context) -> Box {
  let factor = svg_level_scale(child.level) / svg_level_scale(parent.level)
  if factor == 1.0 {
    box
  } else {
    scaled(box, factor)
  }
}

///|
fn svg_make_box(w : Double, h : Double, d : Double, svg : String) -> Box {
  { w, h, d, svg, }
}

///|
fn svg_units(value : Double) -> String {
  number(value * 1000.0)
}

///|
fn svg_operator_name(text : String) -> String {
  match text.strip_prefix("\\") {
    Some(view) => StringView::to_owned(view)
    None => text
  }
}

///|
/// Maps a TeX delimiter token to the NewCM character that carries delimiter
/// data.  TeX treats `<`/`>` as angle fences; every named delimiter
/// (`\lvert`, `\lfloor`, `\uparrow`, ...) comes from the symbol registry.
fn svg_normalize_delim(text : String) -> String {
  match text {
    "<" | "\\lt" => "⟨"
    ">" | "\\gt" => "⟩"
    _ => {
      let resolved = symbol(text, @katex.Mode::Math)
      if resolved == "" {
        text
      } else {
        resolved
      }
    }
  }
}

///|
/// One NewCM glyph as a box.  `advance_ic` selects MathJax's `<mo>` advance
/// (glyph width + italic correction, `copySkewIC`); assembly pieces use the
/// raw advance so their centring matches MathJax's `getChar`.
fn svg_glyph_box(
  ch : Char,
  variant : String,
  advance_ic : Bool,
) -> Box raise RenderError {
  guard @font.lookup(ch, variant) is Some(g) else {
    raise MissingGlyph(ch, variant)
  }
  let svg = if g.path == "" { "" } else { "<path d=\"" + g.path + "\"/>" }
  svg_make_box(if advance_ic { g.w + g.ic } else { g.w }, g.h, g.d, svg)
}

///|
/// A delimiter glyph with MathJax's `<mo>` advance.  The correction matters
/// for the radical, whose hook overhangs the advance.
fn svg_delimiter_glyph(ch : Char, variant : String) -> Box raise RenderError {
  svg_glyph_box(ch, variant, true)
}

///|
/// One part of a delimiter assembly: 0 = top, 1 = extender, 2 = bottom,
/// 3 = middle.  A `0` character means NewCM does not provide that part.
fn svg_delimiter_part(
  data : @font.Delimiter,
  index : Int32,
) -> Box? raise RenderError {
  if index >= data.stretch.length() || data.stretch[index] == '\u{0}' {
    return None
  }
  let variant = if index < data.stretch_variants.length() {
    data.stretch_variants[index]
  } else {
    "normal"
  }
  Some(svg_glyph_box(data.stretch[index], variant, false))
}

///|
/// The height an assembled delimiter really takes.  MathJax's
/// `checkExtendedHeight` snaps fonts that only grow in fixed steps (the
/// radical's `full_ext`) upwards to the next step.
fn svg_extended_height(total : Double, data : @font.Delimiter) -> Double {
  if data.full_ext.length() != 2 {
    return total
  }
  let interval = data.full_ext[0]
  let minimum = data.full_ext[1]
  if interval <= 0.0 {
    total
  } else {
    minimum + ((total - minimum).max(0.0) / interval).ceil() * interval
  }
}

///|
/// The overlap MathJax keeps between adjacent delimiter pieces.
let svg_delimiter_fuzz : Double = 0.07

///|
/// One stretchy extender.  MathJax draws a single glyph 1.5 times as tall as
/// the free space and clips it with a nested viewport, so the straight middle
/// of the glyph fills the gap without seams.
fn svg_delimiter_extender(
  part : Box,
  width : Double,
  height : Double,
  y : Double,
) -> String {
  let part_total = part.h + part.d
  guard height > 0.0 && part_total > 0.0 else { return "" }
  let scale = 1.5 * height / part_total
  let offset = (scale * (part.h - part.d) - height) / 2.0
  let w = svg_units(part.w)
  let h = svg_units(height)
  let x = svg_units((width - part.w) / 2.0)
  // KaTeX styles every descendant SVG. CSS px here are local SVG user units.
  let style = "position:static;width:\{w}px;height:\{h}px;overflow:hidden;fill:inherit;stroke:none"
  let view = "0 \{svg_units(offset)} \{w} \{h}"
  "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\{w}\" height=\"\{h}\" x=\"\{x}\" y=\"\{svg_units(y)}\" style=\"\{style}\" viewBox=\"\{view}\">" +
  "<g transform=\"scale(1,\{number(scale, precision=1000)})\">\{part.svg}</g></svg>"
}

///|
/// Assembles a vertical delimiter from NewCM pieces, following MathJax's
/// `stretchVertical`.  `symmetric` centres the result on the math axis; the
/// radical asks for an exact, asymmetric extent instead.
fn svg_assembled_delimiter(
  data : @font.Delimiter,
  h : Double,
  d : Double,
  symmetric : Bool,
  ctx : Context,
) -> Box? raise RenderError {
  let ext = match svg_delimiter_part(data, 1) {
    Some(part) => part
    None => return None
  }
  let axis = svg_metric("axisHeight", ctx)
  let total = h + d
  let extended = svg_extended_height(total, data).max(data.min_size)
  let (height, depth) = if symmetric {
    (extended / 2.0 + axis, extended / 2.0 - axis)
  } else if (extended - total).abs() < 0.000000001 {
    (h, d)
  } else {
    let nominal = data.h + data.d
    if nominal > 0.0 {
      (extended * data.h / nominal, extended * data.d / nominal)
    } else {
      (extended, 0.0)
    }
  }
  let width = if data.w > 0.0 { data.w } else { ext.w }
  let top = svg_delimiter_part(data, 0)
  let bottom = svg_delimiter_part(data, 2)
  let top_overlap = match top {
    Some(part) => (part.h + part.d - svg_delimiter_fuzz).max(0.0)
    None => 0.0
  }
  let bottom_overlap = match bottom {
    Some(part) => (part.h + part.d - svg_delimiter_fuzz).max(0.0)
    None => 0.0
  }
  let pieces : Array[String] = []
  match top {
    Some(part) =>
      pieces.push(placed(part, (width - part.w) / 2.0, height - part.h))
    None => ()
  }
  match svg_delimiter_part(data, 3) {
    Some(middle) => {
      // Curly braces have a middle piece; each half grows separately.
      let middle_y = (middle.d - middle.h) / 2.0 + axis
      let middle_top = middle.h + middle_y
      let middle_bottom = middle.d - middle_y
      pieces.push(placed(middle, (width - middle.w) / 2.0, middle_y))
      pieces.push(
        svg_delimiter_extender(
          ext,
          width,
          height - middle_top - top_overlap,
          middle_top,
        ),
      )
      pieces.push(
        svg_delimiter_extender(
          ext,
          width,
          depth - middle_bottom - bottom_overlap,
          bottom_overlap - depth,
        ),
      )
    }
    None =>
      pieces.push(
        svg_delimiter_extender(
          ext,
          width,
          height + depth - top_overlap - bottom_overlap,
          bottom_overlap - depth,
        ),
      )
  }
  match bottom {
    Some(part) =>
      pieces.push(placed(part, (width - part.w) / 2.0, part.d - depth))
    None => ()
  }
  Some(svg_make_box(width, height, depth, pieces.join("")))
}

///|
fn svg_first_char(text : String) -> Char? {
  for ch in text {
    return Some(ch)
  }
  None
}

///|
fn svg_stretch_box_vertical(
  box : Box,
  h : Double,
  d : Double,
  axis : Double,
) -> Box {
  let total = h + d
  let glyph_total = box.h + box.d
  if glyph_total <= 0.0 {
    return svg_make_box(box.w, h, d, "")
  }
  let scale_y = total / glyph_total
  let glyph_center = (box.h - box.d) / 2.0
  let dy = axis - scale_y * glyph_center
  let svg = "<g transform=\"translate(0," +
    svg_units(dy) +
    ") scale(1," +
    number(scale_y, precision=1000) +
    ")\">" +
    box.svg +
    "</g>"
  svg_make_box(box.w, h, d, svg)
}

///|
/// Last resort for a delimiter that has no NewCM size data: the plain glyph,
/// scaled vertically so the fence never collapses.  A missing glyph raises
/// instead of leaving a silent hole.
fn svg_fallback_delimiter(
  text : String,
  h : Double,
  d : Double,
  ctx : Context,
) -> Box raise RenderError {
  let box = chars(text, ctx.variant) catch { _ => chars(text, "normal") }
  svg_stretch_box_vertical(box, h, d, (h - d) / 2.0)
}

///|
/// Builds a vertical delimiter of at least `h` above and `d` below the
/// baseline.  `threshold` is the height a fixed size must reach; the assembly
/// path uses the full requested extent, as MathJax separates the delimiter
/// factor/shortfall from the realized delimiter height.
///
/// The flag reports whether the delimiter was assembled from pieces (or
/// scaled as a last resort); radical layout keys off it, like MathJax's
/// negative delimiter size.
fn svg_vertical_delimiter(
  text : String,
  h : Double,
  d : Double,
  threshold : Double,
  symmetric : Bool,
  ctx : Context,
) -> (Box, Bool) raise RenderError {
  let data = match svg_first_char(text) {
    Some(ch) => @font.delimiter(ch)
    None => None
  }
  let data = match data {
    Some(data) if data.vertical => data
    _ => return (svg_fallback_delimiter(text, h, d, ctx), true)
  }
  for index, size in data.sizes {
    if size >= threshold - 0.000000001 {
      let box = svg_delimiter_glyph(
        data.size_chars[index],
        data.size_variants[index],
      )
      return (box, false)
    }
  }
  match svg_assembled_delimiter(data, h, d, symmetric, ctx) {
    Some(box) => (box, true)
    None => {
      // NewCM has no stretchy pieces for this character (for example angle
      // brackets): TeX keeps the largest fixed size, which is the tallest
      // delimiter the font can make.
      let last = data.sizes.length() - 1
      if last < 0 {
        (svg_fallback_delimiter(text, h, d, ctx), true)
      } else {
        (
          svg_delimiter_glyph(data.size_chars[last], data.size_variants[last]),
          false,
        )
      }
    }
  }
}

///|
fn svg_delimiter_box(
  text : String,
  h : Double,
  d : Double,
  threshold : Double,
  ctx : Context,
) -> Box raise RenderError {
  svg_vertical_delimiter(text, h, d, threshold, true, ctx).0
}

///|
/// Builds a delimiter box of at least the requested height/depth.  The
/// delimiter is centred on the math axis and grows according to the
/// TeX/MathJax delimiter factor and shortfall.
fn delimiter(
  text : String,
  h : Double,
  d : Double,
  ctx : Context,
) -> Box raise RenderError {
  let normalized = svg_normalize_delim(text)
  if normalized == "." {
    // A null delimiter still advances by `nulldelimiterspace`, as in KaTeX.
    return svg_make_box(svg_metric("nulldelimiterspace", ctx), 0.0, 0.0, "")
  }
  let axis = svg_metric("axisHeight", ctx)
  let dist = (h - axis).max(d + axis).max(0.0)
  // MathJax grows a fence to `max(s*factor, s-shortfall)`, but assembles it
  // from pieces at exactly `s`, so the two heights are kept apart.
  let requested = 2.0 * dist
  let threshold = (requested * 0.901).max(requested - 0.3)
  svg_delimiter_box(
    normalized,
    requested / 2.0 + axis,
    requested / 2.0 - axis,
    threshold,
    ctx,
  )
}

///|
fn svg_fixed_delimiter(
  text : String,
  total : Double,
  ctx : Context,
) -> Box raise RenderError {
  let normalized = svg_normalize_delim(text)
  if normalized == "." {
    // A null delimiter still advances by `nulldelimiterspace`, as in KaTeX.
    return svg_make_box(svg_metric("nulldelimiterspace", ctx), 0.0, 0.0, "")
  }
  let axis = svg_metric("axisHeight", ctx)
  svg_delimiter_box(
    normalized,
    total / 2.0 + axis,
    total / 2.0 - axis,
    total,
    ctx,
  )
}

///|
fn svg_layout_fraction(
  numer : @katex.ParseNode,
  denom : @katex.ParseNode,
  continued : Bool,
  has_bar_line : Bool,
  bar_size : @katex.Measurement?,
  left_delim : String?,
  right_delim : String?,
  ctx : Context,
) -> Box raise RenderError {
  let child_ctx = ctx.fraction_child()
  let denom_ctx = child_ctx.cramp()
  let mut num = svg_scale_child(render_node(numer, child_ctx), ctx, child_ctx)
  let den = svg_scale_child(render_node(denom, denom_ctx), ctx, denom_ctx)
  if continued {
    num = svg_make_box(num.w, num.h.max(0.85), num.d.max(0.35), num.svg)
  }
  let display = svg_is_display(ctx)
  let axis = svg_metric("axisHeight", ctx)
  let rule_thickness = svg_metric("ruleThickness", ctx)
  let thickness = if has_bar_line {
    bar_size
    .map_or(rule_thickness, size => measure(size, ctx))
    .max(ctx.min_rule_thickness)
  } else {
    0.0
  }
  let mut num_y = 0.0
  let mut den_y = 0.0
  if has_bar_line {
    let t_line = (if display { 3.5 } else { 1.5 }) * thickness
    let u = (if display {
        svg_metric("num1", ctx)
      } else {
        svg_metric("num2", ctx)
      }) -
      axis -
      t_line
    let v = (if display {
        svg_metric("denom1", ctx)
      } else {
        svg_metric("denom2", ctx)
      }) +
      axis -
      t_line
    num_y = axis + t_line + num.d.max(u)
    den_y = axis - t_line - den.h.max(v)
  } else {
    let mut u = if display {
      svg_metric("num1", ctx)
    } else {
      svg_metric("num3", ctx)
    }
    let mut v = if display {
      svg_metric("denom1", ctx)
    } else {
      svg_metric("denom2", ctx)
    }
    let minimum = (if display { 7.0 } else { 3.0 }) * rule_thickness
    let q = u - num.d - (den.h - v)
    if q < minimum {
      u = u + (minimum - q) / 2.0
      v = v + (minimum - q) / 2.0
    }
    num_y = u
    den_y = -v
  }
  let with_delims = left_delim is Some(_) || right_delim is Some(_)
  let pad = if with_delims {
    0.0
  } else {
    svg_metric("nulldelimiterspace", ctx)
  }
  let line_pad = if has_bar_line { 0.1 } else { 0.0 }
  let content_width = num.w.max(den.w)
  let width = content_width + 2.0 * (pad + line_pad)
  let num_x = pad + line_pad + (content_width - num.w) / 2.0
  let den_x = pad + line_pad + (content_width - den.w) / 2.0
  let mut h = (num_y + num.h).max(den_y + den.h).max(0.0)
  let mut d = (-(num_y - num.d)).max(-(den_y - den.d)).max(0.0)
  let mut svg = placed(num, num_x, num_y) + placed(den, den_x, den_y)
  if has_bar_line {
    let line_y = axis - thickness / 2.0
    svg = svg + rect(pad, line_y, content_width + 2.0 * line_pad, thickness)
    h = h.max(line_y + thickness)
    d = d.max(-line_y)
  }
  let fraction = svg_make_box(width, h, d, svg)
  let delims_total = if svg_is_display(ctx) {
    2.0
  } else if ctx.level == 0 {
    1.2
  } else {
    0.99
  }
  let with_left = match left_delim {
    Some(delim) => {
      let left = svg_fixed_delimiter(delim, delims_total, ctx)
      let w = left.w + fraction.w
      let h = left.h.max(fraction.h)
      let d = left.d.max(fraction.d)
      svg_make_box(w, h, d, left.svg + placed(fraction, left.w, 0.0))
    }
    None => fraction
  }
  let with_right = if continued {
    with_left
  } else {
    match right_delim {
      Some(delim) => {
        let right = svg_fixed_delimiter(delim, delims_total, ctx)
        let w = with_left.w + right.w
        let h = with_left.h.max(right.h)
        let d = with_left.d.max(right.d)
        svg_make_box(w, h, d, with_left.svg + placed(right, with_left.w, 0.0))
      }
      None => with_left
    }
  }
  with_right
}

///|
fn svg_layout_sqrt(
  body : @katex.ParseNode,
  index : @katex.ParseNode?,
  ctx : Context,
) -> Box raise RenderError {
  let body_ctx = ctx.cramp()
  let base = svg_scale_child(render_node(body, body_ctx), ctx, body_ctx)
  let display = svg_is_display(ctx)
  let rule = svg_metric("ruleThickness", ctx).max(ctx.min_rule_thickness)
  let surd_height = svg_metric("surdHeight", ctx)
  let x_height = svg_metric("xHeight", ctx)
  let p = if display { x_height } else { rule }
  let desired = base.h + base.d + rule + surd_height + p / 4.0
  // MathJax asks the radical for exactly the height the body needs
  // (`exact`), so the delimiter factor and shortfall do not apply.
  let (surd, stretched) = svg_vertical_delimiter(
    "√",
    desired - base.d,
    base.d,
    desired,
    false,
    ctx,
  )
  let surd_total = surd.h + surd.d
  let q = if surd_total > desired + 0.0005 {
    (surd_total - (desired - rule - surd_height - p / 2.0)) / 2.0
  } else {
    surd_height + p / 4.0
  }
  let ascent = base.h + q + rule
  // MathJax draws the radical rule `surd_height` scaled by the style, which is
  // thinner than a fraction rule in script styles; box metrics keep the
  // unscaled `surd_height` of `computeBBox`.
  let bar_height = (surd_height * svg_level_scale(ctx.level)).max(
    ctx.min_rule_thickness,
  )
  let drawn_ascent = base.h + q + bar_height
  let surd_y = drawn_ascent - surd.h
  let depth = (surd_total - ascent).max(base.d)
  let surd_advance = surd.w
  let bar = rect(surd_advance, drawn_ascent - bar_height, base.w, bar_height)
  let radical = svg_make_box(
    surd_advance + base.w,
    ascent + surd_height,
    depth,
    placed(surd, 0.0, surd_y) + bar + placed(base, surd_advance, 0.0),
  )
  match index {
    None => radical
    Some(root_node) => {
      let root_ctx = ctx.script().script()
      let root = svg_scale_child(
        render_node(root_node, root_ctx),
        ctx,
        root_ctx,
      )
      let offset = (if stretched { 0.5 } else { 0.6 }) * surd_advance
      let root_y = drawn_ascent -
        (if stretched { surd_total - 1.9 } else { 0.45 * surd_total }) +
        root.d.max(0.0)
      let surd_x = (root.w - offset).max(0.0)
      let root_x = (offset - root.w).max(0.0)
      let width = root.w.max(surd_x + radical.w)
      let height = (root_y + root.h).max(radical.h)
      svg_make_box(
        width,
        height,
        depth,
        placed(root, root_x, root_y) + placed(radical, surd_x, 0.0),
      )
    }
  }
}

///|
fn svg_char_base(node : @katex.ParseNode?) -> Bool {
  match node {
    None => false
    Some(node) =>
      match node {
        @katex.ParseNode::MathOrd(..)
        | @katex.ParseNode::TextOrd(..)
        | @katex.ParseNode::Atom(..)
        | @katex.ParseNode::OperatorToken(..)
        | @katex.ParseNode::AccentToken(..) => true
        @katex.ParseNode::OrdGroup(body=[child], ..)
        | @katex.ParseNode::Color(body=[child], ..)
        | @katex.ParseNode::Font(body=child, ..) => svg_char_base(Some(child))
        _ => false
      }
  }
}

///|
fn svg_side_scripts(
  base : Box,
  is_char : Bool,
  sup : Box?,
  sub : Box?,
  ctx : Context,
  sup_italic~ : Double = 0.0,
) -> Box {
  guard sup is Some(_) || sub is Some(_) else { return base }
  let x_height = svg_metric("xHeight", ctx)
  let rule = svg_metric("ruleThickness", ctx)
  let script_factor = svg_level_scale((ctx.level + 1).min(2)) /
    svg_level_scale(ctx.level)
  let script_x = base.w + svg_metric("extraIc", ctx)
  let mut sup_shift = 0.0
  let mut sub_shift = 0.0
  match sup {
    Some(sup_box) => {
      let p = if ctx.cramped {
        svg_metric("sup3", ctx)
      } else if svg_is_display(ctx) {
        svg_metric("sup1", ctx)
      } else {
        svg_metric("sup2", ctx)
      }
      let base_height = if is_char {
        0.0
      } else {
        base.h - svg_metric("supDrop", ctx) * script_factor
      }
      sup_shift = base_height.max(p).max(sup_box.d + 0.25 * x_height)
    }
    None => ()
  }
  match sub {
    Some(sub_box) => {
      let base_depth = if is_char {
        0.0
      } else {
        base.d + svg_metric("subDrop", ctx) * script_factor
      }
      let minimum = match sup {
        Some(_) => svg_metric("sub2", ctx)
        None => svg_metric("sub1", ctx)
      }
      sub_shift = base_depth.max(minimum).max(sub_box.h - 0.8 * x_height)
    }
    None => ()
  }
  match (sup, sub) {
    (Some(sup_box), Some(sub_box)) => {
      let gap = sup_shift - sup_box.d - (sub_box.h - sub_shift)
      let minimum = 3.0 * rule
      if gap < minimum {
        sub_shift = sub_shift + (minimum - gap)
        let correction = 0.8 * x_height - (sup_shift - sup_box.d)
        if correction > 0.0 {
          sup_shift = sup_shift + correction
          sub_shift = sub_shift - correction
        }
      }
    }
    _ => ()
  }
  let height = match sup {
    Some(sup_box) => base.h.max(sup_shift + sup_box.h)
    None => base.h
  }
  let depth = match sub {
    Some(sub_box) => base.d.max(sub_shift + sub_box.d)
    None => base.d
  }
  let sup_x = script_x + sup_italic
  let mut width = script_x
  let mut svg = placed(base, 0.0, 0.0)
  match sup {
    Some(sup_box) => {
      width = width.max(sup_x + sup_box.w)
      svg = svg + placed(sup_box, sup_x, sup_shift)
    }
    None => ()
  }
  match sub {
    Some(sub_box) => {
      width = width.max(script_x + sub_box.w)
      svg = svg + placed(sub_box, script_x, -sub_shift)
    }
    None => ()
  }
  width = width + svg_metric("scriptspace", ctx)
  svg_make_box(width, height, depth, svg)
}

///|
fn svg_limits(base : Box, sup : Box?, sub : Box?, ctx : Context) -> Box {
  let over_k = match sup {
    Some(over) =>
      svg_metric("bigOpSpacing1", ctx).max(
        svg_metric("bigOpSpacing3", ctx) - over.d.max(0.0),
      )
    None => 0.0
  }
  let under_k = match sub {
    Some(under) =>
      svg_metric("bigOpSpacing2", ctx).max(
        svg_metric("bigOpSpacing4", ctx) - under.h,
      )
    None => 0.0
  }
  let over_y = match sup {
    Some(over) => base.h + over_k + over.d
    None => 0.0
  }
  let under_y = match sub {
    Some(under) => -(base.d + under_k + under.h)
    None => 0.0
  }
  let content_width = match (sup, sub) {
    (Some(over), Some(under)) => base.w.max(over.w).max(under.w)
    (Some(over), None) => base.w.max(over.w)
    (None, Some(under)) => base.w.max(under.w)
    (None, None) => base.w
  }
  let spacing = svg_metric("bigOpSpacing5", ctx)
  let mut height = base.h
  let mut depth = base.d
  match sup {
    Some(over) => {
      height = height.max(over_y + over.h)
      depth = depth.max(over.d - over_y)
    }
    None => ()
  }
  match sub {
    Some(under) => {
      depth = depth.max(-under_y + under.d)
      height = height.max(under_y + under.h)
    }
    None => ()
  }
  match (sup, sub) {
    (Some(_), Some(_)) => {
      height = height + spacing
      depth = depth + spacing
    }
    (Some(_), None) => height = height + spacing
    (None, Some(_)) => depth = depth + spacing
    (None, None) => ()
  }
  let base_x = (content_width - base.w) / 2.0
  let mut svg = placed(base, base_x, 0.0)
  match sup {
    Some(over) =>
      svg = svg + placed(over, (content_width - over.w) / 2.0, over_y)
    None => ()
  }
  match sub {
    Some(under) =>
      svg = svg + placed(under, (content_width - under.w) / 2.0, under_y)
    None => ()
  }
  svg_make_box(content_width, height, depth, svg)
}

///|
fn svg_op_base(
  content : @katex.OperatorContent,
  suppress_shift : Bool,
  ctx : Context,
) -> Box raise RenderError {
  let display = svg_is_display(ctx)
  let mut base = match content {
    @katex.OperatorContent::SymbolOperator(name) => {
      let text = symbol(name, @katex.Mode::Math)
      let large = display && name != "\\smallint"
      if large {
        chars(text, "-largeop") catch {
          _ => chars(text, "normal")
        }
      } else {
        chars(text, "normal")
      }
    }
    @katex.OperatorContent::BodyOperator(body) => expression(body, ctx)
    @katex.OperatorContent::NamedOperator(name) =>
      chars(svg_operator_name(name), "normal")
  }
  let is_symbol = match content {
    @katex.OperatorContent::SymbolOperator(_) => true
    _ => false
  }
  if is_symbol && !suppress_shift {
    let axis = svg_metric("axisHeight", ctx)
    let shift = (base.h - base.d) / 2.0 - axis
    if shift != 0.0 {
      base = svg_make_box(
        base.w,
        base.h - shift,
        base.d + shift,
        placed(base, 0.0, -shift),
      )
    }
  }
  base
}

///|
fn svg_op_ic(content : @katex.OperatorContent, ctx : Context) -> Double {
  match content {
    @katex.OperatorContent::SymbolOperator(name) => {
      let text = symbol(name, @katex.Mode::Math)
      let ch = match svg_first_char(text) {
        Some(ch) => ch
        None => return 0.0
      }
      let variant = if svg_is_display(ctx) && name != "\\smallint" {
        "-largeop"
      } else {
        "normal"
      }
      match @font.lookup(ch, variant) {
        Some(glyph_data) => glyph_data.ic
        None => 0.0
      }
    }
    _ => 0.0
  }
}

///|
/// Renders a superscript/subscript pair in script style, scaled into the
/// parent context.  Subscripts are set in cramped style, as TeX does.
fn svg_script_boxes(
  sup : @katex.ParseNode?,
  sub : @katex.ParseNode?,
  ctx : Context,
) -> (Box?, Box?) raise RenderError {
  let script_ctx = ctx.script()
  let sub_ctx = script_ctx.cramp()
  let sup_box = match sup {
    Some(node) =>
      Some(svg_scale_child(render_node(node, script_ctx), ctx, script_ctx))
    None => None
  }
  let sub_box = match sub {
    Some(node) =>
      Some(svg_scale_child(render_node(node, sub_ctx), ctx, sub_ctx))
    None => None
  }
  (sup_box, sub_box)
}

///|
fn svg_layout_op(
  content : @katex.OperatorContent,
  limits : Bool,
  always_handle_sup_sub : Bool,
  suppress_base_shift : Bool,
  sup : @katex.ParseNode?,
  sub : @katex.ParseNode?,
  ctx : Context,
) -> Box raise RenderError {
  let base = svg_op_base(content, suppress_base_shift, ctx)
  let use_limits = limits && (svg_is_display(ctx) || always_handle_sup_sub)
  let (sup_box, sub_box) = svg_script_boxes(sup, sub, ctx)
  let ic = svg_op_ic(content, ctx)
  if use_limits || (sup is None && sub is None) {
    svg_limits({ ..base, w: base.w + ic, }, sup_box, sub_box, ctx)
  } else {
    svg_side_scripts(
      base,
      false,
      sup_box,
      sub_box,
      ctx,
      sup_italic=if ic > 0 { 1.05 * ic + 0.05 } else { 0.0 },
    )
  }
}

///|
fn svg_layout_operator_name(
  body : Array[@katex.ParseNode],
  limits : Bool,
  always_handle_sup_sub : Bool,
  sup : @katex.ParseNode?,
  sub : @katex.ParseNode?,
  ctx : Context,
) -> Box raise RenderError {
  let upright = { ..ctx, variant: "normal", }
  let base = expression(body, upright)
  let (sup_box, sub_box) = svg_script_boxes(sup, sub, ctx)
  let use_limits = always_handle_sup_sub && (svg_is_display(ctx) || limits)
  if use_limits {
    svg_limits(base, sup_box, sub_box, ctx)
  } else {
    svg_side_scripts(base, false, sup_box, sub_box, ctx)
  }
}

///|
fn svg_layout_supsub(
  base_node : @katex.ParseNode?,
  sup : @katex.ParseNode?,
  sub : @katex.ParseNode?,
  ctx : Context,
) -> Box raise RenderError {
  match base_node {
    Some(
      @katex.ParseNode::Op(
        content~,
        limits~,
        always_handle_sup_sub~,
        suppress_base_shift~,
        ..
      ),
    ) =>
      svg_layout_op(
        content, limits, always_handle_sup_sub, suppress_base_shift, sup, sub, ctx,
      )
    Some(
      @katex.ParseNode::OperatorName(body~, limits~, always_handle_sup_sub~, ..),
    ) =>
      svg_layout_operator_name(
        body, limits, always_handle_sup_sub, sup, sub, ctx,
      )
    Some(@katex.ParseNode::HorizBrace(label~, is_over~, base=inner, ..)) => {
      // KaTeX treats the \overbrace/\underbrace annotation as a limit: it is
      // centred on the brace itself, not attached as a side script.
      let annotation : @katex.ParseNode? = if is_over { sup } else { sub }
      let side_sup : @katex.ParseNode? = if is_over { None } else { sup }
      let side_sub : @katex.ParseNode? = if is_over { sub } else { None }
      let brace = match annotation {
        Some(note) => decor_brace_annotation(label, is_over, inner, note, ctx)
        None => render_node(base_node.unwrap(), ctx)
      }
      let (side_sup_box, side_sub_box) = svg_script_boxes(
        side_sup, side_sub, ctx,
      )
      svg_side_scripts(brace, false, side_sup_box, side_sub_box, ctx)
    }
    _ => {
      let (sup_box, sub_box) = svg_script_boxes(sup, sub, ctx)
      let base = match base_node {
        Some(node) => render_node(node, ctx)
        None => empty_box()
      }
      svg_side_scripts(base, svg_char_base(base_node), sup_box, sub_box, ctx)
    }
  }
}

///|
fn svg_layout_left_right(
  body : Array[@katex.ParseNode],
  left : String,
  right : String,
  right_color : String?,
  ctx : Context,
) -> Box raise RenderError {
  let segments : Array[Array[@katex.ParseNode]] = []
  let middles : Array[String] = []
  let current : Array[@katex.ParseNode] = []
  for node in body {
    match node {
      @katex.ParseNode::Middle(delim~, ..) => {
        segments.push(current.copy())
        current.clear()
        middles.push(delim)
      }
      _ => current.push(node)
    }
  }
  segments.push(current.copy())
  let segment_boxes : Array[Box] = []
  for segment in segments {
    segment_boxes.push(expression(segment, ctx))
  }
  let content = row(segment_boxes)
  let left_box = delimiter(left, content.h, content.d, ctx)
  let mut right_box = delimiter(right, content.h, content.d, ctx)
  if right_color is Some(color) {
    right_box = {
      ..right_box,
      svg: "<g fill=\"" + escape_xml(color) + "\">" + right_box.svg + "</g>",
    }
  }
  let parts : Array[Box] = []
  parts.push(left_box)
  for i, segment in segment_boxes {
    parts.push(segment)
    if i < middles.length() {
      parts.push(delimiter(middles[i], content.h, content.d, ctx))
    }
  }
  parts.push(right_box)
  row(parts)
}

///|
fn svg_layout_delim_sizing(
  delim : String,
  size : Int32,
  ctx : Context,
) -> Box raise RenderError {
  // KaTeX renders `\bigl.` and friends as a zero-width null delimiter,
  // unlike the fences around a `\left...\right` group.
  if delim == "." {
    return empty_box()
  }
  let total = match size {
    1 => 1.2
    2 => 1.5
    3 => 2.0
    4 => 2.5
    _ => 1.2
  }
  svg_fixed_delimiter(delim, total, ctx)
}

///|
/// Lays out the nodes owned by this backend.  Returns `None` for everything
/// else so the integrator can fall back to the generic renderer.
fn layout_node(
  node : @katex.ParseNode,
  ctx : Context,
) -> Box? raise RenderError {
  match node {
    @katex.ParseNode::GenFrac(
      numer~,
      denom~,
      continued~,
      has_bar_line~,
      bar_size~,
      left_delim~,
      right_delim~,
      ..
    ) =>
      Some(
        svg_layout_fraction(
          numer, denom, continued, has_bar_line, bar_size, left_delim, right_delim,
          ctx,
        ),
      )
    @katex.ParseNode::Sqrt(body~, index~, ..) =>
      Some(svg_layout_sqrt(body, index, ctx))
    @katex.ParseNode::SupSub(base~, sup~, sub~, ..) =>
      Some(svg_layout_supsub(base, sup, sub, ctx))
    @katex.ParseNode::Op(
      content~,
      limits~,
      always_handle_sup_sub~,
      suppress_base_shift~,
      ..
    ) =>
      Some(
        svg_layout_op(
          content,
          limits,
          always_handle_sup_sub,
          suppress_base_shift,
          None,
          None,
          ctx,
        ),
      )
    @katex.ParseNode::OperatorName(body~, limits~, always_handle_sup_sub~, ..) =>
      Some(
        svg_layout_operator_name(
          body,
          limits,
          always_handle_sup_sub,
          None,
          None,
          ctx,
        ),
      )
    @katex.ParseNode::LeftRight(body~, left~, right~, right_color~, ..) =>
      Some(svg_layout_left_right(body, left, right, right_color, ctx))
    @katex.ParseNode::LeftRightRight(delim~, ..) =>
      Some(svg_fixed_delimiter(delim, 1.2, ctx))
    @katex.ParseNode::Middle(delim~, ..) =>
      Some(svg_fixed_delimiter(delim, 0.99, ctx))
    @katex.ParseNode::DelimSizing(delim~, size~, ..) =>
      Some(svg_layout_delim_sizing(delim, size, ctx))
    _ => None
  }
}
