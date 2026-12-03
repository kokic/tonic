// Accents, arrows, braces, enclosures and CD decorations.
// Geometry is built in em with y pointing up and emitted in the 1000-unit space
// shared with `rect`/`placed`, so a box's svg never leaves [0,w] x [-d,h].

///|
fn dec_path_of(points : Array[(Double, Double)], flip : Bool) -> String {
  let parts : Array[String] = []
  for i = 0; i < points.length(); i = i + 1 {
    let (x, y) = points[i]
    let y = if flip { -y } else { y }
    parts.push(
      (if i == 0 { "M" } else { "L" }) + svg_units(x) + " " + svg_units(y),
    )
  }
  parts.join("") + "Z"
}

///|
fn dec_ink(parts : Array[Array[(Double, Double)]], flip : Bool) -> String {
  let out : Array[String] = []
  for p in parts {
    out.push("<path d=\"" + dec_path_of(p, flip) + "\"/>")
  }
  out.join("")
}

///|
fn dec_ink_color(
  parts : Array[Array[(Double, Double)]],
  flip : Bool,
  color : String,
) -> String {
  let out : Array[String] = []
  for p in parts {
    out.push(
      "<path d=\"" + dec_path_of(p, flip) + "\" fill=\"" + color + "\"/>",
    )
  }
  out.join("")
}

