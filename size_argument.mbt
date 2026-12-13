///|
fn is_ascii_digit_code_unit(code : UInt16) -> Bool {
  code >= '0' && code <= '9'
}

///|
priv enum SizePrefix {
  Incomplete
  Complete
  Invalid
}

///|
fn size_scan_candidate(text : String) -> SizePrefix {
  // Mirrors KaTeX's anchored regex for every intermediate token prefix.
  let len = text.length()
  let mut index = 0
  if index < len && (text[index] == '+' || text[index] == '-') {
    index = index + 1
  }
  index = text[index:].trim_start(chars=" ").start_offset()
  guard index < len else { Incomplete }
  if is_ascii_digit_code_unit(text[index]) {
    while index < len && is_ascii_digit_code_unit(text[index]) {
      index = index + 1
    }
    if index < len && text[index] == '.' {
      index = index + 1
      while index < len && is_ascii_digit_code_unit(text[index]) {
        index = index + 1
      }
    }
  } else if text[index] == '.' {
    index = index + 1
    while index < len && is_ascii_digit_code_unit(text[index]) {
      index = index + 1
    }
  } else {
    return Invalid
  }
  index = text[index:].trim_start(chars=" ").start_offset()
  let unit_start = index
  while index < len && text[index] >= 'a' && text[index] <= 'z' {
    index = index + 1
  }
  let letters = index - unit_start
  guard letters <= 2 && text[index:].trim_start(chars=" ").is_empty() else {
    Invalid
  }
  if letters == 2 {
    Complete
  } else {
    Incomplete
  }
}

///|
fn Parser::parse_size_regex_group(self : Parser) -> Token raise ParseFailure {
  let first_token = self.peek()
  let mut text = ""
  for ;; {
    let token = self.peek()
    let candidate = text + token.text
    match size_scan_candidate(candidate) {
      Invalid =>
        raise InvalidArgument(
          message="Invalid size: '\{if text.is_empty() { token.text } else { text }}'",
          loc=first_token.loc,
        )
      Incomplete => {
        self.consume()
        text = candidate
      }
      Complete => {
        // The next argument may be raw; do not expand its first token.
        self.consume()
        break first_token.range(token, candidate)
      }
    }
  }
}

///|
fn parse_decimal(text : String) -> Double raise ParseFailure {
  @string.from_str(text) catch {
    _ =>
      raise InternalInvariant(
        message="Validated size number failed Double conversion: \{text}",
      )
  }
}

///|
fn parse_size_measurement(text : String) -> Measurement? raise ParseFailure {
  // KaTeX's final measurement regex is intentionally unanchored.
  let len = text.length()
  for start in 0..<len {
    let mut index = start
    let number_builder = StringBuilder()
    if text[index] == '+' || text[index] == '-' {
      number_builder.write_string(
        text.unsafe_substring(start=index, end=index + 1),
      )
      index = index + 1
      index = text[index:].trim_start(chars=" ").start_offset()
    }
    let number_start = index
    while index < len && is_ascii_digit_code_unit(text[index]) {
      number_builder.write_string(
        text.unsafe_substring(start=index, end=index + 1),
      )
      index = index + 1
    }
    let digits_before_dot = index - number_start
    let mut digits_after_dot = 0
    if index < len && text[index] == '.' {
      number_builder.write_string(".")
      index = index + 1
      let fraction_start = index
      while index < len && is_ascii_digit_code_unit(text[index]) {
        number_builder.write_string(
          text.unsafe_substring(start=index, end=index + 1),
        )
        index = index + 1
      }
      digits_after_dot = index - fraction_start
    }
    guard digits_before_dot > 0 || digits_after_dot > 0 else { continue }
    index = text[index:].trim_start(chars=" ").start_offset()
    guard index + 2 <= len else { continue }
    let first = text[index]
    let second = text[index + 1]
    guard first >= 'a' && first <= 'z' && second >= 'a' && second <= 'z' else {
      continue
    }
    let unit = text.unsafe_substring(start=index, end=index + 2)
    return Some({ number: parse_decimal(number_builder.to_string()), unit, })
  }
  None
}

///|
fn valid_size_unit(unit : String) -> Bool {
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
    | "mu" => true
    _ => false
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
  match parsed {
    None => None
    Some(token) => {
      let mut text = token.text
      let is_blank = !optional && text.is_empty()
      if is_blank {
        text = "0pt"
      }
      guard parse_size_measurement(text) is Some(value) else {
        raise InvalidArgument(message="Invalid size: '\{text}'", loc=token.loc)
      }
      guard valid_size_unit(value.unit) else {
        raise InvalidArgument(
          message="Invalid unit: '\{value.unit}'",
          loc=token.loc,
        )
      }
      Some(Size(mode=self.mode, value~, is_blank~))
    }
  }
}
