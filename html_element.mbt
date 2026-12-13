///|
#derive(Debug, ToJson, Eq)
pub(all) enum HtmlTag {
  Span
  Mark
}

///|
pub fn HtmlTag::parse(name : String) -> HtmlTag raise ParseFailure {
  match name.to_lower() {
    "span" => Span
    "mark" => Mark
    _ =>
      raise InvalidArgument(message="Unsupported HTML tag: \{name}", loc=None)
  }
}

///|
pub fn HtmlTag::name(self : HtmlTag) -> String {
  match self {
    Span => "span"
    Mark => "mark"
  }
}

///|
#derive(Debug, Eq)
struct HtmlAttributes(Map[String, String])

///|
pub impl ToJson for HtmlAttributes with fn to_json(self) {
  self.0 |> Json()
}

///|
fn html_attribute_name(key : String) -> String raise ParseFailure {
  let name = key.to_lower()
  match name {
    "class" | "id" | "style" | "title" | "role" | "lang" | "dir" => name
    _ if (name.has_prefix("data-") || name.has_prefix("aria-")) &&
      name.length() > 5 &&
      name[5:].all(c => {
        if c.is_ascii() {
          c.is_ascii_alphabetic() ||
          c.is_ascii_digit() ||
          c == '-' ||
          c == '_' ||
          c == '.' ||
          c == ':'
        } else {
          !c.is_control() && !c.is_whitespace()
        }
      }) => name
    _ =>
      raise InvalidArgument(
        message="Unsupported HTML attribute: \{key}",
        loc=None,
      )
  }
}

///|
/// Keep a private snapshot: mutating the input map after construction must
/// never introduce an unparsed attribute name into the HTML serializer.
pub fn HtmlAttributes::parse(
  attributes : Map[String, String],
) -> HtmlAttributes raise ParseFailure {
  let parsed : Map[String, String] = Map([])
  for key, value in attributes {
    parsed[html_attribute_name(key)] = value
  }
  HtmlAttributes(parsed)
}

///|
pub fn HtmlAttributes::get(self : HtmlAttributes, name : String) -> String? {
  self.0.get(name.to_lower())
}

///|
pub fn HtmlAttributes::iter2(self : HtmlAttributes) -> Iter2[String, String] {
  self.0.iter2()
}

///|
/// Extension handlers are trusted code. In particular, `style` is CSS, not
/// sanitized text: apply your trust policy before passing user-supplied CSS.
pub fn Parser::html_element(
  self : Parser,
  tag : HtmlTag,
  body : Array[ParseNode],
  attributes~ : Map[String, String] = Map([]),
) -> ParseNode raise ParseFailure {
  Html(
    mode=self.mode,
    tag~,
    attributes=HtmlAttributes::parse(attributes),
    body~,
  )
}