///|
fn dec_rect_pts(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Array[(Double, Double)] {
  [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
}

///|
fn dec_stroke_pts(
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  t : Double,
) -> Array[(Double, Double)] {
  [
    (x0, y0 - t / 2.0),
    (x1, y1 - t / 2.0),
    (x1, y1 + t / 2.0),
    (x0, y0 + t / 2.0),
  ]
}

///|
fn dec_band_of(
  samples : Array[(Double, Double)],
  t : Double,
) -> Array[(Double, Double)] {
  let upper : Array[(Double, Double)] = []
  let lower : Array[(Double, Double)] = []
  for p in samples {
    let (x, y) = p
    upper.push((x, y + t / 2.0))
    lower.push((x, y - t / 2.0))
  }
  let out : Array[(Double, Double)] = []
  for p in upper {
    out.push(p)
  }
  for i = lower.length() - 1; i >= 0; i = i - 1 {
    out.push(lower[i])
  }
  out
}

///|
fn dec_wave_pts(w : Double, sh : Double, t : Double) -> Array[(Double, Double)] {
  let n = 16
  let a = (sh - t) / 2.0
  let samples : Array[(Double, Double)] = []
  for i = 0; i <= n; i = i + 1 {
    let x = w * i.to_double() / n.to_double()
    let s = 2.0 * x / w
    let bump = if s <= 1.0 {
      4.0 * s * (1.0 - s)
    } else {
      -4.0 * (s - 1.0) * (2.0 - s)
    }
    samples.push((x, sh / 2.0 + a * bump))
  }
  dec_band_of(samples, t)
}

///|
fn dec_unit24(i : Int32) -> (Double, Double) {
  match i % 24 {
    0 => (1.0, 0.0)
    1 => (0.966, 0.259)
    2 => (0.866, 0.5)
    3 => (0.707, 0.707)
    4 => (0.5, 0.866)
    5 => (0.259, 0.966)
    6 => (0.0, 1.0)
    7 => (-0.259, 0.966)
    8 => (-0.5, 0.866)
    9 => (-0.707, 0.707)
    10 => (-0.866, 0.5)
    11 => (-0.966, 0.259)
    12 => (-1.0, 0.0)
    13 => (-0.966, -0.259)
    14 => (-0.866, -0.5)
    15 => (-0.707, -0.707)
    16 => (-0.5, -0.866)
    17 => (-0.259, -0.966)
    18 => (0.0, -1.0)
    19 => (0.259, -0.966)
    20 => (0.5, -0.866)
    21 => (0.707, -0.707)
    22 => (0.866, -0.5)
    _ => (0.966, -0.259)
  }
}

///|
fn dec_arc_pts(
  cx : Double,
  cy : Double,
  rx : Double,
  ry : Double,
  t : Double,
  from : Int32,
  to : Int32,
) -> Array[(Double, Double)] {
  let start = from * 2
  let steps = (to - from) * 2
  let outer : Array[(Double, Double)] = []
  let inner : Array[(Double, Double)] = []
  for i = 0; i <= steps; i = i + 1 {
    let (ux, uy) = dec_unit24(start + i)
    outer.push((cx + (rx + t / 2.0) * ux, cy + (ry + t / 2.0) * uy))
    inner.push((cx + (rx - t / 2.0) * ux, cy + (ry - t / 2.0) * uy))
  }
  let out : Array[(Double, Double)] = []
  for p in outer {
    out.push(p)
  }
  for i = inner.length() - 1; i >= 0; i = i - 1 {
    out.push(inner[i])
  }
  out
}

///|
fn dec_ring_parts(
  cx : Double,
  cy : Double,
  rx : Double,
  ry : Double,
  t : Double,
) -> Array[Array[(Double, Double)]] {
  [dec_arc_pts(cx, cy, rx, ry, t, 0, 6), dec_arc_pts(cx, cy, rx, ry, t, 6, 12)]
}

///|
fn dec_head_pts(
  tip : Double,
  cy : Double,
  dir : Int32,
  kind : Int32,
  half : Double,
  len : Double,
) -> Array[(Double, Double)] {
  let back = tip - dir.to_double() * len
  match kind {
    0 => [(tip, cy), (back, cy + half), (back, cy - half)]
    1 => [(tip, cy), (back, cy + half), (back, cy)]
    _ => [(tip, cy), (back, cy), (back, cy - half)]
  }
}

///|
fn dec_shaft(
  parts : Array[Array[(Double, Double)]],
  w : Double,
  y : Double,
  t : Double,
) -> Unit {
  parts.push(dec_rect_pts(0.0, y - t / 2.0, w, t))
}

///|
fn dec_label_name(label : String) -> String {
  let mut s = label
  for ;; {
    match s.strip_prefix("\\") {
      Some(view) => s = StringView::to_owned(view)
      None => break
    }
  }
  s
}

///|
fn dec_brace_pts(w : Double, h : Double, t : Double) -> Array[(Double, Double)] {
  let r = h * 0.45
  let mid = w / 2.0
  let samples : Array[(Double, Double)] = []
  if w < 2.0 * h {
    let n = 12
    for i = 0; i <= n; i = i + 1 {
      let s = i.to_double() / n.to_double()
      let k = if s <= 0.5 { s * 2.0 } else { (1.0 - s) * 2.0 }
      let eased = k * k * (3.0 - 2.0 * k)
      samples.push((w * s, h * eased))
    }
    return dec_band_of(samples, t)
  }
  for k = 12; k >= 6; k = k - 1 {
    let (ux, uy) = dec_unit24(k)
    samples.push((r + r * ux, r * uy))
  }
  let run_end = mid - (h - r)
  if run_end > r {
    samples.push((run_end, r))
  }
  for k = 18; k <= 24; k = k + 1 {
    let (ux, uy) = dec_unit24(k)
    samples.push((mid - (h - r) + (h - r) * ux, h + (h - r) * uy))
  }
  let left = samples.copy()
  for i = left.length() - 2; i >= 0; i = i - 1 {
    let (x, y) = left[i]
    samples.push((w - x, y))
  }
  dec_band_of(samples, t)
}

///|
fn dec_bracket_pts(
  w : Double,
  h : Double,
  t : Double,
  over : Bool,
) -> Array[Array[(Double, Double)]] {
  let tick = (h * 0.5).min(0.3)
  if over {
    [
      dec_rect_pts(0.0, h - t, w, t),
      dec_rect_pts(0.0, h - t - tick, t, tick),
      dec_rect_pts(w - t, h - t - tick, t, tick),
    ]
  } else {
    [
      dec_rect_pts(0.0, 0.0, w, t),
      dec_rect_pts(0.0, t, t, tick),
      dec_rect_pts(w - t, t, t, tick),
    ]
  }
}

///|
fn dec_tick_pts(w : Double, t : Double) -> Array[Array[(Double, Double)]] {
  let tick = 0.13
  [
    dec_rect_pts(0.0, -tick, w, t),
    dec_rect_pts(0.0, -tick, t, 2.0 * tick),
    dec_rect_pts(w - t, -tick, t, 2.0 * tick),
  ]
}

///|
/// Renders `node` at script size, scaled into the current style's em units.
fn dec_script(node : @katex.ParseNode, ctx : Context) -> Box raise RenderError {
  let script = ctx.script()
  svg_scale_child(render_node(node, script), ctx, script)
}

///|
fn dec_accent_glyph(name : String) -> Char? {
  match name {
    "hat" | "^" | "widehat" => Some('ˆ')
    "check" | "v" | "widecheck" => Some('ˇ')
    "tilde" | "~" | "widetilde" => Some('˜')
    "bar" | "=" => Some('¯')
    "acute" | "'" => Some('´')
    "grave" | "`" => Some('`')
    "dot" | "." => Some('˙')
    "ddot" | "\"" => Some('¨')
    "breve" | "u" => Some('˘')
    "mathring" | "r" => Some('˚')
    "vec" => Some('⃗')
    _ => None
  }
}

///|
/// The NewCM fixed-size variant of a stretchy accent that covers `span`, or
/// `None` when the accent has neither NewCM size variants nor a usable
/// largest one.  MathJax keeps the largest variant for accents without
/// extenders, and assembles extenders for the rest; those stay drawn here.
fn dec_wide_accent(ch : Char, span : Double) -> Box? raise RenderError {
  let data = match @font.delimiter(ch) {
    Some(data) => data
    None => return None
  }
  if data.vertical || data.sizes.is_empty() {
    return None
  }
  let last = data.sizes.length() - 1
  let mut chosen = last
  for i, size in data.sizes {
    if size >= span - 0.000001 {
      chosen = i
      break
    }
  }
  // Longer spans need an assembly of extenders, which this renderer only
  // draws for its own accents and arrows.
  let overflow = data.sizes[last] < span - 0.000001
  if chosen == last && overflow && !data.stretch.is_empty() {
    return None
  }
  Some(glyph(data.size_chars[chosen], data.size_variants[chosen]))
}

///|
/// Places a NewCM accent glyph above the base.  MathJax raises the accent's
/// baseline to `max(base height, xHeight) + clearance + accent depth`, so the
/// ink clearance is `ruleThickness * separationFactor` (0.105em), and leaves
/// `bigOpSpacing5` above the accent.
fn dec_glyph_accent(accent : Box, body : Box, ctx : Context) -> Box {
  let w = if body.w > 0.0 { body.w } else { accent.w }
  let shift = body.h.max(svg_metric("xHeight", ctx)) +
    svg_metric("ruleThickness", ctx) * 1.75 +
    accent.d
  svg_make_box(
    w,
    shift + accent.h + svg_metric("bigOpSpacing5", ctx),
    body.d,
    placed(body, (w - body.w) / 2.0, 0.0) +
    placed(accent, (w - accent.w) / 2.0, shift),
  )
}

///|
fn dec_accent_shape(
  name : String,
  span : Double,
) -> (Double, Double, Array[Array[(Double, Double)]]) {
  let t = 0.05
  let wide = span > 0.0
  match name {
    "tilde" | "~" | "widetilde" => {
      let w = if wide { span } else { 0.42 }
      let h = if w < 0.55 { 0.11 } else if w < 1.0 { 0.14 } else { 0.17 }
      (w, h, [dec_wave_pts(w, h, t * 0.8)])
    }
    "H" =>
      (
        0.34,
        0.2,
        [
          dec_stroke_pts(0.02, 0.0, 0.13, 0.2, 0.05),
          dec_stroke_pts(0.2, 0.0, 0.31, 0.2, 0.05),
        ],
      )
    "overrightarrow"
    | "overleftarrow"
    | "Overrightarrow"
    | "overleftrightarrow" => {
      let w = span
      let h = 0.2
      let t2 = 0.05
      let cy = h / 2.0
      let parts : Array[Array[(Double, Double)]] = []
      let double = name == "Overrightarrow"
      if double {
        parts.push(dec_rect_pts(0.0, cy + 0.03, w, t2))
        parts.push(dec_rect_pts(0.0, cy - 0.08, w, t2))
      } else {
        parts.push(dec_rect_pts(0.0, cy - t2 / 2.0, w, t2))
      }
      if name != "overleftarrow" {
        parts.push(dec_head_pts(w, cy, 1, 0, 0.1, 0.22))
      }
      if name == "overleftarrow" || name == "overleftrightarrow" {
        parts.push(dec_head_pts(0.0, cy, -1, 0, 0.1, 0.22))
      }
      (w, h, parts)
    }
    "overgroup" => {
      let h = 0.342
      (span, h, [dec_brace_pts(span, h, 0.07)])
    }
    "overlinesegment" => (span, 0.26, dec_tick_pts(span, 0.05))
    "overleftharpoon" | "overrightharpoon" => {
      let w = span
      let h = 0.2
      let cy = h / 2.0
      let parts : Array[Array[(Double, Double)]] = []
      parts.push(dec_rect_pts(0.0, cy - 0.025, w, 0.05))
      if name == "overrightharpoon" {
        parts.push(dec_head_pts(w, cy, 1, 1, 0.1, 0.22))
      } else {
        parts.push(dec_head_pts(0.0, cy, -1, 1, 0.1, 0.22))
      }
      (w, h, parts)
    }
    "c" => (0.22, 0.17, [dec_arc_pts(0.11, 0.0, 0.06, 0.06, 0.04, 6, 10)])
    _ => {
      let w = if wide { span } else { 0.4 }
      (w, t, [dec_rect_pts(0.0, 0.0, w, t)])
    }
  }
}

///|
fn dec_is_stretchy_accent(name : String) -> Bool {
  match name {
    "widehat"
    | "widecheck"
    | "widetilde"
    | "overrightarrow"
    | "overleftarrow"
    | "Overrightarrow"
    | "overleftrightarrow"
    | "overgroup"
    | "overlinesegment"
    | "overleftharpoon"
    | "overrightharpoon" => true
    _ => false
  }
}

///|
fn dec_accent(
  label : String,
  stretchy : Bool,
  base : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let name = dec_label_name(label)
  let body = render_node(base, ctx.cramp())
  if name == "textcircled" {
    return dec_textcircled(body)
  }
  let wide = stretchy || dec_is_stretchy_accent(name)
  let span = if wide { body.w } else { 0.0 }
  if dec_accent_glyph(name) is Some(ch) {
    let accent = if wide {
      dec_wide_accent(ch, span)
    } else {
      Some(glyph(ch, "normal"))
    }
    if accent is Some(accent) {
      return dec_glyph_accent(accent, body, ctx)
    }
  }
  let (shape_w, shape_h, parts) = dec_accent_shape(name, span)
  let w = body.w.max(shape_w)
  let shape_x = (w - shape_w) / 2.0
  let body_x = (w - body.w) / 2.0
  if name == "c" {
    let y = -(body.d + 0.03)
    let glyph = svg_make_box(shape_w, shape_h, 0.0, dec_ink(parts, true))
    svg_make_box(
      w,
      body.h,
      body.d + 0.03 + shape_h,
      placed(body, body_x, 0.0) + placed(glyph, shape_x, y),
    )
  } else {
    let clearance = 0.06
    let y = body.h.max(svg_metric("xHeight", ctx)) + clearance
    let glyph = svg_make_box(shape_w, shape_h, 0.0, dec_ink(parts, false))
    svg_make_box(
      w,
      y + shape_h,
      body.d,
      placed(body, body_x, 0.0) + placed(glyph, shape_x, y),
    )
  }
}

///|
fn dec_textcircled(body : Box) -> Box {
  let t = 0.05
  let cy = (body.h - body.d) / 2.0
  let rx = body.w / 2.0 + 0.07
  let ry = (body.h + body.d) / 2.0 + 0.07
  let w = body.w + 0.14
  svg_make_box(
    w,
    cy + ry,
    ry - cy,
    placed(body, 0.07, 0.0) +
    dec_ink(dec_ring_parts(w / 2.0, cy, rx, ry, t), false),
  )
}

///|
fn dec_accent_under(
  label : String,
  base : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let name = dec_label_name(label)
  let body = render_node(base, ctx)
  let span = body.w
  let arrow = match name {
    "underrightarrow" => Some('→')
    "underleftarrow" => Some('←')
    "underleftrightarrow" => Some('↔')
    _ => None
  }
  if arrow is Some(ch) && dec_wide_accent(ch, span) is Some(mark) {
    let w = body.w.max(mark.w)
    let y = -(body.d + svg_metric("ruleThickness", ctx) * 1.75 + mark.h)
    return svg_make_box(
      w,
      body.h,
      mark.d - y + svg_metric("bigOpSpacing5", ctx),
      placed(body, (w - body.w) / 2, 0) + placed(mark, (w - mark.w) / 2, y),
    )
  }
  let shape_name = match name {
    "underrightarrow" => "overrightarrow"
    "underleftarrow" => "overleftarrow"
    "underleftrightarrow" => "overleftrightarrow"
    "undergroup" => "overgroup"
    "underlinesegment" => "overlinesegment"
    _ => "tilde"
  }
  let (shape_w, shape_h, parts) = dec_accent_shape(shape_name, span)
  let gap = if name == "utilde" { 0.12 } else { 0.1 }
  let w = body.w.max(shape_w)
  let y = -(body.d + gap)
  let glyph = svg_make_box(shape_w, shape_h, 0.0, dec_ink(parts, true))
  svg_make_box(
    w,
    body.h,
    body.d + gap + shape_h,
    placed(body, (w - body.w) / 2.0, 0.0) +
    placed(glyph, (w - shape_w) / 2.0, y),
  )
}

///|
fn dec_arrow_parts(
  name : String,
  w : Double,
) -> (Double, Array[Array[(Double, Double)]]) {
  let t = 0.04
  let hh = 0.17
  let hl = 0.26
  let parts : Array[Array[(Double, Double)]] = []
  let mut height = 0.522
  match name {
    "rightarrow" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
    }
    "leftarrow" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, hh, hl))
    }
    "leftrightarrow" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, hh, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
    }
    "doublerightarrow" => {
      height = 0.56
      dec_shaft(parts, w, 0.06, t)
      dec_shaft(parts, w, -0.06, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, 0.19, hl))
    }
    "doubleleftarrow" => {
      height = 0.56
      dec_shaft(parts, w, 0.06, t)
      dec_shaft(parts, w, -0.06, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, 0.19, hl))
    }
    "doubleleftrightarrow" => {
      height = 0.56
      dec_shaft(parts, w, 0.06, t)
      dec_shaft(parts, w, -0.06, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, 0.19, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 0, 0.19, hl))
    }
    "rightharpoon" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 1, hh, hl))
    }
    "rightharpoondown" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 2, hh, hl))
    }
    "leftharpoon" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 1, hh, hl))
    }
    "leftharpoondown" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 2, hh, hl))
    }
    "leftharpoonplus" => {
      dec_shaft(parts, w, 0.0, t)
      dec_shaft(parts, w, -0.08, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 1, hh, hl))
    }
    "rightharpoonplus" => {
      dec_shaft(parts, w, 0.0, t)
      dec_shaft(parts, w, -0.08, t)
      parts.push(dec_head_pts(w, 0.0, 1, 1, hh, hl))
    }
    "leftharpoondownplus" => {
      dec_shaft(parts, w, 0.0, t)
      dec_shaft(parts, w, 0.08, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 2, hh, hl))
    }
    "rightharpoondownplus" => {
      dec_shaft(parts, w, 0.0, t)
      dec_shaft(parts, w, 0.08, t)
      parts.push(dec_head_pts(w, 0.0, 1, 2, hh, hl))
    }
    "longequal" => {
      height = 0.334
      dec_shaft(parts, w, 0.055, t)
      dec_shaft(parts, w, -0.055, t)
    }
    "leftlinesegment" | "rightlinesegment" => {
      height = 0.26
      parts.push(dec_rect_pts(0.0, -t / 2.0, w, t))
      parts.push(dec_rect_pts(0.0, -0.13, t, 0.26))
      parts.push(dec_rect_pts(w - t, -0.13, t, 0.26))
    }
    "leftmapsto" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
      parts.push(dec_rect_pts(0.0, -0.19, t, 0.38))
    }
    "mapsto" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
      parts.push(dec_rect_pts(0.0, -0.19, t, 0.38))
    }
    "twoheadrightarrow" => {
      height = 0.334
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
      parts.push(dec_head_pts(w - hl, 0.0, 1, 0, hh, hl))
    }
    "twoheadleftarrow" => {
      height = 0.334
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, hh, hl))
      parts.push(dec_head_pts(hl, 0.0, -1, 0, hh, hl))
    }
    "hookleftarrow" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, hh, hl))
      parts.push(dec_arc_pts(0.1, 0.1, 0.09, 0.09, 0.045, 6, 9))
    }
    "hookrightarrow" => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
      parts.push(dec_arc_pts(w - 0.1, 0.1, 0.09, 0.09, 0.045, 3, 6))
    }
    "tofrom" => {
      height = 0.528
      dec_shaft(parts, w, 0.08, t)
      dec_shaft(parts, w, -0.08, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, 0.12, hl))
      parts.push(dec_head_pts(0.0, 0.0, -1, 0, 0.12, hl))
    }
    "rightleftarrows" => {
      height = 0.901
      dec_shaft(parts, w, 0.22, t)
      dec_shaft(parts, w, -0.22, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 1, 0.1, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 2, 0.1, hl))
    }
    "rightleftharpoons" => {
      height = 0.716
      dec_shaft(parts, w, 0.07, t)
      dec_shaft(parts, w, -0.07, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 2, 0.16, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 1, 0.16, hl))
    }
    "leftrightharpoons" => {
      height = 0.716
      dec_shaft(parts, w, 0.07, t)
      dec_shaft(parts, w, -0.07, t)
      parts.push(dec_head_pts(0.0, 0.0, -1, 1, 0.16, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 2, 0.16, hl))
    }
    "rightequilibrium" => {
      height = 0.716
      dec_shaft(parts, w, 0.16, t)
      dec_shaft(parts, w, -0.16, t)
      parts.push(dec_rect_pts(0.0, -0.28, w, t))
      parts.push(dec_head_pts(0.0, 0.0, -1, 2, 0.12, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 1, 0.12, hl))
    }
    "leftequilibrium" => {
      height = 0.716
      dec_shaft(parts, w, 0.16, t)
      dec_shaft(parts, w, -0.16, t)
      parts.push(dec_rect_pts(0.0, -0.28, w, t))
      parts.push(dec_head_pts(0.0, 0.0, -1, 1, 0.12, hl))
      parts.push(dec_head_pts(w, 0.0, 1, 2, 0.12, hl))
    }
    "leftbrace" | "midbrace" | "rightbrace" => {
      height = 0.548
      parts.push(dec_brace_pts(w, height, 0.07))
    }
    "leftbraceunder" | "midbraceunder" | "rightbraceunder" => {
      height = 0.548
      parts.push(dec_brace_pts(w, height, 0.07))
    }
    "leftgroup" | "rightgroup" | "leftgroupunder" | "rightgroupunder" => {
      height = 0.342
      parts.push(dec_brace_pts(w, height, 0.07))
    }
    "leftbracketover" | "rightbracketover" => {
      height = 0.44
      for p in dec_bracket_pts(w, height, 0.06, true) {
        parts.push(p)
      }
    }
    "leftbracketunder" | "rightbracketunder" => {
      height = 0.41
      for p in dec_bracket_pts(w, height, 0.06, false) {
        parts.push(p)
      }
    }
    _ => {
      dec_shaft(parts, w, 0.0, t)
      parts.push(dec_head_pts(w, 0.0, 1, 0, hh, hl))
    }
  }
  (height, parts)
}

