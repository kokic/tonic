///|
/// A private MathML tree centralizes XML escaping and preserves attribute order.
priv enum MathMlNode {
  Element(String, Array[(String, String)], Array[MathMlNode])
  Text(String)
}

///|
fn element(
  name : String,
  children~ : Array[MathMlNode] = [],
  attributes~ : Array[(String, String)] = [],
) -> MathMlNode {
  Element(name, attributes, children)
}

///|
fn text_node(value : String) -> MathMlNode {
  Text(value)
}

///|
fn MathMlNode::with_attribute(
  self : MathMlNode,
  key : String,
  value : String,
) -> MathMlNode {
  match self {
    Element(name, attributes, children) =>
      Element(name, attributes + [(key, value)], children)
    Text(_) => self
  }
}

///|
fn MathMlNode::to_markup(self : MathMlNode) -> String {
  let out = StringBuilder()
  fn write(node : MathMlNode) -> Unit {
    match node {
      Text(value) => out.write_string(escape_xml(value))
      Element(name, attributes, children) => {
        out.write_string("<\{name}")
        for (key, value) in attributes {
          out.write_string(" \{key}=\"\{escape_xml(value)}\"")
        }
        out.write_char('>')
        children.each(write)
        out.write_string("</\{name}>")
      }
    }
  }
  write(self)
  out.to_string()
}

///|
fn MathMlNode::text_content(self : MathMlNode) -> String {
  match self {
    Text(value) => value
    Element(_, _, children) =>
      children.map(child => child.text_content()).join("")
  }
}

///|
fn escape_xml(value : String) -> String {
  value
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#x27;")
}

///|
fn make_row(nodes : Array[MathMlNode]) -> MathMlNode {
  match nodes {
    [node] => node
    _ => element("mrow", children=nodes)
  }
}

///|
fn MathMlNode::is_empty(node : MathMlNode) -> Bool {
  match node {
    Text(value) => value.is_empty()
    Element(_, _, children) => children.all(MathMlNode::is_empty)
  }
}

///|
fn combine_expression(nodes : Array[MathMlNode]) -> Array[MathMlNode] {
  let result : Array[MathMlNode] = []
  for node in nodes {
    match (result, node) {
      (
        [.., Element("mn" | "mtext" as kind, attrs, left)],
        Element(name, other, right),
      ) if kind == name && attrs == other =>
        result[result.length() - 1] = Element(kind, attrs, left + right)
      // \not: overlay the combining long solidus (U+0338) onto the following
      // symbol, mirroring KaTeX buildMathML.
      (
        [.., Element("mi", _, [Text("\u0338")])],
        Element(
          "mi"
          | "mo"
          | "mn" as kind,
          right_attrs,
          [Text(right_text), .. rest],
        ),
      ) if !right_text.is_empty() =>
        result[result.length() - 1] = Element(
          kind,
          right_attrs,
          [Text(overlay_not(right_text)), ..rest],
        )
      _ => result.push(node)
    }
  }
  result
}

///|
fn overlay_not(text : String) -> String {
  "\{text.unsafe_substring(start=0, end=1)}\u0338\{text.unsafe_substring(start=1, end=text.length())}"
}
