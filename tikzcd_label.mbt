///|
fn tikz_pos(value : String, loc : SourceLocation?) -> Double raise ParseFailure {
  let pos = tikz_number(value, loc)
  guard pos >= 0.0 && pos <= 1.0 else {
    raise InvalidArgument(
      message="tikzcd label position must be between 0 and 1",
      loc~,
    )
  }
  pos
}

///|
/// Keep malformed macro arguments inside the quotes. The closing group
/// and EOF both carry the closing quote's location.
fn tikz_label_body(
  parser : Parser,
  tokens : Array[Token],
  close : Token,
) -> Array[ParseNode] raise ParseFailure {
  let gullet = {
    ..parser.gullet,
    stack: [
      Token::make("EOF", loc?=close.loc),
      Token::make("}", loc?=close.loc),
    ],
    lexer: { ..parser.gullet.lexer, input: "", offset: 0, },
  }
  gullet.push_tokens(tokens)
  gullet.begin_group()
  defer {
    parser.gullet.expansion_count = gullet.expansion_count
    gullet.end_group()
  }
  let nested = { ..parser, gullet, next_token: None, tikz_context: Label, }
  let body = nested.parse_expression(break_on_token_text="}")
  nested.expect("}")
  nested.expect("EOF")
  body
}

///|
fn tikz_label(
  parser : Parser,
  body : Array[Token],
  close : Token,
  options : ArrayView[Token],
  defaults : TikzArrowOptions,
) -> (String?, TikzLabel) raise ParseFailure {
  let (swap, options) = match tikz_trim_tokens(options) {
    [{ text: "'", .. }, .. tail] => (!defaults.swap, tikz_trim_tokens(tail))
    [.. head, { text: "'", .. }] => (!defaults.swap, tikz_trim_tokens(head))
    rest => (defaults.swap, rest)
  }
  let side = match defaults.side {
    Some(side) => side
    None if defaults.style.phantom => Center
    None => if swap { Right } else { Left }
  }
  let options = match options {
    [{ text: "{", .. }, .. inner, { text: "}", .. }] => inner
    _ => options
  }
  let label : TikzLabel = {
    body: tikz_label_body(parser, body, close),
    side,
    pos: defaults.pos.unwrap_or(0.5),
    color: None,
    draw: None,
    inner_sep: None,
    xshift: None,
    yshift: None,
  }
  tikz_split(options.to_owned()).fold(init=(None, label), tikz_label_option)
}

///|
fn tikz_label_option(
  state : (String?, TikzLabel),
  option : Array[Token],
) -> (String?, TikzLabel) raise ParseFailure {
  let (name, label) = state
  let loc = token_location(option.get(0))
  let updated = match tikz_assignment(option) {
    ("name", Some(value)) => return (Some(value), label)
    ("'" | "swap", None) => {
      let side = match label.side {
        Left => TikzSide::Right
        Right => TikzSide::Left
        side => side
      }
      { ..label, side, }
    }
    ("above", None) | ("anchor", Some("south")) => { ..label, side: Above, }
    ("below", None) | ("anchor", Some("north")) => { ..label, side: Below, }
    ("left", None) | ("anchor", Some("east")) => { ..label, side: West, }
    ("right", None) | ("anchor", Some("west")) => { ..label, side: East, }
    ("description", None) => { ..label, side: Description, }
    ("marking", None) => { ..label, side: Marking, }
    ("anchor", Some("center")) => { ..label, side: Center, }
    ("coordinate", None) if label.body.is_empty() => { ..label, side: Center, }
    ("pos", Some(value)) => { ..label, pos: tikz_pos(value, loc), }
    ("inner sep", Some(value)) => {
      let size = tikz_length(value, loc)
      guard size.number >= 0 else {
        raise InvalidArgument(message="Negative tikzcd label padding", loc~)
      }
      { ..label, inner_sep: Some(size), }
    }
    ("xshift", Some(value)) =>
      {
        ..label,
        xshift: tikz_add_shift(label.xshift, tikz_length(value, loc), loc),
      }
    ("yshift", Some(value)) =>
      {
        ..label,
        yshift: tikz_add_shift(label.yshift, tikz_length(value, loc), loc),
      }
    ("color" | "text", Some(value)) =>
      { ..label, color: Some(tikz_color(value, loc)), }
    ("draw", None) => { ..label, draw: Some("currentColor"), }
    ("draw", Some("none")) => { ..label, draw: None, }
    ("draw", Some(value)) => { ..label, draw: Some(tikz_color(value, loc)), }
    (key, None) if tikz_position(key) is Some(pos) => { ..label, pos, }
    (key, None) if tikz_color_value(key) is Some(color) =>
      { ..label, color: Some(color), }
    (key, _) =>
      raise InvalidArgument(
        message="Unsupported tikzcd label option: \{key}",
        loc~,
      )
  }
  (name, updated)
}