///|
fn dec_arrow_glyph(name : String) -> String {
  match name {
    "cdrightarrow" | "xrightarrow" => "rightarrow"
    "cdleftarrow" | "xleftarrow" => "leftarrow"
    "cdlongequal" | "xlongequal" => "longequal"
    "xRightarrow" => "doublerightarrow"
    "xLeftarrow" => "doubleleftarrow"
    "xleftrightarrow" => "leftrightarrow"
    "xLeftrightarrow" => "doubleleftrightarrow"
    "xleftharpoonup" => "leftharpoon"
    "xleftharpoondown" => "leftharpoondown"
    "xrightharpoonup" => "rightharpoon"
    "xrightharpoondown" => "rightharpoondown"
    "xrightleftharpoons" => "rightleftharpoons"
    "xleftrightharpoons" => "leftrightharpoons"
    "xhookleftarrow" => "hookleftarrow"
    "xhookrightarrow" => "hookrightarrow"
    "xmapsto" => "mapsto"
    "xtofrom" => "tofrom"
    "xrightleftarrows" => "rightleftarrows"
    "xrightequilibrium" => "rightequilibrium"
    "xleftequilibrium" => "leftequilibrium"
    "xtwoheadrightarrow" => "twoheadrightarrow"
    "xtwoheadleftarrow" => "twoheadleftarrow"
    _ => "rightarrow"
  }
}

