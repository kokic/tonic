///|
fn tikz_assignment(
  tokens : Array[Token],
) -> (String, String?) raise ParseFailure {
  let text = tikz_text(tokens)
  guard text.split_once("=") is Some((key, raw)) else { return (text, None) }
  let key = key.trim(chars=" ").to_owned()
  let value = match raw.trim(chars=" ") {
    ['{', .. inner, '}'] => inner.trim(chars=" ")
    value => value
  }
  guard !key.is_empty() && !value.is_empty() else {
    raise InvalidArgument(
      message="Invalid tikzcd option: '\{text}'",
      loc=token_location(tokens.get(0)),
    )
  }
  (key, Some(value.to_owned()))
}

///|
fn tikz_length(
  value : String,
  loc : SourceLocation?,
  shift_scale~ : Bool = false,
) -> Measurement raise ParseFailure {
  // The general KaTeX size parser accepts a dimension embedded in other
  // text. A TikZ dimension must consume the entire value, including units.
  let (digits, unit) = lexmatch value[:] {
    re"^" +
    (SIZE_NUMBER as number) +
    re" *" +
    (re"(pt|mm|cm|in|bp|pc|dd|cc|nd|nc|sp|px|ex|em|mu)?" as unit) +
    re"$" => (number, unit)
    _ =>
      raise InvalidArgument(message="Invalid tikzcd length: '\{value}'", loc~)
  }
  let digits = match digits {
    ['+' | '-', ' ', .. rest] => digits[:1] + rest.trim_start(chars=" ")
    _ => digits
  }
  let number = tikz_number(digits.to_owned(), loc)
  if !unit.is_empty() {
    { number, unit: unit.to_owned(), }
  } else if shift_scale {
    { number: number * 0.56, unit: "ex", }
  } else if number == 0.0 {
    { number, unit: "pt", }
  } else {
    raise InvalidArgument(
      message="Missing unit in tikzcd length: '\{value}'",
      loc~,
    )
  }
}

///|
fn tikz_add_shift(
  previous : Measurement?,
  delta : Measurement,
  loc : SourceLocation?,
) -> Measurement? raise ParseFailure {
  guard delta.number != 0 else { return previous }
  guard previous is Some(offset) else { return Some(delta) }
  guard offset.unit == delta.unit else {
    raise InvalidArgument(
      message="Unsupported tikzcd shift combining '\{offset.unit}' and '\{delta.unit}' on the same axis",
      loc~,
    )
  }
  let number = offset.number + delta.number
  if number == 0 {
    None
  } else {
    Some({ ..offset, number, })
  }
}

///|
fn tikz_separation(
  value : String,
  loc : SourceLocation?,
) -> (Measurement, Measurement) raise ParseFailure {
  let (row, column) = match value {
    "tiny" => (0.45, 0.6)
    "small" => (0.9, 1.2)
    "scriptsize" => (1.35, 1.8)
    "normal" => (1.8, 2.4)
    "large" => (2.7, 3.6)
    "huge" => (3.6, 4.8)
    _ => {
      let size = tikz_length(value, loc)
      return (size, size)
    }
  }
  ({ number: row, unit: "em", }, { number: column, unit: "em", })
}

///|
fn tikz_options(
  tokens : Array[Token],
) -> (TikzOptions, String) raise ParseFailure {
  let initial : TikzOptions = {
    row_sep: None,
    column_sep: None,
    cramped: false,
  }
  tikz_split(tokens).fold(init=(initial, "&"), (state, item) => {
    guard item is [first, ..] else { return state }
    let (options, amp) = state
    let loc = first.loc
    match tikz_assignment(item) {
      ("cramped", None) => ({ ..options, cramped: true, }, amp)
      ("row sep" | "column sep" | "sep" as key, Some(value)) => {
        let (row, column) = tikz_separation(value, loc)
        let next = match key {
          "row sep" => { ..options, row_sep: Some(row), }
          "column sep" => { ..options, column_sep: Some(column), }
          _ => { ..options, row_sep: Some(row), column_sep: Some(column), }
        }
        (next, amp)
      }
      ("ampersand replacement", Some(value)) =>
        lexmatch value[:] {
          re"^\\([a-zA-Z@]+|[^a-zA-Z@\\ ])$" => (options, value)
          _ =>
            raise InvalidArgument(
              message="Expected a tikzcd cell separator command",
              loc~,
            )
        }
      ("math mode", None | Some("true")) => state
      (key, _) =>
        raise InvalidArgument(
          message="Unsupported tikzcd option: '\{key}'",
          loc~,
        )
    }
  })
}
