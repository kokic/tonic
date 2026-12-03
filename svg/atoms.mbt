///|
/// Default NewCM math alphabet: bare letters are italic, everything else is
/// upright. Lowercase Greek and its variant forms follow MathJax's math-italic
/// convention; uppercase Greek stays upright.
fn math_char_is_italic(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= 'a' && ch <= 'z') ||
  (ch >= '\u{03B1}' && ch <= '\u{03C9}') ||
  ch == '\u{03D1}' ||
  ch == '\u{03D5}' ||
  ch == '\u{03D6}' ||
  ch == '\u{03DD}' ||
  ch == '\u{03F0}' ||
  ch == '\u{03F1}' ||
  ch == '\u{03F5}' ||
  ch == '\u{0131}' ||
  ch == '\u{0237}'
}

///|
fn math_char_variant(ch : Char, variant : String) -> String {
  if variant == "auto" {
    if math_char_is_italic(ch) {
      "italic"
    } else {
      "normal"
    }
  } else {
    variant
  }
}

///|
/// `@font.lookup` already falls back along the variant chain, so a glyph that
/// is missing from the requested variant is still found in `normal`; only a
/// character absent from every variant raises `MissingGlyph`.
fn math_char_box(
  ch : Char,
  variant : String,
  italic_correction~ : Bool = false,
) -> Box raise RenderError {
  match ch {
    '\t' => { w: 0.5, h: 0, d: 0, svg: "", }
    '\n' => empty_box()
    _ => glyph(ch, math_char_variant(ch, variant), italic_correction~)
  }
}

///|
fn math_chars(text : String, variant : String) -> Box raise RenderError {
  let boxes : Array[Box] = []
  for ch in text {
    boxes.push(math_char_box(ch, variant))
  }
  row(boxes)
}

///|
fn token_variant(mode : @katex.Mode, ctx : Context) -> String {
  if mode == @katex.Mode::Text && ctx.variant == "auto" {
    "normal"
  } else {
    ctx.variant
  }
}

///|
fn upright_variant(variant : String) -> String {
  if variant == "auto" {
    "normal"
  } else {
    variant
  }
}

///|
fn math_font_variant(font : String) -> String {
  match font {
    "mathrm" => "normal"
    "mathit" | "mathnormal" => "italic"
    "mathbf" | "bold" => "bold"
    "boldsymbol" => "bold-italic"
    "mathbb" => "double-struck"
    "mathcal" => "-tex-calligraphic"
    "mathscr" => "script"
    "mathfrak" => "fraktur"
    "mathsf" => "sans-serif"
    "mathsfit" => "sans-serif-italic"
    "mathtt" => "monospace"
    _ => "normal"
  }
}

///|
fn variant_parts(variant : String) -> (String, Bool, Bool) {
  match variant {
    "normal" => ("normal", false, false)
    "italic" => ("normal", false, true)
    "bold" => ("normal", true, false)
    "bold-italic" => ("normal", true, true)
    "sans-serif" => ("sans-serif", false, false)
    "sans-serif-italic" => ("sans-serif", false, true)
    "sans-serif-bold" | "bold-sans-serif" => ("sans-serif", true, false)
    "sans-serif-bold-italic" | "bold-sans-serif-italic" =>
      ("sans-serif", true, true)
    "monospace" => ("monospace", false, false)
    _ => ("normal", false, false)
  }
}

///|
fn compose_text_variant(family : String, bold : Bool, italic : Bool) -> String {
  if family == "monospace" {
    "monospace"
  } else if family == "sans-serif" {
    if bold && italic {
      "sans-serif-bold-italic"
    } else if bold {
      "sans-serif-bold"
    } else if italic {
      "sans-serif-italic"
    } else {
      "sans-serif"
    }
  } else if bold && italic {
    "bold-italic"
  } else if bold {
    "bold"
  } else if italic {
    "italic"
  } else {
    "normal"
  }
}

///|
fn text_font_variant(font : String, current : String) -> String {
  let (initial_family, initial_bold, initial_italic) = variant_parts(current)
  let mut family = initial_family
  let mut bold = initial_bold
  let mut italic = initial_italic
  match font {
    "\\text" => ()
    "\\textrm" | "\\textnormal" => family = "normal"
    "\\textsf" => family = "sans-serif"
    "\\texttt" => family = "monospace"
    "\\textbf" => bold = true
    "\\textmd" => bold = false
    "\\textit" => italic = true
    "\\textup" => italic = false
    "\\emph" => italic = !italic
    _ => ()
  }
  compose_text_variant(family, bold, italic)
}

