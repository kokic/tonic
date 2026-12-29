///|
priv enum MiddleLayout {
  Delimiter(String, Options)
  Group
  Scripts((HtmlNode) -> HtmlNode)
}

///|
priv struct HtmlNode {
  kind : String
  mut classes : Array[String]
  children : Array[HtmlNode]
  mut text : String
  mut height : Double
  mut depth : Double
  mut max_font_size : Double
  mut italic : Double
  mut skew : Double
  mut width : Double
  style : Array[(String, String)]
  attributes : Array[(String, String)]
  html_attributes : @katex.HtmlAttributes?
  mut sizing : (Options, Options)?
  mut middle : MiddleLayout?
}

///|
fn html_node(
  kind : String,
  classes~ : Array[String] = [],
  children~ : Array[HtmlNode] = [],
  text~ : String = "",
) -> HtmlNode {
  {
    kind,
    classes,
    children,
    text,
    height: 0.0,
    depth: 0.0,
    max_font_size: 0.0,
    italic: 0.0,
    skew: 0.0,
    width: 0.0,
    style: [],
    attributes: [],
    html_attributes: None,
    sizing: None,
    middle: None,
  }
}

///|
fn set_pair(
  entries : Array[(String, String)],
  key : String,
  value : String,
) -> Unit {
  match entries.search_by(pair => pair.0 == key) {
    Some(i) => entries[i] = (key, value)
    None => entries.push((key, value))
  }
}

///|
fn HtmlNode::set_style(self : HtmlNode, key : String, value : String) -> Unit {
  set_pair(self.style, key, value)
}

///|
fn HtmlNode::set_attribute(
  self : HtmlNode,
  key : String,
  value : String,
) -> Unit {
  set_pair(self.attributes, key, value)
}

///|
fn HtmlNode::has_class(self : HtmlNode, value : String) -> Bool {
  self.classes.contains(value)
}

///|
fn HtmlNode::is_transparent(self : HtmlNode) -> Bool {
  self.kind is ("fragment" | "a") || self.html_attributes is Some(_)
}

///|
/// A transparent wrapper inherits an atom class only if the whole body
/// represents one atom, not merely the last atom in a compound expression.
fn HtmlNode::single_atom(self : HtmlNode) -> HtmlNode? {
  let mut atom : HtmlNode? = None
  fn visit(node : HtmlNode) -> Bool {
    if node.is_transparent() {
      return node.children.all(visit)
    }
    if node.has_class("mspace") {
      return true
    }
    guard atom is None else { return false }
    atom = Some(node)
    true
  }
  guard visit(self) else { None }
  atom
}

///|
fn html_escape(text : String) -> String {
  let out = StringBuilder()
  for ch in text {
    match ch {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      '\'' => out.write_string("&#x27;")
      _ => out.write_char(ch)
    }
  }
  out.to_string()
}

///|
fn css_name(name : String) -> String {
  let out = StringBuilder()
  for ch in name {
    if ch.is_ascii_uppercase() {
      out.write_char('-')
    }
    out.write_char(ch.to_ascii_lowercase())
  }
  out.to_string()
}

///|
fn css_string(style : Array[(String, String)]) -> String {
  let out = StringBuilder()
  for (key, value) in style {
    out.write_string(css_name(key) + ":" + value + ";")
  }
  out.to_string()
}

///|
fn class_string(classes : Array[String]) -> String {
  classes.filter(c => c != "").join(" ")
}

///|
fn invalid_attribute_name(name : String) -> Bool {
  name.any(ch => {
    ch <= '\u{0020}' ||
    ch is ('"' | '\'' | '>' | '/' | '=' | '\u{00a0}' | '\u{1680}') ||
    (ch >= '\u{2000}' && ch <= '\u{200a}') ||
    ch
    is ('\u{2028}'
    | '\u{2029}'
    | '\u{202f}'
    | '\u{205f}'
    | '\u{3000}'
    | '\u{feff}')
  })
}

///|
fn HtmlNode::to_markup(self : HtmlNode) -> String {
  let out = StringBuilder()
  self.write_markup(out)
  out.to_string()
}