///|
fn dec_arrow_min_width(name : String) -> Double {
  match name {
    "xrightarrow" | "xleftarrow" => 1.0
    "xRightarrow" | "xLeftarrow" => 1.526
    "xleftrightarrow"
    | "xLeftrightarrow"
    | "xrightleftharpoons"
    | "xleftrightharpoons"
    | "xtofrom"
    | "xrightleftarrows"
    | "xrightequilibrium"
    | "xleftequilibrium" => 1.75
    "xmapsto" => 1.5
    "xhookleftarrow" | "xhookrightarrow" => 1.08
    "cdrightarrow" | "cdleftarrow" | "cdlongequal" => 3.0
    _ => 0.888
  }
}

///|
fn dec_is_empty_group(node : @katex.ParseNode) -> Bool {
  match node {
    @katex.ParseNode::OrdGroup(body=[], ..) => true
    _ => false
  }
}

///|
/// The NewCM stretchy arrow for an `\x...arrow` label, or `None` for the
/// arrows NewCM only has as combining accents.
fn dec_arrow_char(glyph : String) -> Char? {
  match glyph {
    "rightarrow" => Some('→')
    "leftarrow" => Some('←')
    "doublerightarrow" => Some('⇒')
    "doubleleftarrow" => Some('⇐')
    "leftrightarrow" => Some('↔')
    "doubleleftrightarrow" => Some('⇔')
    "mapsto" => Some('↦')
    _ => None
  }
}