///|
fn atom_render_spacing(text : String, ctx : Context) -> Box raise RenderError {
  match text {
    "\\nobreak" | "\\allowbreak" => empty_box()
    " " | "\u{00A0}" | "~" | "\\ " | "\\space" | "\\nobreakspace" =>
      math_char_box(' ', ctx.variant)
    _ => math_chars(symbol_or_error(text, @katex.Mode::Math), ctx.variant)
  }
}

///|
fn atom_render_text(
  body : Array[@katex.ParseNode],
  font : String,
  ctx : Context,
) -> Box raise RenderError {
  expression(body, { ..ctx, variant: text_font_variant(font, ctx.variant), })
}

///|
fn atom_render_font(
  body : @katex.ParseNode,
  font : String,
  ctx : Context,
) -> Box raise RenderError {
  render_node(body, { ..ctx, variant: math_font_variant(font), })
}

///|
fn atom_render_styling(
  body : Array[@katex.ParseNode],
  style : @katex.StyleLevel,
  reset_font : Bool,
  ctx : Context,
) -> Box raise RenderError {
  let (child, factor) = expression_style_context(ctx, style, reset_font)
  scaled(expression(body, child), factor)
}

///|
fn atom_render_color(
  body : Array[@katex.ParseNode],
  color : String,
  ctx : Context,
) -> Box raise RenderError {
  expression_wrap_color(expression(body, ctx), color)
}

///|
fn atom_render_href(
  body : Array[@katex.ParseNode],
  href : String,
  ctx : Context,
) -> Box raise RenderError {
  expression_wrap_href(expression(body, ctx), href)
}

///|
fn atom_render_math_choice(
  display : Array[@katex.ParseNode],
  text : Array[@katex.ParseNode],
  script : Array[@katex.ParseNode],
  scriptscript : Array[@katex.ParseNode],
  ctx : Context,
) -> Box raise RenderError {
  expression(
    expression_math_choice_body(display, text, script, scriptscript, ctx),
    ctx,
  )
}

///|
/// Standalone labels follow MathJax's non-fullwidth placement: the label is
/// baseline-aligned after the formula, separated by `tagIndent` (0.8em).
fn atom_render_tag(
  body : Array[@katex.ParseNode],
  tag : Array[@katex.ParseNode],
  ctx : Context,
) -> Box raise RenderError {
  let main = expression(body, ctx)
  let label = expression(tag, ctx)
  guard label.w > 0.0 else { return main }
  let x = main.w + 0.8
  {
    w: x + label.w,
    h: main.h.max(label.h),
    d: main.d.max(label.d),
    svg: placed(main, 0, 0) + placed(label, x, 0),
  }
}

///|
fn atom_render_phantom(
  body : Array[@katex.ParseNode],
  ctx : Context,
) -> Box raise RenderError {
  let inner = expression(body, ctx)
  { w: inner.w, h: inner.h, d: inner.d, svg: "", }
}

///|
fn atom_render_vphantom(
  body : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  { w: 0, h: inner.h, d: inner.d, svg: "", }
}

///|
fn atom_render_smash(
  body : @katex.ParseNode,
  smash_height : Bool,
  smash_depth : Bool,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  {
    ..inner,
    h: if smash_height {
      0
    } else {
      inner.h
    },
    d: if smash_depth {
      0
    } else {
      inner.d
    },
  }
}

///|
fn atom_render_vcenter(
  body : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  let axis = 0.25
  let shift = 0.5 * (inner.h - inner.d) - axis
  {
    w: inner.w,
    h: (inner.h - shift).max(0),
    d: (inner.d + shift).max(0),
    svg: placed(inner, 0, -shift),
  }
}

///|
fn atom_render_raise(
  body : @katex.ParseNode,
  dy : @katex.Measurement,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  let amount = measure(dy, ctx)
  {
    w: inner.w,
    h: (inner.h + amount).max(0),
    d: (inner.d - amount).max(0),
    svg: placed(inner, 0, amount),
  }
}

///|
fn atom_render_reflect(
  body : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  {
    ..inner,
    svg: "<g transform=\"translate(\{number(inner.w * 1000)} 0) scale(-1 1)\">" +
    inner.svg +
    "</g>",
  }
}

