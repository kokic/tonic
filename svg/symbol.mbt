///|
/// Resolves a symbol name through the registry for the node's own mode. A
/// literal character that is not registered is already Unicode and can be
/// drawn as is. This non-raising form is used by delimiter/operator layout.
fn symbol(text : String, mode : @katex.Mode) -> String {
  @katex.unicode_symbol_in_mode(text, mode).unwrap_or(text)
}

///|
/// Like `symbol`, but an unresolved command is a real missing glyph rather
/// than a literal backslash spelling in the output.
fn symbol_or_error(
  text : String,
  mode : @katex.Mode,
) -> String raise RenderError {
  match @katex.unicode_symbol_in_mode(text, mode) {
    Some(value) => value
    None =>
      if text.length() > 0 && text[0] == '\\' {
        raise MissingGlyph('\\', text)
      } else {
        text
      }
  }
}

///|
/// The single symbol represented by a node, if the node is a plain symbol or a
/// transparent wrapper around one. Multi-node material (logos, constructed
/// relations) deliberately returns `None`.
fn node_symbol_text(node : @katex.ParseNode) -> (String, @katex.Mode)? {
  match node {
    @katex.ParseNode::TextOrd(text~, mode~, ..)
    | @katex.ParseNode::MathOrd(text~, mode~, ..)
    | @katex.ParseNode::Atom(text~, mode~, ..)
    | @katex.ParseNode::OperatorToken(text~, mode~, ..)
    | @katex.ParseNode::AccentToken(text~, mode~, ..) => Some((text, mode))
    @katex.ParseNode::MClass(body~, ..)
    | @katex.ParseNode::OrdGroup(body~, ..) =>
      match body {
        [single] => node_symbol_text(single)
        _ => None
      }
    @katex.ParseNode::HtmlMathML(mathml~, ..) =>
      match mathml {
        [single] => node_symbol_text(single)
        _ => None
      }
    _ => None
  }
}

///|
fn semantic_symbol_char(
  nodes : Array[@katex.ParseNode],
) -> (Char, @katex.Mode)? raise RenderError {
  match nodes {
    [single] =>
      match node_symbol_text(single) {
        Some((text, mode)) => {
          let value = symbol_or_error(text, mode)
          if value is [ch] {
            Some((ch, mode))
          } else {
            None
          }
        }
        None => None
      }
    _ => None
  }
}

///|
/// True for the MathML alternative KaTeX gives `\not`: a lone combining slash.
fn is_not_mathml(mathml : Array[@katex.ParseNode]) -> Bool {
  match mathml {
    [node] =>
      match node {
        @katex.ParseNode::TextOrd(text~, ..) => text == "\u{0338}"
        _ => false
      }
    _ => false
  }
}

///|
fn is_not_marker(node : @katex.ParseNode) -> Bool {
  match node {
    @katex.ParseNode::HtmlMathML(mathml~, ..) => is_not_mathml(mathml)
    _ => false
  }
}

///|
/// MathJax's NotItem remap: negated relations are drawn as one precomposed
/// glyph when the font has it, and as a combining-slash overlay otherwise.
let not_remap : Array[(Char, Char)] = [
  ('\u{2190}', '\u{219A}'),
  ('\u{2192}', '\u{219B}'),
  ('\u{2194}', '\u{21AE}'),
  ('\u{21D0}', '\u{21CD}'),
  ('\u{21D2}', '\u{21CF}'),
  ('\u{21D4}', '\u{21CE}'),
  ('\u{2208}', '\u{2209}'),
  ('\u{220B}', '\u{220C}'),
  ('\u{2223}', '\u{2224}'),
  ('\u{2225}', '\u{2226}'),
  ('\u{223C}', '\u{2241}'),
  ('~', '\u{2241}'),
  ('\u{2243}', '\u{2244}'),
  ('\u{2245}', '\u{2247}'),
  ('\u{2248}', '\u{2249}'),
  ('\u{224D}', '\u{226D}'),
  ('=', '\u{2260}'),
  ('\u{2261}', '\u{2262}'),
  ('<', '\u{226E}'),
  ('>', '\u{226F}'),
  ('\u{2264}', '\u{2270}'),
  ('\u{2265}', '\u{2271}'),
  ('\u{2272}', '\u{2274}'),
  ('\u{2273}', '\u{2275}'),
  ('\u{2276}', '\u{2278}'),
  ('\u{2277}', '\u{2279}'),
  ('\u{227A}', '\u{2280}'),
  ('\u{227B}', '\u{2281}'),
  ('\u{2282}', '\u{2284}'),
  ('\u{2283}', '\u{2285}'),
  ('\u{2286}', '\u{2288}'),
  ('\u{2287}', '\u{2289}'),
  ('\u{22A2}', '\u{22AC}'),
  ('\u{22A8}', '\u{22AD}'),
  ('\u{22A9}', '\u{22AE}'),
  ('\u{22AB}', '\u{22AF}'),
  ('\u{227C}', '\u{22E0}'),
  ('\u{227D}', '\u{22E1}'),
  ('\u{2291}', '\u{22E2}'),
  ('\u{2292}', '\u{22E3}'),
  ('\u{22B2}', '\u{22EA}'),
  ('\u{22B3}', '\u{22EB}'),
  ('\u{22B4}', '\u{22EC}'),
  ('\u{22B5}', '\u{22ED}'),
  ('\u{2203}', '\u{2204}'),
]

