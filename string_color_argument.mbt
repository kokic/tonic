///|
fn Parser::parse_string_group(
  self : Parser,
  optional : Bool,
) -> Token? raise ParseFailure {
  guard self.raw().scan_argument(optional) is Some(arg) else { None }
  let builder = StringBuilder()
  for ;; {
    let token = self.next()
    guard token.text != "EOF" else {
      break Some({ ..arg, text: builder.to_string(), })
    }
    builder.write_string(token.text)
  }
}

///|
fn normalized_color(text : String) -> String? {
  match text {
    ['#', .. digits] if digits.length() is (3 | 4 | 6 | 8) &&
      digits.all(Char::is_ascii_hexdigit) => Some(text)
    _ if text.length() == 6 && text.all(Char::is_ascii_hexdigit) =>
      Some("#\{text}")
    _ if !text.is_empty() && text.all(Char::is_ascii_alphabetic) => Some(text)
    _ => None
  }
}

///|
fn Parser::parse_color_group(
  self : Parser,
  optional : Bool,
) -> ParseNode? raise ParseFailure {
  self
  .parse_string_group(optional)
  .map(token => {
    guard normalized_color(token.text) is Some(color) else {
      raise InvalidArgument(
        message="Invalid color: '\{token.text}'",
        loc=token.loc,
      )
    }
    ColorToken(mode=self.mode, color~)
  })
}