///|
fn atom_render_lap(
  alignment : @katex.LapAlignment,
  body : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(body, ctx)
  let x = match alignment {
    @katex.LapAlignment::LLap => -inner.w
    @katex.LapAlignment::CLap => -inner.w / 2
    @katex.LapAlignment::RLap => 0
  }
  { w: 0, h: inner.h, d: inner.d, svg: placed(inner, x, 0), }
}

///|
fn atom_render_rule(
  width : @katex.Measurement,
  height : @katex.Measurement,
  shift : @katex.Measurement?,
  ctx : Context,
) -> Box raise RenderError {
  let w = measure(width, ctx)
  let h = measure(height, ctx)
  let shift = shift.map_or(0.0, value => measure(value, ctx))
  let top = shift + h
  { w, h: top.max(0), d: (-shift).max(0), svg: rect(0, shift, w, h), }
}

///|
fn atom_render_kern(
  dimension : @katex.Measurement,
  ctx : Context,
) -> Box raise RenderError {
  { w: measure(dimension, ctx), h: 0, d: 0, svg: "", }
}

///|
fn atom_render_sizing(
  body : Array[@katex.ParseNode],
  size : Int32,
  ctx : Context,
) -> Box raise RenderError {
  scaled(expression(body, ctx), @backend.katex_size_multiplier(size))
}

///|
fn atom_render_pmb(
  body : Array[@katex.ParseNode],
  ctx : Context,
) -> Box raise RenderError {
  let inner = expression(body, { ..ctx, variant: "bold", })
  let shadow = placed(inner, 0.02, 0.01)
  { w: inner.w + 0.02, h: inner.h + 0.01, d: inner.d, svg: inner.svg + shadow, }
}

///|
fn atom_render_verb(body : String, star : Bool) -> Box raise RenderError {
  let out = StringBuilder()
  for ch in body {
    match ch {
      ' ' => out.write_char(if star { '\u{2423}' } else { '\u{00A0}' })
      _ => out.write_char(ch)
    }
  }
  math_chars(out.to_string(), "monospace")
}

///|
fn atom_render_token(
  text : String,
  mode : @katex.Mode,
  ctx : Context,
) -> Box raise RenderError {
  let value = symbol_or_error(text, mode)
  let variant = token_variant(mode, ctx)
  if text == "\\varnothing" && mode is Math {
    glyph('∅', "-tex-variant")
  } else if value == "∂" && variant == "auto" && mode is Math {
    glyph('𝜕', "normal", italic_correction=true)
  } else if mode is Math && value is [ch] {
    math_char_box(ch, variant, italic_correction=variant != "normal")
  } else {
    math_chars(value, variant)
  }
}

///|
fn atom_render_atom(
  text : String,
  mode : @katex.Mode,
  family : @katex.AtomFamily,
  ctx : Context,
) -> Box raise RenderError {
  let variant = match family {
    @katex.AtomFamily::Mop => upright_variant(token_variant(mode, ctx))
    _ => token_variant(mode, ctx)
  }
  math_chars(symbol_or_error(text, mode), variant)
}

