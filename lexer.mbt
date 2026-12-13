///|
type LexerReporter = (String, String) -> Unit raise ParseFailure

///|
priv struct Lexer {
  input : String
  mut offset : Int32
  catcodes : Map[String, Int32]
  report_nonstrict : LexerReporter
}

///|
fn Lexer::make(
  input : String,
  report_nonstrict~ : LexerReporter = (_code, _message) => (),
) -> Lexer {
  { input, offset: 0, catcodes: { "%": 14, "~": 13 }, report_nonstrict, }
}

///|
fn Lexer::set_catcode(self : Lexer, char : String, code : Int32) -> Unit {
  self.catcodes[char] = code
}

///|
fn Lexer::catcode(self : Lexer, char : String) -> Int32? {
  self.catcodes.get(char)
}

///|
fn is_ascii_alphabetic(c : UInt16) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn is_combining_diacritical_mark(c : UInt16) -> Bool {
  c >= 0x0300 && c <= 0x036f
}

///|
fn verb_end(input : StringView) -> Int32? {
  guard input.strip_prefix("\\verb") is Some(tail) && !tail.is_empty() else {
    return None
  }
  guard !is_ascii_alphabetic(tail[0]) else { return None }
  let argument = tail.strip_prefix("*").unwrap_or(tail)
  guard !argument.is_empty() else { return None }
  let delimiter = argument[0]
  for i in 1..<argument.length() {
    let c = argument[i]
    if c == delimiter {
      return Some(argument.start_offset() + i + 1)
    }
    if c is ('\n' | '\r' | 0x2028 | 0x2029) {
      return None
    }
  }
  None
}

///|
fn unexpected_character(input : String, offset : Int32) -> ParseFailure {
  let text = input.unsafe_substring(start=offset, end=offset + 1)
  UnexpectedCharacter(
    message="Unexpected character: '\{text}'",
    loc=Some(SourceLocation::make(input, start=offset, end=offset + 1)),
  )
}

///|
fn Lexer::match_token(self : Lexer) -> Token raise ParseFailure {
  let input = self.input
  let start = self.offset
  // A verb delimiter can leave the cursor inside a UTF-16 surrogate pair.
  // Reject that position instead of snapping it forward with a clamped slice.
  guard input.get_view(start~) is Some(remaining) else {
    raise unexpected_character(input, start)
  }
  // The closing verb delimiter depends on the input and needs a manual scan.
  let (text, end) = if verb_end(remaining) is Some(end) {
    (input.unsafe_substring(start~, end~), end)
  } else {
    // Preserve KaTeX's ordered alternatives, all anchored at the current offset.
    lexmatch remaining {
      (re"^[ \r\n\t]+", after=rest) => (" ", rest.start_offset())
      (re"^\\(\n|[ \r\t]+\n?)[ \r\t]*", after=rest) =>
        ("\\ ", rest.start_offset())
      (
        re"^[\u{0021}-\u{005b}\u{005d}-\u{2027}\u{202a}-\u{d7ff}\u{f900}-\u{10ffff}][\u{0300}-\u{036f}]*" as text,
        after=rest,
      ) => (text.to_owned(), rest.start_offset())
      ((re"^\\[a-zA-Z@]+" as text) + re"[ \r\n\t]*", after=rest) =>
        (text.to_owned(), rest.start_offset())
      (re"^\\[\u{0000}-\u{d7ff}\u{e000}-\u{ffff}]" as text, after=rest) =>
        (text.to_owned(), rest.start_offset())
      _ => raise unexpected_character(input, start)
    }
  }
  self.offset = end
  Token::make(text, loc=SourceLocation::make(input, start~, end~))
}

///|
fn Lexer::lex(self : Lexer) -> Token raise ParseFailure {
  for ;; {
    if self.offset == self.input.length() {
      break Token::eof(self.input, self.offset)
    }
    let token = self.match_token()
    guard self.catcodes.get(token.text) == Some(14) else { break token }
    match self.input[self.offset:].split_once("\n") {
      Some((_, rest)) => self.offset = rest.start_offset()
      None => {
        self.offset = self.input.length()
        (self.report_nonstrict)(
          "commentAtEnd", "% comment has no terminating newline; LaTeX would fail because of commenting the end of math mode (e.g. $)",
        )
      }
    }
  }
}
