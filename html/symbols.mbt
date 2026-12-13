///|
fn symbol_info(value : String, mode : @katex.Mode) -> (String, String)? {
  symbol_data.get((if mode == Math { "math" } else { "text" }, value))
}

///|
fn symbol_value(value : String, mode : @katex.Mode) -> String {
  symbol_info(value, mode).map_or(value, entry => entry.1)
}

///|
fn lookup_metrics(
  value : String,
  font : String,
  mode : @katex.Mode,
) -> CharacterMetrics? {
  character_metrics(symbol_value(value, mode), font, mode)
}

///|
fn make_symbol(
  value : String,
  font : String,
  mode : @katex.Mode,
  options : Options,
  classes~ : Array[String] = [],
) -> HtmlNode {
  let value = symbol_value(value, mode)
  make_glyph(
    value,
    character_metrics(value, font, mode),
    mode,
    options,
    classes,
  )
}

///|
fn make_glyph(
  value : String,
  metrics : CharacterMetrics?,
  mode : @katex.Mode,
  options : Options,
  classes : Array[String],
) -> HtmlNode {
  let node = html_node("symbol", classes~)
  if metrics is Some(metrics) {
    node.height = metrics.height
    node.depth = metrics.depth
    node.italic = if mode == Text || options.font == "mathit" {
      0.0
    } else {
      metrics.italic
    }
    node.skew = metrics.skew
    node.width = metrics.width
  }
  if value is [ch, ..] && unicode_script(ch.to_int()) is Some(script) {
    node.classes.push(script + "_fallback")
  }
  node.text = match value {
    "î" => "ı̂"
    "ï" => "ı̈"
    "í" => "ı́"
    "ì" => "ı̀"
    _ => value
  }
  node.max_font_size = options.size_multiplier
  node.apply_options(options)
  node
}

///|
fn make_math_symbol(
  value : String,
  mode : @katex.Mode,
  options : Options,
  classes : Array[String],
) -> HtmlNode {
  if options.font == "boldsymbol" &&
    lookup_metrics(value, "Main-Bold", mode) is Some(metrics) {
    return make_glyph(
      symbol_value(value, mode),
      Some(metrics),
      mode,
      options,
      [..classes, "mathbf"],
    )
  }
  let (family, text) = symbol_info(value, mode).unwrap_or(("main", value))
  let (font, classes) = if value == "\\" || family == "main" {
    ("Main-Regular", classes)
  } else {
    ("AMS-Regular", [..classes, "amsrm"])
  }
  make_glyph(text, character_metrics(text, font, mode), mode, options, classes)
}

///|
fn text_font_name(family : String, weight : String, shape : String) -> String {
  let base = match family {
    "amsrm" => "AMS"
    "textrm" | "" => "Main"
    "textsf" => "SansSerif"
    "texttt" => "Typewriter"
    _ => family
  }
  let variant = match (weight, shape) {
    ("textbf", "textit") => "BoldItalic"
    ("textbf", _) => "Bold"
    (_, "textit") => "Italic"
    _ => "Regular"
  }
  "\{base}-\{variant}"
}

///|
fn math_font_name(font : String) -> String {
  match font {
    "mathbf" => "Main-Bold"
    "textit" | "mathit" => "Main-Italic"
    "mathnormal" => "Math-Italic"
    "mathsfit" => "SansSerif-Italic"
    "mathbb" => "AMS-Regular"
    "mathcal" => "Caligraphic-Regular"
    "mathfrak" => "Fraktur-Regular"
    "mathscr" => "Script-Regular"
    "mathsf" => "SansSerif-Regular"
    "mathtt" => "Typewriter-Regular"
    _ => "Main-Regular"
  }
}

///|
fn wide_font(text : String, mode : @katex.Mode) -> (String, String)? {
  guard text is [ch, ..] else { None }
  let code = ch.to_int()
  let index = if code >= 0x1d400 && code < 0x1d6a4 {
    (code - 0x1d400) / 52
  } else if code >= 0x1d7ce && code <= 0x1d7ff {
    [0, -1, 8, 9, 12][(code - 0x1d7ce) / 10]
  } else if code == 0x1d6a5 || code == 0x1d6a6 {
    0
  } else {
    -1
  }
  let (font, math_class, text_class) = match index {
    0 => ("Main-Bold", "mathbf", "textbf")
    1 => ("Math-Italic", "mathnormal", "textit")
    2 => ("Main-BoldItalic", "boldsymbol", "boldsymbol")
    3 if code < 0x1d4b6 => ("Script-Regular", "mathscr", "textscr")
    5 => ("Fraktur-Regular", "mathfrak", "textfrak")
    6 => ("AMS-Regular", "mathbb", "textbb")
    7 => ("Fraktur-Regular", "mathboldfrak", "textboldfrak")
    8 => ("SansSerif-Regular", "mathsf", "textsf")
    9 => ("SansSerif-Bold", "mathboldsf", "textboldsf")
    10 => ("SansSerif-Italic", "mathitsf", "textitsf")
    12 => ("Typewriter-Regular", "mathtt", "texttt")
    _ => return None
  }
  Some((font, if mode == Math { math_class } else { text_class }))
}

///|
fn make_ord(group : @katex.ParseNode, options : Options) -> HtmlNode {
  let (mode, text, mathord) = match group {
    MathOrd(mode~, text~, ..) => (mode, text, true)
    TextOrd(mode~, text~, ..) | Spacing(mode~, text~, ..) => (mode, text, false)
    _ => return make_span([], [])
  }
  if wide_font(text, mode) is Some((font, font_class)) {
    return make_symbol(text, font, mode, options, classes=["mord", font_class])
  }
  let (family, value) = symbol_info(text, mode).unwrap_or(("main", text))
  let { font_weight: weight, font_shape: shape, .. } = options
  let use_font = mode == Math || options.font != ""
  let font = if use_font { options.font } else { options.font_family }
  if font != "" {
    let (name, classes) = if font == "boldsymbol" {
      if mathord &&
        character_metrics(value, "Math-BoldItalic", mode) is Some(metrics) {
        return make_glyph(value, Some(metrics), mode, options, [
          "mord", "boldsymbol",
        ])
      }
      ("Main-Bold", ["mord", "mathbf"])
    } else if use_font {
      (math_font_name(font), ["mord", font])
    } else {
      (text_font_name(font, weight, shape), ["mord", font, weight, shape])
    }
    if character_metrics(value, name, mode) is Some(metrics) {
      return make_glyph(value, Some(metrics), mode, options, classes)
    }
    if text is ("--" | "---" | "``" | "''") && name.has_prefix("Typewriter") {
      return make_fragment(
        text
        .to_array()
        .map(ch => {
          make_symbol(
            ch.to_string(),
            name,
            mode,
            options,
            classes=classes.copy(),
          )
        }),
      )
    }
  }
  let (name, classes) = if mathord {
    ("Math-Italic", ["mord", "mathnormal"])
  } else if family == "ams" {
    (text_font_name("amsrm", weight, shape), ["mord", "amsrm", weight, shape])
  } else {
    (text_font_name("textrm", weight, shape), ["mord", weight, shape])
  }
  make_glyph(
    value,
    character_metrics(value, name, mode),
    mode,
    options,
    classes,
  )
}
