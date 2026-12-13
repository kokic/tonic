///|
fn unescape_url(text : String) -> String {
  let builder = StringBuilder()
  for rest = text[:] {
    guard rest.split_once("\\") is Some((prefix, tail)) else {
      builder.write_view(rest)
      break builder.to_string()
    }
    builder.write_view(prefix)
    if !(tail is ['#' | '$' | '%' | '&' | '~' | '_' | '^' | '{' | '}', ..]) {
      builder.write_char('\\')
    }
    continue tail
  }
}

///|
fn Parser::parse_url_group(
  self : Parser,
  optional : Bool,
) -> ParseNode? raise ParseFailure {
  self.gullet.lexer.set_catcode("%", 13)
  self.gullet.lexer.set_catcode("~", 12)
  defer {
    self.gullet.lexer.set_catcode("%", 14)
    self.gullet.lexer.set_catcode("~", 13)
  }
  self
  .parse_string_group(optional)
  .map(token => Url(mode=self.mode, url=unescape_url(token.text)))
}
