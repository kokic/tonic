///|
fn canonical_variant(variant : String) -> String {
  match variant {
    ""
    | "auto"
    | "normal"
    | "mathrm"
    | "mathnormal"
    | "text"
    | "textrm"
    | "main"
    | "ams" => "normal"
    "bold" | "mathbf" | "textbf" | "bf" => "bold"
    "italic" | "mathit" | "textit" | "it" => "italic"
    "bold-italic" | "boldsymbol" | "bm" => "bold-italic"
    "double-struck" | "mathbb" | "bbb" => "double-struck"
    "fraktur" | "mathfrak" | "frak" => "fraktur"
    "bold-fraktur" | "mathbffrak" => "bold-fraktur"
    "script" | "mathscr" | "scr" => "script"
    "bold-script" => "bold-script"
    "sans-serif" | "mathsf" | "sans" => "sans-serif"
    "bold-sans-serif" => "bold-sans-serif"
    "sans-serif-italic" | "mathsfit" => "sans-serif-italic"
    "sans-serif-bold-italic" => "sans-serif-bold-italic"
    "monospace" | "mathtt" | "tt" => "monospace"
    "mathcal" | "cal" => "-tex-calligraphic"
    "mathbfcal" => "-tex-bold-calligraphic"
    "smallop" => "-smallop"
    "largeop" => "-largeop"
    _ => variant
  }
}

///|
let empty_chain : Array[String] = []

///|
fn chain_for(name : String) -> Array[String] {
  for pair in variant_chains {
    if pair.0 == name {
      return pair.1
    }
  }
  empty_chain
}

///|
fn table_for(name : String) -> GlyphTable? {
  match name {
    "normal" => Some(normal_table)
    "bold" => Some(bold_table)
    "italic" => Some(italic_table)
    "bold-italic" => Some(bold_italic_table)
    "double-struck" => Some(double_struck_table)
    "fraktur" => Some(fraktur_table)
    "bold-fraktur" => Some(bold_fraktur_table)
    "sans-serif" => Some(sans_serif_table)
    "bold-sans-serif" => Some(bold_sans_serif_table)
    "sans-serif-italic" => Some(sans_serif_italic_table)
    "sans-serif-bold-italic" => Some(sans_serif_bold_italic_table)
    "monospace" => Some(monospace_table)
    "-smallop" => Some(smallop_table)
    "-largeop" => Some(largeop_table)
    "-size3" => Some(size3_table)
    "-size4" => Some(size4_table)
    "-size5" => Some(size5_table)
    "-size6" => Some(size6_table)
    "-size7" => Some(size7_table)
    "-ex-md" => Some(ex_md_table)
    "-lf-tp" => Some(lf_tp_table)
    "-rt-bt" => Some(rt_bt_table)
    "-tex-mathit" => Some(tex_mathit_table)
    "-tex-calligraphic" => Some(tex_calligraphic_table)
    "-tex-bold-calligraphic" => Some(tex_bold_calligraphic_table)
    "-tex-oldstyle" => Some(tex_oldstyle_table)
    "-tex-bold-oldstyle" => Some(tex_bold_oldstyle_table)
    "-tex-variant" => Some(tex_variant_table)
    _ => None
  }
}

///|
fn smp_bases(name : String) -> Array[Int32]? {
  for pair in smp_variant_bases {
    if pair.0 == name {
      return Some(pair.1)
    }
  }
  None
}

///|
fn smp_hole(cp : Int32) -> Int32 {
  for pair in smp_holes {
    if cp == pair.0 {
      return pair.1
    }
  }
  cp
}

///|
/// The Math Alphanumeric mapping owned by one variant, or `None` when this
/// variant does not define an entry for `cp`.
fn smp_target(name : String, cp : Int32) -> Int32? {
  let bases = match smp_bases(name) {
    Some(bases) => bases
    None => return None
  }
  for range in smp_ranges {
    let index = range.0
    let low = range.1
    let high = range.2
    if cp >= low && cp <= high {
      let base = bases[index]
      if base == 0 {
        continue
      }
      // There is no glyph at the position of final sigma.
      if cp == 0x3A2 {
        continue
      }
      return Some(smp_hole(base + cp - low))
    }
  }
  if bases[2] != 0 {
    for pair in smp_greek_upper {
      if cp == pair.0 {
        return Some(bases[2] + pair.1)
      }
    }
  }
  if bases[3] != 0 {
    for pair in smp_greek_lower {
      if cp == pair.0 {
        return Some(bases[3] + pair.1)
      }
    }
  }
  if name == "bold" {
    for pair in smp_bold_extra {
      if cp == pair.0 {
        return Some(pair.1)
      }
    }
  }
  None
}

///|
/// Applies the nearest Math Alphanumeric mapping visible through the variant's
/// prototype chain. An own glyph shadows an inherited mapping, matching the
/// order in which MathJax defines remap entries and then character data.
fn smp_remap(name : String, cp : Int32) -> Int32 {
  for variant in chain_for(name) {
    if table_for(variant) is Some(table) && contains(table, cp) {
      return cp
    }
    match smp_target(variant, cp) {
      Some(target) => return target
      None => ()
    }
  }
  cp
}

///|
fn find_variant(name : String, cp : Int32) -> Glyph? {
  for variant in chain_for(name) {
    if table_for(variant) is Some(table) {
      match find_in(table, cp) {
        Some(glyph) => return Some(glyph)
        None => ()
      }
    }
  }
  None
}
