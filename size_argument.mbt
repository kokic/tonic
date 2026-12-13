///|
priv enum SizePrefix {
  Start
  BeforeNumber
  Integer
  Fraction
  BeforeUnit
  FirstLetter
  AfterLetter
  Complete
}

///|
fn Parser::parse_size_regex_group(self : Parser) -> Token raise ParseFailure {
  let first_token = self.peek()
  let text = StringBuilder()
  let mut prefix = SizePrefix::Start
  for ;; {
    let token = self.peek()
    // A prefix may have a decimal point but no digits yet. Only commit whole
    // tokens, so an invalid continuation is excluded from the diagnostic.
    for c in token.text {
      prefix = match (prefix, c) {
        (Start, '+' | '-') | (Start | BeforeNumber, ' ') => BeforeNumber
        (Start | BeforeNumber | Integer, '0'..<='9') => Integer
        (Start | BeforeNumber | Integer, '.') | (Fraction, '0'..<='9') =>
          Fraction
        (Integer | Fraction | BeforeUnit, ' ') => BeforeUnit
        (Integer | Fraction | BeforeUnit, 'a'..<='z') => FirstLetter
        (FirstLetter | AfterLetter, ' ') => AfterLetter
        (FirstLetter, 'a'..<='z') | (Complete, ' ') => Complete
        _ => {
          let invalid = if text.is_empty() {
            token.text
          } else {
            text.to_string()
          }
          raise InvalidArgument(
            message="Invalid size: '\{invalid}'",
            loc=first_token.loc,
          )
        }
      }
    }
    self.consume()
    text.write_string(token.text)
    // The next argument may be raw; do not expand its first token.
    if prefix is Complete {
      break first_token.range(token, text.to_string())
    }
  }
}

///|
const SIZE_NUMBER = re"([+\-] *)?([0-9]+(\.[0-9]*)?|\.[0-9]+)"

///|
priv enum ParsedSize {
  Measured(Measurement)
  InvalidUnit(StringView)
  InvalidSize
}

///|
fn parse_size_measurement(
  text : StringView,
  bare_unit? : StringView,
) -> ParsedSize raise ParseFailure {
  // KaTeX searches for a measurement anywhere, but a bare number must fill
  // the entire graphics option.
  let (digits, unit) = lexmatch text {
    (
      (SIZE_NUMBER as digits) +
      re" *" +
      (re"[a-z]{2}" as unit),
      before=_,
      after=_,
    ) => (digits, unit)
    re"^" + SIZE_NUMBER + re"$" => {
      guard bare_unit is Some(unit) else { return InvalidSize }
      (text, unit)
    }
    _ => return InvalidSize
  }
  let digits = match digits {
    ['+' | '-', ' ', .. rest] => digits[:1] + rest.trim_start(chars=" ")
    _ => digits
  }
  let number = @string.parse_double(digits) catch {
    _ =>
      raise InternalInvariant(
        message="Validated size number failed Double conversion: \{digits}",
      )
  }
  match unit {
    "pt"
    | "mm"
    | "cm"
    | "in"
    | "bp"
    | "pc"
    | "dd"
    | "cc"
    | "nd"
    | "nc"
    | "sp"
    | "px"
    | "ex"
    | "em"
    | "mu" => Measured({ number, unit: unit.to_owned(), })
    _ => InvalidUnit(unit)
  }
}

///|
pub fn Parser::parse_optional_size(
  self : Parser,
) -> Measurement? raise ParseFailure {
  guard self.peek_raw().text == "[" else { return None }
  match self.parse_size_group(true) {
    Some(Size(value~, ..)) => Some(value)
    _ => raise InternalInvariant(message="Expected optional size")
  }
}

///|
fn Parser::parse_size_group(
  self : Parser,
  optional : Bool,
) -> ParseNode? raise ParseFailure {
  self.consume_spaces_raw()
  let parsed = if !optional && self.peek_raw().text != "{" {
    Some(self.parse_size_regex_group())
  } else {
    self.parse_string_group(optional)
  }
  guard parsed is Some(token) else { return None }
  let is_blank = !optional && token.text.is_empty()
  let value = if is_blank {
    { number: 0.0, unit: "pt", }
  } else {
    match parse_size_measurement(token.text) {
      Measured(value) => value
      InvalidUnit(unit) =>
        raise InvalidArgument(message="Invalid unit: '\{unit}'", loc=token.loc)
      InvalidSize =>
        raise InvalidArgument(
          message="Invalid size: '\{token.text}'",
          loc=token.loc,
        )
    }
  }
  Some(Size(mode=self.mode, value~, is_blank~))
}
