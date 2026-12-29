///|
fn cd_curve_move(p : CdPoint, dir : CdPoint, distance : Double) -> CdPoint {
  { x: p.x + distance * dir.x, y: p.y + distance * dir.y, }
}

///|
/// A cell's math axis may be above or below the middle of its box. The
/// distance to the horizontal side hit by the ray depends on that offset.
fn cd_curve_clip(
  item : CdItem,
  origin : CdPoint,
  dir : CdPoint,
  pad : Double,
) -> (Double, Double) {
  let offset = origin.y - item.center.y
  let half = (item.box.h + item.box.d) / 2
  fn distance(margin : Double) -> Double {
    let x = item.box.w / 2 + margin
    let y = (half + margin + (if dir.y < 0 { offset } else { -offset })).max(0)
    if dir.x == 0 {
      y / dir.y.abs()
    } else if dir.y == 0 {
      x / dir.x.abs()
    } else {
      (x / dir.x.abs()).min(y / dir.y.abs())
    }
  }
  let edge = distance(0)
  (edge, distance(pad) - edge)
}

///|
fn cd_curve(
  a : CdItem,
  b : CdItem,
  arrow : @katex.TikzArrow,
  ctx : Context,
) -> CdCurve raise RenderError {
  fn anchor(
    item : CdItem,
    endpoint : @katex.TikzEndpoint,
  ) -> (CdPoint, Double) {
    match endpoint {
      Cell(_, _) =>
        (
          {
            x: item.center.x,
            y: item.baseline() + svg_metric("axisHeight", ctx),
          },
          0.32,
        )
      Label(_, _) if item.box.w == 0 && item.box.h + item.box.d == 0 =>
        (item.center, 0.0)
      Label(_, _) => (item.center, 0.16)
    }
  }
  let (p, pad_a) = anchor(a, arrow.source)
  let (q, pad_b) = anchor(b, arrow.target)
  let span = @math.hypot(q.x - p.x, q.y - p.y)
  guard span > 0 else { raise Unsupported("Coincident tikzcd anchors") }
  let dx = (q.x - p.x) / span
  let dy = (q.y - p.y) / span
  let style = arrow.style
  let angle = style.bend * @math.PI / 180
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  // Both rays point out of their nodes, into the same half-plane of the chord.
  let u : CdPoint = { x: c * dx - s * dy, y: c * dy + s * dx, }
  let v : CdPoint = { x: -c * dx - s * dy, y: -c * dy + s * dx, }
  fn length(m : @katex.Measurement?) -> Double raise RenderError {
    m.map_or(0.0, value => measure(value, ctx))
  }
  let left = length(style.shift)
  let shift : CdPoint = {
    x: length(style.xshift) - dy * left,
    y: length(style.yshift) + dx * left,
  }
  let (edge_a, gap_a) = cd_curve_clip(a, p, u, pad_a)
  let (edge_b, gap_b) = cd_curve_clip(b, q, v, pad_b)
  // In cramped diagrams and between nearby labels reserve at least half the
  // free space for the arrow, before applying explicit shortening.
  let room = span - c * (edge_a + edge_b)
  let gaps = c * (gap_a + gap_b)
  let scale = if gaps > 0 {
    (room / (2 * gaps)).clamp(min=0, max=1)
  } else {
    1.0
  }
  let from = edge_a + scale * gap_a + length(style.shorten_start)
  let to = edge_b + scale * gap_b + length(style.shorten_end)
  let advance = span - c * (from + to)
  // A positive rounding residue after shortening can still collapse both
  // controls onto their endpoints. One SVG coordinate step is 0.0001em.
  guard advance >= 0.0001 else {
    raise Unsupported("No room for tikzcd arrow between clipped endpoints")
  }
  let start = cd_curve_move(cd_curve_move(p, u, from), shift, 1)
  let end = cd_curve_move(cd_curve_move(q, v, to), shift, 1)
  // Use the circular-arc handle on the projected chord. Each handle advances
  // at most one third of the chord even when the box sizes differ, so the
  // path cannot double back. At zero bend the controls trisect the line.
  let handle = advance * 2 / (3 * (1 + c))
  {
    start,
    c1: cd_curve_move(start, u, handle),
    c2: cd_curve_move(end, v, handle),
    end,
  }
}

///|
/// The final segment of de Casteljau interpolation is tangent at the label.
fn cd_curve_at(curve : CdCurve, t : Double) -> (CdPoint, CdPoint) {
  fn lerp(a : CdPoint, b : CdPoint) -> CdPoint {
    { x: (1 - t) * a.x + t * b.x, y: (1 - t) * a.y + t * b.y, }
  }
  let middle = lerp(curve.c1, curve.c2)
  let p = lerp(lerp(curve.start, curve.c1), middle)
  let q = lerp(middle, lerp(curve.c2, curve.end))
  let dx = q.x - p.x
  let dy = q.y - p.y
  let norm = @math.hypot(dx, dy)
  (lerp(p, q), { x: dx / norm, y: dy / norm, })
}

///|
fn cd_label(
  curve : CdCurve,
  label : @katex.TikzLabel,
  box : Box,
  ctx : Context,
) -> CdItem raise RenderError {
  let (point, tangent) = cd_curve_at(curve, label.pos)
  let side : CdPoint = match label.side {
    Left => { x: -tangent.y, y: tangent.x, }
    Right => { x: tangent.y, y: -tangent.x, }
    Above => { x: 0, y: 1, }
    Below => { x: 0, y: -1, }
    West => { x: -1, y: 0, }
    East => { x: 1, y: 0, }
    Description | Marking | Center => { x: 0, y: 0, }
  }
  // Project the whole upright box onto the normal, not just its height.
  let radius = (box.w * side.x.abs() + (box.h + box.d) * side.y.abs()) / 2
  let gap = if label.inner_sep is None { 0.21 } else { 0.0 }
  let center = cd_curve_move(point, side, radius + gap)
  {
    box,
    center: {
      x: center.x + label.xshift.map_or(0.0, value => measure(value, ctx)),
      y: center.y + label.yshift.map_or(0.0, value => measure(value, ctx)),
    },
  }
}