///|
fn dec_xarrow(
  label : String,
  body : @katex.ParseNode,
  below : @katex.ParseNode?,
  ctx : Context,
) -> Box raise RenderError {
  let name = dec_label_name(label)
  let upper = if name == "cdlongequal" && dec_is_empty_group(body) {
    empty_box()
  } else {
    dec_script(body, ctx)
  }
  let lower = match below {
    Some(node) => Some(dec_script(node, ctx))
    None => None
  }
  let glyph = dec_arrow_glyph(name)
  let scale = svg_level_scale(ctx.script().level) / svg_level_scale(ctx.level)
  // AMS pads a label asymmetrically in its own script em, away from the arrowhead.
  let inset = (if name == "xleftarrow" { 0.556 } else { 0.278 }) * scale
  let pad = 0.833 * scale
  let over = {
    w: upper.w + pad,
    h: upper.h - 0.2 * scale,
    d: upper.d.max(0.2 * scale),
    svg: placed(upper, inset, -0.2 * scale),
  }
  let under : Box? = lower.map(b => {
    w: b.w + pad,
    h: b.h.max(0.75 * scale),
    d: (b.d - 0.15 * scale).max(0),
    svg: placed(b, inset, 0.15 * scale),
  })
  let w = dec_arrow_min_width(name).max(over.w).max(under.map_or(0.0, b => b.w))
  let fixed = match dec_arrow_char(glyph) {
    Some(ch) => dec_fit_accent(ch, w)
    None => None
  }
  let arrow = match fixed {
    Some(b) if b.w >= 0.901 * w => b
    _ => {
      let (h, parts) = dec_arrow_parts(glyph, w)
      let axis = svg_metric("axisHeight", ctx)
      let b = svg_make_box(w, h / 2, h / 2, dec_ink(parts, false))
      { ..b, h: b.h + axis, d: b.d - axis, svg: placed(b, 0, axis), }
    }
  }
  svg_limits(arrow, Some(over), under, ctx)
}

