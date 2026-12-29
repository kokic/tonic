///|
/// Fixed-size and stretchy delimiter data for one character.
///
/// `size_chars[i]` is the character to draw at `sizes[i]` with
/// `size_variants[i]`. `stretch[i]` is the i-th assembly part (character 0
/// means "missing middle part") with `stretch_variants[i]`.
/// `h`/`d`/`w` are the MathJax `HDW` values: for vertical delimiters h/d are
/// the nominal size and w the multi-character width; for horizontal delimiters
/// h/d are the multi-character size and w the nominal width.  `hd` is the
/// extender's original `[h, d]` and `full_ext` is present for arrows that need
/// full-size extenders.
pub(all) struct Delimiter {
  vertical : Bool
  sizes : Array[Double]
  size_chars : Array[Char]
  size_variants : Array[String]
  stretch : Array[Char]
  stretch_variants : Array[String]
  h : Double
  d : Double
  w : Double
  ext : Double
  min_size : Double
  hd : Array[Double]
  full_ext : Array[Double]
}

///|
/// Returns MathJax delimiter data for `ch`, or `None` when the character has
/// no fixed-size or stretchy variant in NewCM.
///
/// The character may be an alias (for example `-` maps to the minus glyph);
/// the returned `size_chars`/`stretch` entries already contain the resolved
/// characters.
pub fn delimiter(ch : Char) -> Delimiter? {
  delimiter_data.get(ch.to_int())
}

///|
/// The i-th MathJax size variant, 0-based. There are eight:
/// `normal`, `-smallop`, `-largeop`, `-size3`, `-size4`, `-size5`, `-size6`,
/// `-size7`.
pub fn size_variant(index : Int32) -> String {
  if index >= 0 && index < size_variants.length() {
    size_variants[index]
  } else {
    ""
  }
}

///|
/// The number of fixed-size variants (8).
pub fn size_variant_count() -> Int32 {
  size_variants.length()
}

///|
/// The i-th MathJax stretchy variant, 0-based: `normal`, `-ex-md`, `-size3`,
/// `-lf-tp`, `-rt-bt`.
pub fn stretch_variant(index : Int32) -> String {
  if index >= 0 && index < stretch_variants.length() {
    stretch_variants[index]
  } else {
    ""
  }
}