///|
fn HtmlNode::write_markup(self : HtmlNode, out : StringBuilder) -> Unit {
  fn attribute(key : String, value : String) -> Unit {
    out.write_string(" \{key}=\"\{html_escape(value)}\"")
  }
  if self.kind == "fragment" {
    for child in self.children {
      child.write_markup(out)
    }
    return
  }
  if self.kind == "path" {
    out.write_string("<path d=\"\{html_escape(self.text)}\"/>")
    return
  }
  let styles = css_string(self.style)
  if self.kind == "img" {
    let mut src = ""
    let mut alt = ""
    for (key, value) in self.attributes {
      if key == "src" {
        src = value
      } else if key == "alt" {
        alt = value
      }
    }
    out.write_string("<img")
    attribute("src", src)
    attribute("alt", alt)
    if styles != "" {
      attribute("style", styles)
    }
    out.write_string("'/>")
    return
  }
  let symbol = self.kind == "symbol"
  let styles = if symbol && self.italic > 0.0 {
    "margin-right:\{make_em(self.italic)};\{styles}"
  } else {
    styles
  }
  if symbol && self.classes.is_empty() && styles == "" {
    out.write_string(html_escape(self.text))
    return
  }
  let kind = if symbol { "span" } else { self.kind }
  out.write_string("<\{kind}")
  if kind == "svg" {
    out.write_string(" xmlns=\"http://www.w3.org/2000/svg\"")
  }
  // Keep user classes out of the atom and sizing classes used by layout.
  let attributes = if symbol { None } else { self.html_attributes }
  let classes = match attributes {
    Some(attrs) =>
      ["enclosing", attrs.get("class").unwrap_or(""), ..self.classes]
    None => self.classes
  }
  if !classes.is_empty() {
    attribute("class", class_string(classes))
  }
  let custom = attributes.bind(attrs => attrs.get("style"))
  if styles != "" || custom is Some(_) {
    attribute("style", styles + custom.unwrap_or(""))
  }
  if symbol {
    out.write_string(">\{html_escape(self.text)}</span>")
    return
  }
  if attributes is Some(attrs) {
    for key, value in attrs {
      if !(key is ("class" | "style")) {
        attribute(key, value)
      }
    }
  }
  for (key, value) in self.attributes {
    if kind is ("span" | "a") && invalid_attribute_name(key) {
      abort("Invalid attribute name '\{key}'")
    }
    attribute(key, value)
  }
  if kind == "line" {
    out.write_string("/>")
    return
  }
  out.write_char('>')
  if kind == "svg" {
    // Only the SVG renderer supplies pre-serialized children.
    out.write_string(self.text)
  }
  for child in self.children {
    child.write_markup(out)
  }
  out.write_string("</\{kind}>")
}

///|
fn size_from_children(node : HtmlNode) -> Unit {
  node.height = 0.0
  node.depth = 0.0
  node.max_font_size = 0.0
  for child in node.children {
    node.height = node.height.max(child.height)
    node.depth = node.depth.max(child.depth)
    node.max_font_size = node.max_font_size.max(child.max_font_size)
  }
}

///|
fn HtmlNode::apply_options(self : HtmlNode, options : Options) -> Unit {
  if options.style >= 4 {
    self.classes.push("mtight")
  }
  if options.get_color() is Some(color) {
    self.set_style("color", color)
  }
}

///|
fn make_span(
  classes : Array[String],
  children : Array[HtmlNode],
  options? : Options,
) -> HtmlNode {
  let node = html_node("span", classes~, children~)
  if options is Some(options) {
    node.apply_options(options)
  }
  size_from_children(node)
  node
}

///|
fn make_fragment(children : Array[HtmlNode]) -> HtmlNode {
  let node = html_node("fragment", children~)
  size_from_children(node)
  node
}

///|
fn make_svg(
  children : Array[HtmlNode],
  attributes : Array[(String, String)],
) -> HtmlNode {
  let node = html_node("svg", children~)
  for (key, value) in attributes {
    node.set_attribute(key, value)
  }
  node
}

///|
fn make_path(path : String) -> HtmlNode {
  html_node("path", text=path)
}

///|
fn make_svg_span(
  classes : Array[String],
  children : Array[HtmlNode],
  options : Options,
) -> HtmlNode {
  let node = make_span(classes, children, options~)
  node.height = 0.0
  node.depth = 0.0
  node.max_font_size = 0.0
  node
}