///|
fn not_negated(ch : Char) -> Char? {
  for pair in not_remap {
    if pair.0 == ch {
      return Some(pair.1)
    }
  }
  None
}

///|
/// The relation that a precomposed negation was built from, so a missing
/// precomposed glyph can fall back to base + slash instead of HTML compositing.
fn not_base(ch : Char) -> Char? {
  for pair in not_remap {
    if pair.1 == ch {
      return Some(pair.0)
    }
  }
  None
}

///|
/// A standalone `\not` is MathJax's zero-width solidus relation.
fn not_alone_box() -> Box raise RenderError {
  let slash = glyph('\u{29F8}', "normal")
  { w: 0, h: slash.h, d: slash.d, svg: placed(slash, 0, 0), }
}

///|
fn not_overlay_char(
  ch : Char,
  mode : @katex.Mode,
  ctx : Context,
) -> Box raise RenderError {
  let variant = token_variant(mode, ctx)
  let inner = math_char_box(ch, variant)
  let mark = glyph('\u{0338}', math_char_variant(ch, variant))
  {
    w: inner.w,
    h: inner.h.max(mark.h),
    d: inner.d.max(mark.d),
    svg: placed(inner, 0, 0) + placed(mark, inner.w, 0),
  }
}

///|
fn not_char_box(
  ch : Char,
  mode : @katex.Mode,
  ctx : Context,
) -> Box raise RenderError {
  match not_negated(ch) {
    Some(negated) => {
      let box : Box? = Some(math_char_box(negated, token_variant(mode, ctx))) catch {
        _ => None
      }
      match box {
        Some(box) => box
        None => not_overlay_char(ch, mode, ctx)
      }
    }
    None => not_overlay_char(ch, mode, ctx)
  }
}

///|
/// Fallback for an operand that is not a plain symbol, such as `\not\frac`:
/// draw it normally and overlay NewCM's combining slash at its end, as MathJax
/// does for unknown NotItem operands.
fn not_overlay_box(
  target : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  let inner = render_node(target, ctx)
  let mark = glyph('\u{0338}', "normal")
  {
    w: inner.w,
    h: inner.h.max(mark.h),
    d: inner.d.max(mark.d),
    svg: placed(inner, 0, 0) + placed(mark, inner.w, 0),
  }
}

///|
/// `\not` negates the following relation. Precomposed NewCM outlines are
/// preferred; everything else gets the combining-slash overlay.
fn not_negated_box(
  target : @katex.ParseNode,
  ctx : Context,
) -> Box raise RenderError {
  match semantic_symbol_char([target]) {
    Some((ch, mode)) => not_char_box(ch, mode, ctx)
    None => not_overlay_box(target, ctx)
  }
}

///|
/// True when the MathML alternative is a single symbol and should be used
/// instead of KaTeX's private-use visual HTML.
fn uses_semantic_mathml(mathml : Array[@katex.ParseNode]) -> Bool {
  if is_not_mathml(mathml) {
    false
  } else {
    match mathml {
      [single] => node_symbol_text(single) is Some(_)
      _ => false
    }
  }
}

///|
/// HtmlMathML carries KaTeX's visual HTML and its semantic MathML alternative.
/// Use the alternative when it is a single symbol, which keeps precomposed
/// Unicode (≠, ∉, ı) instead of KaTeX's private-use font encoding; retain the
/// visual form for logos such as \TeX. When NewCM lacks a precomposed negated
/// relation, negate its base relation instead of falling back to HTML.
fn html_mathml_box(
  html : Array[@katex.ParseNode],
  mathml : Array[@katex.ParseNode],
  ctx : Context,
) -> Box raise RenderError {
  if uses_semantic_mathml(mathml) {
    let rendered : Box? = Some(expression(mathml, ctx)) catch { _ => None }
    match rendered {
      Some(box) => box
      None => {
        let base = semantic_symbol_char(mathml) catch { _ => None }
        match base {
          Some((ch, mode)) =>
            match not_base(ch) {
              Some(base) => not_char_box(base, mode, ctx)
              None => expression(html, ctx)
            }
          None => expression(html, ctx)
        }
      }
    }
  } else {
    expression(html, ctx)
  }
}
