///|
fn tikz_trim_tokens(tokens : ArrayView[Token]) -> ArrayView[Token] {
  for rest = tokens {
    match rest {
      [{ text: " ", .. }, .. tail] => continue tail
      [.. head, { text: " ", .. }] => continue head
      _ => break rest
    }
  }
}

///|
/// A quote delimits a label only outside TeX groups. In particular, a
/// literal quote in a \text argument must not expose later commas.
fn tikz_split(tokens : Array[Token]) -> Array[Array[Token]] raise ParseFailure {
  let items : Array[Array[Token]] = []
  fn emit(start : Int32, end : Int32) -> Unit {
    let item = tikz_trim_tokens(tokens[start:end])
    if !item.is_empty() {
      items.push(item.to_owned())
    }
  }
  for i = 0, start = 0, depth = 0, quote = (None : Token?) {
    guard tokens.get(i) is Some(token) else {
      guard depth == 0 else {
        raise InvalidArgument(
          message="Unclosed group in tikzcd options",
          loc=token_location(tokens.get(start)),
        )
      }
      if quote is Some(open) {
        raise InvalidArgument(message="Unclosed tikzcd label", loc=open.loc)
      }
      emit(start, i)
      break items
    }
    match token.text {
      "{" => continue i + 1, start, depth + 1, quote
      "}" if depth == 0 =>
        raise InvalidArgument(
          message="Extra } in tikzcd options",
          loc=token.loc,
        )
      "}" => continue i + 1, start, depth - 1, quote
      "\"" if depth == 0 => {
        let next = if quote is None { Some(token) } else { None }
        continue i + 1, start, depth, next
      }
      "," if depth == 0 && quote is None => {
        emit(start, i)
        continue i + 1, i + 1, 0, None
      }
      _ => continue i + 1, start, depth, quote
    }
  }
}

///|
fn tikz_text(tokens : Array[Token]) -> String {
  let text = StringBuilder()
  for token in tokens {
    text.write_string(token.text)
  }
  text.to_string().trim().to_owned()
}

///|
fn tikz_number(
  value : String,
  loc : SourceLocation?,
) -> Double raise ParseFailure {
  let number = @string.parse_double(value) catch {
    _ => raise InvalidArgument(message="Invalid tikzcd number: \{value}", loc~)
  }
  guard number.is_finite() && number.abs() < 16384.0 else {
    raise InvalidArgument(message="Out-of-range tikzcd number: \{value}", loc~)
  }
  number
}

///|
fn tikz_position(key : String) -> Double? {
  match key {
    "at start" => Some(0.0)
    "very near start" => Some(0.125)
    "near start" => Some(0.25)
    "midway" => Some(0.5)
    "near end" => Some(0.75)
    "very near end" => Some(0.875)
    "at end" => Some(1.0)
    _ => None
  }
}

///|
fn tikz_color(
  value : String,
  loc : SourceLocation?,
) -> String raise ParseFailure {
  guard tikz_color_value(value) is Some(color) else {
    raise InvalidArgument(message="Unsupported tikzcd color: \{value}", loc~)
  }
  color
}

///|
fn tikz_color_value(value : String) -> String? {
  let value = value.to_lower()
  let color = match value {
    // These xcolor defaults differ from the CSS colors of the same name.
    "brown" => "#bf8040"
    "darkgray" => "#404040"
    "green" => "#00ff00"
    "lightgray" => "#bfbfbf"
    "lime" => "#bfff00"
    "orange" => "#ff8000"
    "pink" => "#ffbfbf"
    "purple" => "#bf0040"
    "violet" => "#800080"
    "black"
    | "white"
    | "gray"
    | "grey"
    | "red"
    | "blue"
    | "cyan"
    | "magenta"
    | "yellow"
    | "olive"
    | "teal"
    | "aqua"
    | "fuchsia"
    | "gold"
    | "silver"
    | "maroon"
    | "navy"
    | "indigo"
    | "turquoise"
    | "crimson"
    | "coral"
    | "darkred"
    | "darkgreen"
    | "darkblue"
    | "lightblue"
    | "lightgreen" => value
    ['#', .. digits] if digits.length() == 6 &&
      digits.all(Char::is_ascii_hexdigit) => value
    _ => return None
  }
  Some(color)
}
