///|
/// One NewCM glyph, with metrics in em and an SVG path in font units.
///
/// `path` is a complete SVG `d` attribute value. Coordinates use the font
/// convention: the y axis points up and one em is 1000 units. The path is
/// wrapped in `M...Z` exactly like MathJax's `'M' + p + 'Z'`.
/// The empty string is used for spacing glyphs that have no outline.
pub(all) struct Glyph {
  w : Double
  h : Double
  d : Double
  ic : Double
  path : String
}

///|
priv struct GlyphTable {
  points : Array[Int]
  records : Array[String]
}

///|
let normal_table : GlyphTable = { points: normal_points, records: normal_glyphs }

///|
let bold_table : GlyphTable = { points: bold_points, records: bold_glyphs }

///|
let italic_table : GlyphTable = { points: italic_points, records: italic_glyphs }

///|
let bold_italic_table : GlyphTable = {
  points: bold_italic_points,
  records: bold_italic_glyphs,
}

///|
let double_struck_table : GlyphTable = {
  points: double_struck_points,
  records: double_struck_glyphs,
}

///|
let fraktur_table : GlyphTable = { points: fraktur_points, records: fraktur_glyphs }

///|
let bold_fraktur_table : GlyphTable = {
  points: bold_fraktur_points,
  records: bold_fraktur_glyphs,
}

///|
let sans_serif_table : GlyphTable = {
  points: sans_serif_points,
  records: sans_serif_glyphs,
}

///|
let bold_sans_serif_table : GlyphTable = {
  points: bold_sans_serif_points,
  records: bold_sans_serif_glyphs,
}

///|
let sans_serif_italic_table : GlyphTable = {
  points: sans_serif_italic_points,
  records: sans_serif_italic_glyphs,
}

///|
let sans_serif_bold_italic_table : GlyphTable = {
  points: sans_serif_bold_italic_points,
  records: sans_serif_bold_italic_glyphs,
}

///|
let monospace_table : GlyphTable = {
  points: monospace_points,
  records: monospace_glyphs,
}

///|
let smallop_table : GlyphTable = { points: smallop_points, records: smallop_glyphs }

///|
let largeop_table : GlyphTable = { points: largeop_points, records: largeop_glyphs }

///|
let size3_table : GlyphTable = { points: size3_points, records: size3_glyphs }

///|
let size4_table : GlyphTable = { points: size4_points, records: size4_glyphs }

///|
let size5_table : GlyphTable = { points: size5_points, records: size5_glyphs }

///|
let size6_table : GlyphTable = { points: size6_points, records: size6_glyphs }

///|
let size7_table : GlyphTable = { points: size7_points, records: size7_glyphs }

///|
let ex_md_table : GlyphTable = { points: ex_md_points, records: ex_md_glyphs }

///|
let lf_tp_table : GlyphTable = { points: lf_tp_points, records: lf_tp_glyphs }

///|
let rt_bt_table : GlyphTable = { points: rt_bt_points, records: rt_bt_glyphs }

///|
let tex_mathit_table : GlyphTable = {
  points: tex_mathit_points,
  records: tex_mathit_glyphs,
}

///|
let tex_calligraphic_table : GlyphTable = {
  points: tex_calligraphic_points,
  records: tex_calligraphic_glyphs,
}

///|
let tex_bold_calligraphic_table : GlyphTable = {
  points: tex_bold_calligraphic_points,
  records: tex_bold_calligraphic_glyphs,
}

///|
let tex_oldstyle_table : GlyphTable = {
  points: tex_oldstyle_points,
  records: tex_oldstyle_glyphs,
}

///|
let tex_bold_oldstyle_table : GlyphTable = {
  points: tex_bold_oldstyle_points,
  records: tex_bold_oldstyle_glyphs,
}

///|
let tex_variant_table : GlyphTable = {
  points: tex_variant_points,
  records: tex_variant_glyphs,
}

///|
/// The decoder alphabet for packed path data. There are exactly sixteen
/// characters; a byte stores two of them.
let path_alphabet : Array[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '-', ' ', 'M', 'L', 'C',
]

///|
fn read_u16(bytes : Bytes, offset : Int) -> Int {
  bytes[offset].to_int() | (bytes[offset + 1].to_int() << 8)
}

///|
fn read_i16(bytes : Bytes, offset : Int) -> Int {
  let value = read_u16(bytes, offset)
  if value >= 0x8000 { value - 0x10000 } else { value }
}

///|
fn decode_glyph(entry : String) -> Glyph {
  let bytes = @base64.decode_lossy(entry)
  let h = read_i16(bytes, 0).to_double() / 1000.0
  let d = read_i16(bytes, 2).to_double() / 1000.0
  let w = read_i16(bytes, 4).to_double() / 1000.0
  let ic = read_i16(bytes, 6).to_double() / 1000.0
  let length = read_u16(bytes, 8)
  let path = if length == 0 {
    ""
  } else {
    let out = StringBuilder()
    for i in 0..<length {
      let byte = bytes[10 + i / 2].to_int()
      let code = if i % 2 == 0 { byte >> 4 } else { byte & 15 }
      out.write_char(path_alphabet[code])
    }
    out.write_char('Z')
    out.to_string()
  }
  { w, h, d, ic, path }
}

///|
fn contains(table : GlyphTable, cp : Int) -> Bool {
  let mut low = 0
  let mut high = table.points.length() - 1
  while low <= high {
    let middle = (low + high) >> 1
    let point = table.points[middle]
    if point == cp {
      return true
    }
    if point < cp {
      low = middle + 1
    } else {
      high = middle - 1
    }
  }
  false
}

///|
fn find_in(table : GlyphTable, cp : Int) -> Glyph? {
  let mut low = 0
  let mut high = table.points.length() - 1
  while low <= high {
    let middle = (low + high) >> 1
    let point = table.points[middle]
    if point == cp {
      return Some(decode_glyph(table.records[middle]))
    }
    if point < cp {
      low = middle + 1
    } else {
      high = middle - 1
    }
  }
  None
}

///|
/// Looks up a glyph by MathJax variant name.
///
/// Variants are the MathJax names (`normal`, `italic`, `bold`,
/// `bold-italic`, `double-struck`, `script`, `fraktur`, `sans-serif`,
/// `monospace`, and their bold/italic extensions), plus the internal
/// `-smallop`, `-largeop`, `-size3`..`-size7`, `-ex-md`, `-lf-tp`, `-rt-bt`
/// and `-tex-*` variants. `size_variant(index)` returns the MathJax name for a
/// delimiter size index. `auto` and the empty string mean `normal`.
///
/// Characters in the Basic Latin/Greek/digit ranges are first mapped to the
/// Math Alphanumerics block, exactly as MathJax does before rendering. The
/// returned metrics are in em; `path` is in 1000-units-per-em font space with
/// y increasing upwards.
pub fn lookup(ch : Char, variant : String) -> Glyph? {
  let name = canonical_variant(variant)
  let cp = smp_remap(name, ch.to_int())
  find_variant(name, cp)
}
