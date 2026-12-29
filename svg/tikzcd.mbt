///|
priv struct CdPoint {
  x : Double
  y : Double
}

///|
/// Geometric center of the measured box, not its math axis or baseline.
priv struct CdItem {
  box : Box
  center : CdPoint
}

///|
priv struct CdCurve {
  start : CdPoint
  c1 : CdPoint
  c2 : CdPoint
  end : CdPoint
}

///|
fn CdItem::baseline(self : CdItem) -> Double {
  self.center.y - (self.box.h - self.box.d) / 2
}

///|
fn cd_label_box(
  label : @katex.TikzLabel,
  style : @katex.TikzArrowStyle,
  ctx : Context,
) -> Box raise RenderError {
  let child = if style.phantom || label.side is Marking {
    ctx
  } else {
    ctx.script()
  }
  let box = svg_scale_child(expression(label.body, child), ctx, child)
  let color = match label.color {
    Some(_) => label.color
    None => style.label_color
  }
  let box = cd_label_frame(label, box, ctx)
  match color {
    Some(color) => expression_wrap_color(box, color)
    None => box
  }
}

///|
fn cd_label_frame(
  label : @katex.TikzLabel,
  box : Box,
  ctx : Context,
) -> Box raise RenderError {
  let framed = label.side is Description || label.draw is Some(_)
  let pad = match label.inner_sep {
    Some(value) => measure(value, ctx)
    None if framed => 0.13
    None => return box
  }
  let w = box.w + 2 * pad
  let h = box.h + pad
  let d = box.d + pad
  guard framed else { return { w, h, d, svg: placed(box, pad, 0), } }
  let fill = if label.side is Description { "white" } else { "none" }
  let stroke = label.draw.map_or("none", escape_xml)
  let frame = "<rect y=\"\{svg_units(-d)}\" width=\"\{svg_units(w)}\" height=\"\{svg_units(h+d)}\" fill=\"\{fill}\" stroke=\"\{stroke}\" stroke-width=\"35\"/>"
  { w, h, d, svg: frame + placed(box, pad, 0), }
}

///|
/// Markings follow the local tangent, flipped upright on leftward paths.
fn cd_marking(curve : CdCurve, t : Double, item : CdItem) -> CdItem {
  let (_, tangent) = cd_curve_at(curve, t)
  let cos = tangent.x.abs()
  let sin = if tangent.x < 0 { -tangent.y } else { tangent.y }
  let box = item.box
  let w = box.w * cos + (box.h + box.d) * sin.abs()
  let h = (box.w * sin.abs() + (box.h + box.d) * cos) / 2
  let angle = number(@math.atan2(sin, cos) * 180 / @math.PI)
  let content = placed(box, -box.w / 2, (box.d - box.h) / 2)
  let svg = "<g transform=\"translate(\{svg_units(w/2)} 0) rotate(\{angle})\">\{content}</g>"
  { ..item, box: { w, h, d: h, svg, }, }
}

///|
fn cd_box(diagram : @katex.TikzDiagram, ctx : Context) -> Box raise RenderError {
  let ctx = { ..ctx, display: false, }
  let cells = diagram.cells.map(line => line.map(body => expression(body, ctx)))
  let labels = diagram.arrows.map(arrow => {
    arrow.labels.map(label => cd_label_box(label, arrow.style, ctx))
  })
  let grid = cd_grid(diagram, cells, labels, ctx)
  let annotations : Array[Array[CdItem]] = []
  fn endpoint(ref_ : @katex.TikzEndpoint) -> CdItem raise RenderError {
    let (table, row, col) = match ref_ {
      Cell(r, c) => (grid, r, c)
      Label(i, j) => (annotations, i, j)
    }
    guard table.get(row) is Some(line) && line.get(col) is Some(item) else {
      raise Unsupported("Invalid tikzcd endpoint")
    }
    item
  }
  let paths = StringBuilder()
  let over = StringBuilder()
  let content = StringBuilder()
  guard grid is [[origin, ..], ..] else { return empty_box() }
  let mut left = origin.center.x
  let mut right = origin.center.x
  let mut top = origin.center.y
  let mut bottom = origin.center.y
  fn include_point(p : CdPoint, rx : Double, ry : Double) -> Unit {
    left = left.min(p.x - rx)
    right = right.max(p.x + rx)
    top = top.max(p.y + ry)
    bottom = bottom.min(p.y - ry)
  }
  fn include_item(item : CdItem) -> Unit {
    let box = item.box
    include_point(item.center, box.w / 2, (box.h + box.d) / 2)
    content.write_string(
      placed(box, item.center.x - box.w / 2, item.baseline()),
    )
  }
  for line in grid {
    for cell in line {
      include_item(cell)
    }
  }
  for i, arrow in diagram.arrows {
    let a = endpoint(arrow.source)
    let b = endpoint(arrow.target)
    let curve = cd_curve(a, b, arrow, ctx)
    if !arrow.style.phantom {
      // A cubic lies inside the convex hull of its controls. Tips require
      // extra room only at the two ends of the path.
      include_point(curve.start, 0.28, 0.28)
      include_point(curve.end, 0.28, 0.28)
      include_point(curve.c1, 0.1, 0.1)
      include_point(curve.c2, 0.1, 0.1)
      let layer = if arrow.style.crossing_over { over } else { paths }
      layer.write_string(cd_stroke(curve, arrow))
    }
    annotations.push(
      arrow.labels.mapi((j, label) => {
        let item = cd_label(curve, label, labels[i][j], ctx)
        let item = if label.side is Marking {
          cd_marking(curve, label.pos, item)
        } else {
          item
        }
        include_item(item)
        item
      }),
    )
  }
  let baseline = if grid.length() == 1 {
    origin.baseline()
  } else {
    (top + bottom) / 2 - svg_metric("axisHeight", ctx)
  }
  let svg = paths.to_string() + over.to_string() + content.to_string()
  let box = svg_make_box(right - left, top - baseline, baseline - bottom, svg)
  { ..box, svg: placed(box, -left, -baseline), }
}