///|
/// Renders the node kinds owned by the atom/style/text layer. Returning
/// `None` delegates layout (fractions, radicals, scripts, operators,
/// delimiters) and decoration (accents, arrows, braces, arrays, CD) to their
/// respective modules.
fn atom_node(node : @katex.ParseNode, ctx : Context) -> Box? raise RenderError {
  match node {
    @katex.ParseNode::Internal(..) | @katex.ParseNode::EnvironmentEnd(..) =>
      Some(empty_box())
    @katex.ParseNode::Raw(string~, mode~) =>
      Some(atom_render_token(string, mode, ctx))
    @katex.ParseNode::ColorToken(color~, mode~) =>
      Some(atom_render_token(color, mode, ctx))
    @katex.ParseNode::Size(value~, is_blank~, ..) =>
      Some({
        w: if is_blank {
          0
        } else {
          measure(value, ctx)
        },
        h: 0,
        d: 0,
        svg: "",
      })
    @katex.ParseNode::Url(url~, mode~) =>
      Some(atom_render_token(url, mode, ctx))
    @katex.ParseNode::Styling(body~, style~, reset_font~, ..) =>
      Some(atom_render_styling(body, style, reset_font, ctx))
    @katex.ParseNode::Text(body~, font~, ..) =>
      Some(atom_render_text(body, font, ctx))
    @katex.ParseNode::Font(body~, font~, ..) =>
      Some(atom_render_font(body, font, ctx))
    @katex.ParseNode::MClass(body~, ..) => Some(expression(body, ctx))
    @katex.ParseNode::Smash(body~, smash_height~, smash_depth~, ..) =>
      Some(atom_render_smash(body, smash_height, smash_depth, ctx))
    @katex.ParseNode::Phantom(body~, ..) => Some(atom_render_phantom(body, ctx))
    @katex.ParseNode::VPhantom(body~, ..) =>
      Some(atom_render_vphantom(body, ctx))
    @katex.ParseNode::Pmb(body~, ..) => Some(atom_render_pmb(body, ctx))
    @katex.ParseNode::VCenter(body~, ..) => Some(atom_render_vcenter(body, ctx))
    @katex.ParseNode::Rule(width~, height~, shift~, ..) =>
      Some(atom_render_rule(width, height, shift, ctx))
    @katex.ParseNode::RaiseBox(dy~, body~, ..) =>
      Some(atom_render_raise(body, dy, ctx))
    @katex.ParseNode::HBox(body~, ..) =>
      Some(expression(body, { ..ctx, variant: "normal", }))
    @katex.ParseNode::ReflectBox(body~, ..) =>
      Some(atom_render_reflect(body, ctx))
    @katex.ParseNode::Lap(alignment~, body~, ..) =>
      Some(atom_render_lap(alignment, body, ctx))
    @katex.ParseNode::MathChoice(display~, text~, script~, scriptscript~, ..) =>
      Some(atom_render_math_choice(display, text, script, scriptscript, ctx))
    @katex.ParseNode::Sizing(body~, size~, ..) =>
      Some(atom_render_sizing(body, size, ctx))
    @katex.ParseNode::Kern(dimension~, ..) =>
      Some(atom_render_kern(dimension, ctx))
    @katex.ParseNode::Color(body~, color~, ..) =>
      Some(atom_render_color(body, color, ctx))
    @katex.ParseNode::Href(href~, body~, ..) =>
      Some(atom_render_href(body, href, ctx))
    // `Html` is only produced after the parser's trust policy accepts the
    // command, and SVG has no HTML attribute model; keep the wrapper
    // transparent so trusted \htmlClass and friends still show their body.
    @katex.ParseNode::Html(body~, ..) => Some(expression(body, ctx))
    @katex.ParseNode::IncludeGraphics(..) => raise Unsupported("external image")
    @katex.ParseNode::Tag(body~, tag~, ..) =>
      Some(atom_render_tag(body, tag, ctx))
    @katex.ParseNode::Cr(new_line=true, ..) =>
      raise Unsupported("explicit line break outside an array")
    @katex.ParseNode::Cr(new_line=false, ..) => Some(empty_box())
    @katex.ParseNode::HtmlMathML(mathml~, html~, ..) =>
      if is_not_mathml(mathml) {
        Some(not_alone_box())
      } else {
        Some(html_mathml_box(html, mathml, ctx))
      }
    @katex.ParseNode::OrdGroup(body~, ..) => Some(expression(body, ctx))
    @katex.ParseNode::TextOrd(text~, mode~, ..) =>
      Some(atom_render_token(text, mode, ctx))
    @katex.ParseNode::MathOrd(text~, mode~, ..) =>
      Some(atom_render_token(text, mode, ctx))
    @katex.ParseNode::Spacing(text~, ..) => Some(atom_render_spacing(text, ctx))
    @katex.ParseNode::AccentToken(text~, mode~, ..) =>
      Some(atom_render_token(text, mode, ctx))
    @katex.ParseNode::OperatorToken(text~, mode~, ..) =>
      Some(
        math_chars(
          symbol_or_error(text, mode),
          upright_variant(token_variant(mode, ctx)),
        ),
      )
    @katex.ParseNode::Verb(body~, star~, ..) =>
      Some(atom_render_verb(body, star))
    @katex.ParseNode::Atom(text~, mode~, family~, ..) =>
      Some(atom_render_atom(text, mode, family, ctx))
    @katex.ParseNode::Infix(replace_with~, mode~, ..) =>
      Some(atom_render_token(replace_with, mode, ctx))
    _ => None
  }
}