///|
/// The NewCM fixed-size brace variant nearest to `span`.  MathJax fills the
/// span exactly with an assembly of extenders, which a fixed variant can only
/// approximate, so the closest width is the least visible error.
fn dec_fit_accent(ch : Char, span : Double) -> Box? raise RenderError {
  let data = match @font.delimiter(ch) {
    Some(data) => data
    None => return None
  }
  if data.vertical || data.sizes.is_empty() {
    return None
  }
  let mut chosen = 0
  for i, size in data.sizes {
    if (size - span).abs() < (data.sizes[chosen] - span).abs() {
      chosen = i
    }
  }
  Some(glyph(data.size_chars[chosen], data.size_variants[chosen]))
}

///|
/// The horizontal brace/bracket box: MathJax draws a NewCM `23DE`/`23DF` (or
/// `23B4`/`23B5` for brackets) fixed-size variant and keeps its ink 0.105em
/// clear of the base, with `bigOpSpacing5` on the free side.  KaTeX-only
/// labels without NewCM data keep a drawn outline.
fn dec_horiz_brace(
  label : String,
  over : Bool,
  base : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let name = dec_label_name(label)
  let body = render_node(base, ctx)
  let bracket = name.contains("bracket")
  let ch = if bracket {
    if over {
      '⎴'
    } else {
      '⎵'
    }
  } else if over {
    '⏞'
  } else {
    '⏟'
  }
  let clear = svg_metric("ruleThickness", ctx) * 1.75
  let top = svg_metric("bigOpSpacing5", ctx)
  let w = body.w.max(0.5)
  let body_x = (w - body.w) / 2.0
  match dec_fit_accent(ch, w) {
    Some(brace) => {
      let width = w.max(brace.w)
      let x = (width - brace.w) / 2.0
      if over {
        let y = body.h + clear + brace.d
        svg_make_box(
          width,
          y + brace.h + top,
          body.d,
          placed(body, (width - body.w) / 2.0, 0.0) + placed(brace, x, y),
        )
      } else {
        let y = -(body.d + clear) - brace.h
        svg_make_box(
          width,
          body.h,
          -y + brace.d + top,
          placed(body, (width - body.w) / 2.0, 0.0) + placed(brace, x, y),
        )
      }
    }
    None => {
      let shape_h = if bracket { 0.44 } else { 0.548 }
      let frame : Array[Array[(Double, Double)]] = if bracket {
        dec_bracket_pts(w, shape_h, 0.05, over)
      } else {
        [dec_brace_pts(w, shape_h, 0.07)]
      }
      if over {
        let y = body.h + clear
        let shape = svg_make_box(w, shape_h, 0.0, dec_ink(frame, false))
        svg_make_box(
          w,
          y + shape_h + top,
          body.d,
          placed(body, body_x, 0.0) + placed(shape, 0.0, y),
        )
      } else {
        let y = -(body.d + clear) - shape_h
        let shape = svg_make_box(w, shape_h, 0.0, dec_ink(frame, true))
        svg_make_box(
          w,
          body.h,
          -y + top,
          placed(body, body_x, 0.0) + placed(shape, 0.0, y),
        )
      }
    }
  }
}

