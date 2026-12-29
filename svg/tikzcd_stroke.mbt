///|
/// Tip coordinates are in thousandths of an em: x points into the shaft,
/// y to the left of the directed curve. `inset` is the join with the shaft,
/// not the extent of the ornament (`span`).
priv struct CdStrokeTip {
  path : String
  inset : Double
  span : Double
}

///|
fn cd_stroke_tip(tip : @katex.TikzTip, double_line : Bool) -> CdStrokeTip {
  fn head(x : Int32) -> String {
    if double_line {
      "M\{x} 0c95 31 219 114 268 220M\{x} 0c95 -31 219 -114 268 -220"
    } else {
      "M\{x} 0c85 30 165 109 185 205M\{x} 0c85 -30 165 -109 185 -205"
    }
  }
  match tip {
    Plain => { path: "", inset: 0, span: 0, }
    Head | TwoHeads => {
      // The wider head meets the two rails at (169, ±80).
      let inset = if double_line { 169.0 } else { 20.0 }
      let span = if double_line { 308.0 } else { 225.0 }
      if tip is TwoHeads {
        let join = if double_line {
          "M169 80h150M169 -80h150"
        } else {
          "M20 0h150"
        }
        {
          path: head(20) + join + head(170),
          inset: inset + 150,
          span: span + 150,
        }
      } else {
        { path: head(20), inset, span, }
      }
    }
    Tail =>
      if double_line {
        {
          path: "M20 220C69 114 193 31 288 0C193 -31 69 -114 20 -220",
          inset: 139,
          span: 308,
        }
      } else {
        {
          path: "M20 205C40 109 120 30 205 0C120 -30 40 -109 20 -205",
          inset: 205,
          span: 225,
        }
      }
    Bar => {
      let path = if double_line { "M20 -212V212" } else { "M20 -168V168" }
      { path, inset: 20, span: 40, }
    }
    Hook(..) =>
      if double_line {
        {
          path: "M104 80C-8 80 -8 236 104 236H124M20 -80H104",
          inset: 104,
          span: 144,
        }
      } else {
        { path: "M131 0C-17 0 -17 218 131 218H155", inset: 131, span: 175, }
      }
    Harpoon(..) =>
      if double_line {
        { path: "M20 80c75 22 150 92 174 158", inset: 20, span: 214, }
      } else {
        { path: "M20 0c85 30 165 109 185 205", inset: 20, span: 225, }
      }
  }
}

///|
fn cd_stroke_path(c : CdCurve) -> String {
  fn xy(p : CdPoint) -> String {
    "\{svg_units(p.x)} \{svg_units(p.y)}"
  }
  "M\{xy(c.start)}C\{xy(c.c1)} \{xy(c.c2)} \{xy(c.end)}"
}

///|
fn cd_stroke_dash(c : CdCurve, line : @katex.TikzLine) -> String {
  if line is Solid {
    return ""
  }
  // Three-point Gauss quadrature of the cubic's speed. Fit whole periods
  // so that both ends, including the last tip join, land inside a dash.
  fn speed(t : Double) -> Double {
    fn component(a : Double, b : Double, d : Double, e : Double) -> Double {
      (1 - t) * (1 - t) * (b - a) + 2 * t * (1 - t) * (d - b) + t * t * (e - d)
    }
    @math.hypot(
      component(c.start.x, c.c1.x, c.c2.x, c.end.x),
      component(c.start.y, c.c1.y, c.c2.y, c.end.y),
    )
  }
  let length = (
      5.0 * speed(0.1127016654) + 8 * speed(0.5) + 5 * speed(0.8872983346)
    ) /
    6
  guard length >= 0.06 else { return "" }
  let spacing = if line is Dashed { 0.44 } else { 0.13 }
  let period = length / (length / spacing).round().max(1)
  let on = if line is Dashed { period * 0.55 } else { 0.0002 }
  " stroke-dasharray=\"\{svg_units(on)} \{svg_units(period - on)}\" stroke-dashoffset=\"\{svg_units(on / 2)}\""
}

///|
fn cd_stroke(curve : CdCurve, arrow : @katex.TikzArrow) -> String {
  let style = arrow.style
  let a = cd_stroke_tip(style.start_tip, style.double_line)
  let b = cd_stroke_tip(style.end_tip, style.double_line)
  let (p, u) = cd_curve_at(curve, 0)
  let (q, v) = cd_curve_at(curve, 1)
  let chord = @math.hypot(q.x - p.x, q.y - p.y)
  let scale = (chord * 1000 / (a.span + b.span + 100)).min(1)
  let start = cd_curve_move(p, u, a.inset * scale / 1000)
  let end = cd_curve_move(q, v, -b.inset * scale / 1000)
  let handle = @math.hypot(curve.c1.x - p.x, curve.c1.y - p.y) *
    (1 - (a.inset + b.inset) * scale / (chord * 1000))
  fn rail(offset : Double) -> String {
    let s : CdPoint = { x: start.x - offset * u.y, y: start.y + offset * u.x, }
    let e : CdPoint = { x: end.x - offset * v.y, y: end.y + offset * v.x, }
    // Offset the circular arc itself, rather than painting a white strip
    // over a thick curve. Both rails retain the same endpoint tangents.
    let h = handle + 4.0 / 3 * offset * @math.tan(style.bend * @math.PI / 360)
    let c : CdCurve = {
      start: s,
      c1: cd_curve_move(s, u, h),
      c2: cd_curve_move(e, v, -h),
      end: e,
    }
    let width = if scale < 1 {
      " stroke-width=\"\{number(scale * 40)}\""
    } else {
      ""
    }
    // KaTeX CSS sets `stroke: none` on every SVG path inside a formula.
    "<path style=\"stroke:inherit\" d=\"\{cd_stroke_path(c)}\"\{width}\{cd_stroke_dash(c, style.line)}/>"
  }
  fn ornament(
    tip : @katex.TikzTip,
    path : String,
    origin : CdPoint,
    dir : CdPoint,
    sign : Double,
  ) -> String {
    guard path != "" else { return "" }
    let side = match tip {
      Hook(flipped~) | Harpoon(flipped~) if flipped => -scale
      _ => scale
    }
    fn factor(x : Double) -> String {
      number(x, precision=100000)
    }
    let matrix = "\{factor(sign*scale*dir.x)} \{factor(sign*scale*dir.y)} \{factor(-side*dir.y)} \{factor(side*dir.x)} \{svg_units(origin.x)} \{svg_units(origin.y)}"
    "<path style=\"stroke:inherit\" transform=\"matrix(\{matrix})\" d=\"\{path}\"/>"
  }
  let crossing = if style.crossing_over {
    "<path style=\"stroke:white\" stroke-width=\"360\" stroke-linecap=\"butt\" d=\"\{cd_stroke_path(curve)}\"/>"
  } else {
    ""
  }
  let shafts = if style.double_line {
    rail(0.08 * scale) + rail(-0.08 * scale)
  } else {
    rail(0)
  }
  let tips = ornament(style.start_tip, a.path, p, u, 1) +
    ornament(style.end_tip, b.path, q, v, -1)
  let color = style.stroke.map_or("currentColor", escape_xml)
  "<g fill=\"none\" stroke=\"\{color}\" stroke-width=\"40\" stroke-linecap=\"round\" stroke-linejoin=\"round\">\{crossing}\{shafts}\{tips}</g>"
}
