///|
fn tikz_direction(value : String) -> TikzRef? {
  for i = 0, row = 0, col = 0 {
    guard i < value.length() else { break Some(Relative(row, col)) }
    match value[i] {
      'u' => continue i + 1, row - 1, col
      'd' => continue i + 1, row + 1, col
      'l' => continue i + 1, row, col - 1
      'r' => continue i + 1, row, col + 1
      _ => break None
    }
  }
}

///|
fn tikz_endpoint(
  value : String,
  loc : SourceLocation?,
) -> TikzRef raise ParseFailure {
  if tikz_direction(value) is Some(endpoint) {
    return endpoint
  }
  lexmatch value[:] {
    (re"^[0-9]+" as row) + re"-" + (re"[0-9]+$" as col) => {
      fn index(digits : StringView) -> Int32 raise ParseFailure {
        let n = @string.parse_int(digits, radix=10) catch { _ => 0 }
        guard n > 0 else {
          raise InvalidArgument(message="Invalid tikzcd cell: '\{value}'", loc~)
        }
        n - 1
      }
      Absolute(index(row), index(col))
    }
    _ => Named(value)
  }
}

///|
fn tikz_quoted_label(
  parser : Parser,
  item : Array[Token],
  defaults : TikzArrowOptions,
) -> (String?, TikzLabel) raise ParseFailure {
  for i = 1, depth = 0 {
    guard item.get(i) is Some(token) else {
      raise InvalidArgument(message="Unclosed tikzcd label", loc=item[0].loc)
    }
    match token.text {
      "{" => continue i + 1, depth + 1
      "}" => continue i + 1, depth - 1
      "\"" if depth == 0 =>
        break tikz_label(
          parser,
          item[1:i].to_owned(),
          token,
          item[i + 1:],
          defaults,
        )
      _ => continue i + 1, depth
    }
  }
}

///|
fn tikz_default_style() -> TikzArrowStyle {
  {
    start_tip: Plain,
    end_tip: Head,
    line: Solid,
    double_line: false,
    stroke: None,
    label_color: None,
    phantom: false,
    crossing_over: false,
    bend: 0.0,
    shift: None,
    xshift: None,
    yshift: None,
    shorten_start: None,
    shorten_end: None,
  }
}