///|
/// A brace with its `\overbrace`/`\underbrace` annotation. KaTeX treats the
/// annotation as a limit (mover/munder), so it is centred over the brace and
/// separated from it by MathJax's limit spacing instead of following the base
/// as a script.  `svg_layout_supsub` dispatches a `HorizBrace` base here.
fn decor_brace_annotation(
  label : String,
  over : Bool,
  base : @katex.ParseNode,
  annotation : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let brace = dec_horiz_brace(label, over, base, ctx)
  let note = dec_script(annotation, ctx)
  let w = brace.w.max(note.w)
  let brace_x = (w - brace.w) / 2.0
  let note_x = (w - note.w) / 2.0
  let clear = svg_metric("ruleThickness", ctx) * 1.75
  let top = svg_metric("bigOpSpacing5", ctx)
  if over {
    let gap = svg_metric("bigOpSpacing1", ctx).max(
        svg_metric("bigOpSpacing3", ctx) - note.d.max(0.0),
      ) -
      clear
    let y = brace.h + gap + note.d
    svg_make_box(
      w,
      y + note.h + top,
      brace.d,
      placed(brace, brace_x, 0.0) + placed(note, note_x, y),
    )
  } else {
    let gap = svg_metric("bigOpSpacing2", ctx).max(
        svg_metric("bigOpSpacing4", ctx) - note.h.max(0.0),
      ) -
      clear
    let y = -(brace.d + gap) - note.h
    svg_make_box(
      w,
      brace.h,
      -y + note.d + top,
      placed(brace, brace_x, 0.0) + placed(note, note_x, y),
    )
  }
}

///|
fn dec_is_character_box(node : @katex.ParseNode) -> Bool {
  match node {
    @katex.ParseNode::OrdGroup(body=[only], ..)
    | @katex.ParseNode::Color(body=[only], ..) => dec_is_character_box(only)
    @katex.ParseNode::Font(body~, ..) => dec_is_character_box(body)
    @katex.ParseNode::MathOrd(..)
    | @katex.ParseNode::TextOrd(..)
    | @katex.ParseNode::Atom(..) => true
    _ => false
  }
}

///|
fn dec_enclose(
  label : String,
  body : @katex.ParseNode,
  background : String?,
  border : String?,
  ctx : Context,
) -> Box raise RenderError {
  let name = dec_label_name(label)
  let inner = render_node(body, ctx)
  let single = dec_is_character_box(body)
  match name {
    "fbox" | "boxed" | "fcolorbox" | "colorbox" => {
      let framed = name != "colorbox"
      let rule = if framed { 0.04 } else { 0.0 }
      let pad = 0.3 + rule
      let w = inner.w + 2.0 * pad
      let h = inner.h + pad
      let d = inner.d + pad
      let parts : Array[String] = []
      if background is Some(color) {
        parts.push(
          dec_ink_color([dec_rect_pts(0.0, -d, w, h + d)], false, color),
        )
      }
      parts.push(placed(inner, pad, 0.0))
      if framed {
        let frame : Array[Array[(Double, Double)]] = [
          dec_rect_pts(0.0, h - rule, w, rule),
          dec_rect_pts(0.0, -d, w, rule),
          dec_rect_pts(0.0, -d, rule, h + d),
          dec_rect_pts(w - rule, -d, rule, h + d),
        ]
        match border {
          Some(color) => parts.push(dec_ink_color(frame, false, color))
          None => parts.push(dec_ink(frame, false))
        }
      }
      svg_make_box(w, h, d, parts.join(""))
    }
    "cancel" | "bcancel" | "xcancel" => {
      let pad = if single { 0.2 } else { 0.0 }
      let w = inner.w + 2.0 * pad
      let h = inner.h + pad
      let d = inner.d + pad
      let parts : Array[String] = [placed(inner, pad, 0.0)]
      if name == "cancel" || name == "xcancel" {
        parts.push(dec_ink([dec_stroke_pts(0.0, -d, w, h, 0.04)], false))
      }
      if name == "bcancel" || name == "xcancel" {
        parts.push(dec_ink([dec_stroke_pts(0.0, h, w, -d, 0.04)], false))
      }
      svg_make_box(w, h, d, parts.join(""))
    }
    "sout" => {
      let y = 0.5 * 0.431
      svg_make_box(
        inner.w,
        inner.h,
        inner.d,
        placed(inner, 0.0, 0.0) +
        dec_ink([dec_rect_pts(0.0, y - 0.02, inner.w, 0.04)], false),
      )
    }
    "phase" => {
      let rule = 0.06
      let clearance = 0.15
      let angle = inner.h + inner.d + rule + clearance
      let shift = angle / 2.0 + rule
      let w = inner.w + shift
      let h = inner.h
      let d = inner.d
      let parts : Array[String] = [placed(inner, shift, 0.0)]
      let marks : Array[Array[(Double, Double)]] = [
        dec_stroke_pts(0.0, -d, shift, h, rule),
        dec_rect_pts(0.0, h - rule, w, rule),
        dec_rect_pts(0.0, -d, w, rule),
      ]
      parts.push(dec_ink(marks, false))
      svg_make_box(w, h, d, parts.join(""))
    }
    "angl" => {
      let rule = 0.04
      let top = 4.0 * rule
      let bottom = (0.25 - inner.d).max(0.0)
      let w = inner.w + rule
      let h = inner.h + top
      let d = inner.d + bottom
      let marks : Array[Array[(Double, Double)]] = [
        dec_rect_pts(0.0, h - rule, w, rule),
        dec_rect_pts(w - rule, -d, rule, h + d),
      ]
      svg_make_box(w, h, d, placed(inner, 0.0, 0.0) + dec_ink(marks, false))
    }
    _ => inner
  }
}

