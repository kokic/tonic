///|
/// Local em units, with y increasing above the baseline. Only the root flips y.
priv struct Box {
  w : Double
  h : Double
  d : Double
  svg : String
}

///|
fn empty_box() -> Box {
  { w: 0, h: 0, d: 0, svg: "", }
}

///|
fn number(value : Double, precision~ : Double = 10) -> String {
  ((value * precision).round() / precision).to_string()
}

///|
fn placed(box : Box, x : Double, y : Double, scale~ : Double = 1) -> String {
  guard box.svg != "" else { "" }
  let shift = if x == 0 && y == 0 {
    ""
  } else {
    "translate(\{number(x * 1000)} \{number(y * 1000)})"
  }
  let zoom = if scale == 1 {
    ""
  } else {
    "scale(\{number(scale, precision=1000)})"
  }
  guard shift != "" || zoom != "" else { box.svg }
  "<g transform=\"\{shift}\{zoom}\">\{box.svg}</g>"
}

///|
fn scaled(box : Box, factor : Double) -> Box {
  {
    w: box.w * factor,
    h: box.h * factor,
    d: box.d * factor,
    svg: placed(box, 0, 0, scale=factor),
  }
}

///|
fn row(children : Array[Box]) -> Box {
  guard children is [first, ..] else { return empty_box() }
  let out = StringBuilder()
  let mut width = 0.0
  let mut height = first.h
  let mut depth = first.d
  for child in children {
    out.write_string(placed(child, width, 0))
    width += child.w
    height = height.max(child.h)
    depth = depth.max(child.d)
  }
  { w: width, h: height, d: depth, svg: out.to_string(), }
}

///|
fn rect(x : Double, y : Double, w : Double, h : Double) -> String {
  guard w > 0 && h > 0 else { "" }
  "<rect x=\"\{number(x*1000)}\" y=\"\{number(y*1000)}\" width=\"\{number(w*1000)}\" height=\"\{number(h*1000)}\"/>"
}

///|
fn escape_xml(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&apos;")
}

///|
fn glyph(
  ch : Char,
  variant : String,
  italic_correction~ : Bool = false,
) -> Box raise RenderError {
  let variant = if variant == "auto" { "normal" } else { variant }
  guard @font.lookup(ch, variant) is Some(g) else {
    raise MissingGlyph(ch, variant)
  }
  {
    w: g.w + (if italic_correction { g.ic } else { 0 }),
    h: g.h,
    d: g.d,
    svg: if g.path == "" {
      ""
    } else {
      "<path d=\"\{g.path}\"/>"
    },
  }
}

///|
fn chars(text : String, variant : String) -> Box raise RenderError {
  let boxes = []
  for ch in text {
    boxes.push(glyph(ch, variant))
  }
  row(boxes)
}