///|
fn tikz_arrow_style(
  style : TikzArrowStyle,
  key : String,
  value : String?,
  loc : SourceLocation?,
) -> TikzArrowStyle raise ParseFailure {
  // Single-tip modifiers compose; named arrow shapes replace both tips.
  fn tips(start_tip : TikzTip, end_tip : TikzTip) -> TikzArrowStyle {
    { ..style, start_tip, end_tip, }
  }
  fn double(start_tip : TikzTip, end_tip : TikzTip) -> TikzArrowStyle {
    { ..style, start_tip, end_tip, double_line: true, }
  }
  match (key, value) {
    ("no head", None) => { ..style, end_tip: Plain, }
    ("no tail", None) => { ..style, start_tip: Plain, }
    ("to head", None) => { ..style, end_tip: Head, }
    ("maps to", None) => { ..style, start_tip: Bar, }
    ("hook" | "hook'", None) =>
      { ..style, start_tip: Hook(flipped=key == "hook'"), }
    ("harpoon" | "harpoon'", None) =>
      { ..style, end_tip: Harpoon(flipped=key == "harpoon'"), }
    ("tail", None) => { ..style, start_tip: Tail, }
    ("two heads", None) => { ..style, end_tip: TwoHeads, }
    ("rightarrow" | "->", None) => tips(Plain, Head)
    ("leftarrow" | "<-", None) => tips(Head, Plain)
    ("leftrightarrow" | "<->", None) => tips(Head, Head)
    ("mapsto" | "|->", None) => tips(Bar, Head)
    ("mapsfrom" | "<-|", None) => tips(Head, Bar)
    ("Rightarrow", None) => double(Plain, Head)
    ("Leftarrow", None) => double(Head, Plain)
    ("Leftrightarrow", None) => double(Head, Head)
    ("Mapsto", None) => double(Bar, Head)
    ("Mapsfrom", None) => double(Head, Bar)
    ("hookrightarrow", None) => tips(Hook(flipped=false), Head)
    ("hookleftarrow", None) => tips(Head, Hook(flipped=false))
    ("rightharpoonup", None) => tips(Plain, Harpoon(flipped=false))
    ("rightharpoondown", None) => tips(Plain, Harpoon(flipped=true))
    ("leftharpoonup", None) => tips(Harpoon(flipped=false), Plain)
    ("leftharpoondown", None) => tips(Harpoon(flipped=true), Plain)
    ("rightarrowtail" | ">->", None) => tips(Tail, Head)
    ("leftarrowtail" | "<-<", None) => tips(Head, Tail)
    ("twoheadrightarrow" | "->>", None) => tips(Plain, TwoHeads)
    ("twoheadleftarrow" | "<<-", None) => tips(TwoHeads, Plain)
    ("dash" | "-", None) => tips(Plain, Plain)
    ("equal" | "equals", None) => double(Plain, Plain)
    ("dashrightarrow", None) => { ..tips(Plain, Head), line: Dashed, }
    ("dashleftarrow", None) => { ..tips(Head, Plain), line: Dashed, }
    ("double line", None) => { ..style, double_line: true, }
    ("solid", None) => { ..style, line: Solid, }
    ("dashed", None) => { ..style, line: Dashed, }
    ("dotted", None) => { ..style, line: Dotted, }
    ("phantom", None) => { ..style, phantom: true, }
    ("crossing over", None) => { ..style, crossing_over: true, }
    ("bend left" | "bend right", _) => {
      let angle = match value {
        Some(v) => tikz_number(v, loc)
        None => 30.0
      }
      guard angle.abs() <= 90.0 else {
        raise InvalidArgument(
          message="Unsupported tikzcd bend beyond 90 degrees",
          loc~,
        )
      }
      { ..style, bend: if key == "bend left" { angle } else { -angle }, }
    }
    ("shift left" | "shift right", _) => {
      let size = tikz_length(value.unwrap_or("1"), loc, shift_scale=true)
      let shift = if key == "shift left" {
        size
      } else {
        { ..size, number: -size.number, }
      }
      { ..style, shift: tikz_add_shift(style.shift, shift, loc), }
    }
    ("xshift", Some(v)) =>
      {
        ..style,
        xshift: tikz_add_shift(style.xshift, tikz_length(v, loc), loc),
      }
    ("yshift", Some(v)) =>
      {
        ..style,
        yshift: tikz_add_shift(style.yshift, tikz_length(v, loc), loc),
      }
    ("shorten", Some(v)) => {
      let size = Some(tikz_length(v, loc))
      { ..style, shorten_start: size, shorten_end: size, }
    }
    ("shorten <", Some(v)) =>
      { ..style, shorten_start: Some(tikz_length(v, loc)), }
    ("shorten >", Some(v)) =>
      { ..style, shorten_end: Some(tikz_length(v, loc)), }
    ("draw", Some(v)) => { ..style, stroke: Some(tikz_color(v, loc)), }
    ("color", Some(v)) => {
      let color = Some(tikz_color(v, loc))
      { ..style, stroke: color, label_color: color, }
    }
    (_, None) if tikz_color_value(key) is Some(color) =>
      { ..style, stroke: Some(color), label_color: Some(color), }
    _ =>
      raise InvalidArgument(
        message="Unsupported tikzcd arrow option: '\{key}'",
        loc~,
      )
  }
}

///|
priv struct TikzArrowOptions {
  source : TikzRef
  target : TikzRef
  style : TikzArrowStyle
  side : TikzSide?
  swap : Bool
  pos : Double?
}

///|
fn tikz_arrow_options(
  tokens : Array[Token],
  loc : SourceLocation?,
) -> (TikzArrowOptions, Array[Array[Token]]) raise ParseFailure {
  let initial : TikzArrowOptions = {
    source: Relative(0, 0),
    target: Relative(0, 0),
    style: tikz_default_style(),
    side: None,
    swap: false,
    pos: None,
  }
  let quotes : Array[Array[Token]] = []
  let opts = tikz_split(tokens).fold(init=initial, (opts, item) => {
    guard item is [first, ..] else { return opts }
    if first.text == "\"" {
      quotes.push(item)
      return opts
    }
    let loc = match first.loc {
      Some(_) => first.loc
      None => loc
    }
    match tikz_assignment(item) {
      ("from", Some(value)) => { ..opts, source: tikz_endpoint(value, loc), }
      ("to", Some(value)) => { ..opts, target: tikz_endpoint(value, loc), }
      (key, None) if tikz_direction(key) is Some(target) => { ..opts, target, }
      ("swap" | "'", None) => { ..opts, swap: !opts.swap, }
      ("description", None) => { ..opts, side: Some(Description), }
      ("marking", None) => { ..opts, side: Some(Marking), }
      ("pos", Some(value)) => { ..opts, pos: Some(tikz_pos(value, loc)), }
      (key, None) if tikz_position(key) is Some(pos) =>
        { ..opts, pos: Some(pos), }
      (key, value) =>
        { ..opts, style: tikz_arrow_style(opts.style, key, value, loc), }
    }
  })
  (opts, quotes)
}