///|
fn dec_cd_parent(
  fragment : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  match fragment {
    @katex.ParseNode::OrdGroup(body~, ..) => {
      let mut left : Box? = None
      let mut right : Box? = None
      let middle : Array[@katex.ParseNode] = []
      for node in body {
        match node {
          @katex.ParseNode::CdLabel(side~, label~, ..) => {
            let box = dec_script(label, ctx)
            if side == "left" {
              left = Some(box)
            } else {
              right = Some(box)
            }
          }
          _ => middle.push(node)
        }
      }
      let mid = expression(middle, ctx)
      let left_w = left.map_or(0.0, box => box.w)
      let right_w = right.map_or(0.0, box => box.w)
      let w = left_w + mid.w + right_w
      let mid_center = (mid.h - mid.d) / 2.0
      let parts : Array[String] = []
      let mut h = mid.h
      let mut d = mid.d
      if left is Some(box) {
        let y = mid_center - (box.h - box.d) / 2.0
        parts.push(placed(box, 0.0, y))
        h = h.max(y + box.h)
        d = d.max(box.d - y)
      }
      parts.push(placed(mid, left_w, 0.0))
      if right is Some(box) {
        let y = mid_center - (box.h - box.d) / 2.0
        parts.push(placed(box, left_w + mid.w, y))
        h = h.max(y + box.h)
        d = d.max(box.d - y)
      }
      svg_make_box(w, h, d, parts.join(""))
    }
    _ => render_node(fragment, ctx)
  }
}

///|
fn decor_node(node : @katex.ParseNode, ctx : Context) -> Box? raise RenderError {
  match node {
    @katex.ParseNode::Accent(label~, is_stretchy~, base~, ..) =>
      Some(dec_accent(label, is_stretchy, base, ctx))
    @katex.ParseNode::AccentUnder(label~, base~, ..) =>
      Some(dec_accent_under(label, base, ctx))
    @katex.ParseNode::XArrow(label~, body~, below~, ..) =>
      Some(dec_xarrow(label, body, below, ctx))
    @katex.ParseNode::HorizBrace(label~, is_over~, base~, ..) =>
      Some(dec_horiz_brace(label, is_over, base, ctx))
    @katex.ParseNode::Enclose(
      label~,
      body~,
      background_color~,
      border_color~,
      ..
    ) => Some(dec_enclose(label, body, background_color, border_color, ctx))
    @katex.ParseNode::Overline(body~, ..) => Some(dec_overline(body, ctx))
    @katex.ParseNode::Underline(body~, ..) => Some(dec_underline(body, ctx))
    @katex.ParseNode::CdParent(fragment~, ..) =>
      Some(dec_cd_parent(fragment, ctx))
    @katex.ParseNode::CdLabel(label~, ..) => Some(dec_script(label, ctx))
    @katex.ParseNode::Array(
      body~,
      add_jot~,
      array_stretch~,
      columns~,
      row_gaps~,
      hskip_before_and_after~,
      hlines_before_row~,
      column_separation_type~,
      tags~,
      auto_tags~,
      leqno~,
      ..
    ) =>
      Some(
        arr_box(
          body, add_jot, array_stretch, columns, row_gaps, hskip_before_and_after,
          hlines_before_row, column_separation_type, tags, auto_tags, leqno, ctx,
        ),
      )
    _ => None
  }
}

///|
fn dec_overline(
  body : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  // MathJax draws the bar with the NewCM U+2015 stroke, `3 * ruleThickness`
  // above the base, and reserves `bigOpSpacing5` above it.
  let rule = 0.04
  let y = inner.h + svg_metric("ruleThickness", ctx) * 3.0
  svg_make_box(
    inner.w,
    y + rule + svg_metric("bigOpSpacing5", ctx),
    inner.d,
    placed(inner, 0.0, 0.0) +
    dec_ink([dec_rect_pts(0.0, y, inner.w, rule)], false),
  )
}

///|
fn dec_underline(
  body : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  let rule = 0.04
  let y = -(inner.d + svg_metric("ruleThickness", ctx) * 3.0) - rule
  svg_make_box(
    inner.w,
    inner.h,
    -y + svg_metric("bigOpSpacing5", ctx),
    placed(inner, 0.0, 0.0) +
    dec_ink([dec_rect_pts(0.0, y, inner.w, rule)], false),
  )
}
