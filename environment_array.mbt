///|
/// Reads the longest decimal prefix accepted by JavaScript's parseFloat.
fn parse_array_stretch_number(text : String) -> Double? {
  let text = text.trim_start(
    chars=" \t\n\r\u{000b}\u{000c}\u{00a0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}",
  )
  let prefix = lexmatch text with longest {
    (
      re"^[+\-]?(Infinity|([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+\-]?[0-9]+)?)" as prefix,
      after=_,
    ) => prefix
    _ => return None
  }
  // MoonBit reports overflow as an error, whereas JavaScript parseFloat
  // returns the corresponding infinity.
  let value = @string.parse_double(prefix) catch {
    _ => if prefix is ['-', ..] { -1.0 / 0.0 } else { 1.0 / 0.0 }
  }
  Some(value)
}

///|
fn Parser::array_stretch(
  self : Parser,
  explicit : Double?,
) -> Double raise ParseFailure {
  if explicit is Some(stretch) {
    return stretch
  }
  guard self.gullet.expand_macro_as_text("\\arraystretch") is Some(text) else {
    1.0
  }
  guard parse_array_stretch_number(text) is Some(stretch) && stretch > 0.0 else {
    raise InvalidArgument(message="Invalid \\arraystretch: \{text}", loc=None)
  }
  stretch
}

///|
fn Parser::begin_array_row(self : Parser, auto_tag : Bool?) -> Unit {
  if auto_tag is Some(true) {
    self.gullet.macros.set("\\@eqnsw", Some(Text("1")), global=true)
  }
}

///|
fn Parser::consume_array_hlines(
  self : Parser,
) -> Array[Bool] raise ParseFailure {
  let lines : Array[Bool] = []
  self.consume_spaces()
  if self.peek().text == "\\relax" {
    self.consume()
    self.consume_spaces()
  }
  while self.peek().text is ("\\hline" | "\\hdashline") {
    lines.push(self.next().text == "\\hdashline")
    self.consume_spaces()
  }
  lines
}

///|
/// Records the tag of the finished row when the environment collects tags:
/// pushes the tag (or `None` when the row has no `\tag`) and whether the tag
/// was automatic.
fn Parser::push_array_tag(
  self : Parser,
  tags : Array[Array[ParseNode]?],
  auto_tags : Array[Bool],
  auto_tag : Bool?,
) -> Unit raise ParseFailure {
  guard auto_tag is Some(automatic) else { return }
  let (tag, automatic) = {
    guard self.gullet.macros.get("\\df@tag") is Some(_) else {
      (None, automatic && self.gullet.macros.get("\\@eqnsw") is Some(Text("1")))
    }
    let tag = self.subparse([Token::make("\\df@tag")])
    self.gullet.macros.set("\\df@tag", None, global=true)
    (Some(tag), false)
  }
  tags.push(tag)
  auto_tags.push(automatic)
}

///|
/// Parses the optional `[height]` argument that may follow `\\` in an array
/// row. A space before the bracket means the gap is absent.
fn Parser::parse_array_row_gap(
  self : Parser,
) -> Measurement? raise ParseFailure {
  guard self.peek_raw().text != " " else { None }
  match self.parse_size_group(true) {
    Some(Size(value~, ..)) => Some(value)
    Some(_) => raise InternalInvariant(message="Expected array row gap")
    None => None
  }
}

///|
/// Parses an array environment body: cells of the current row accumulate
/// until `&`, `\\`, or `\end`; `\\` takes an optional `[gap]` and the
/// `\hline`/`\hdashline` rules that open the next row; `\end` closes the
/// array, collecting the row's `\tag` when `auto_tag` is set. Row gaps, tags,
/// and the per-row hline list are collected alongside the body, and the
/// hline list is padded so it has one entry per row boundary.
pub fn Parser::parse_array_environment(
  self : Parser,
  options : ArrayEnvironmentOptions,
) -> ParseNode raise ParseFailure {
  if !options.single_row {
    self.gullet.macros.set("\\cr", Some(MacroDefinition::text("\\\\\\relax")))
  }
  self.gullet.begin_group()
  defer self.gullet.end_group()
  let array_stretch = self.array_stretch(options.array_stretch)
  self.begin_array_row(options.auto_tag)
  let body : Array[Array[ParseNode]] = [[]]
  let row_gaps : Array[Measurement?] = []
  let hlines_before_row : Array[Array[Bool]] = [self.consume_array_hlines()]
  let tags : Array[Array[ParseNode]?] = []
  let auto_tags : Array[Bool] = []
  for ;; {
    let cell_body = self.parse_expression(break_on_token_text="\\\\")
    let empty_cell = cell_body.is_empty()
    let cell : ParseNode = Styling(
      mode=self.mode,
      body=[
        OrdGroup(mode=self.mode, loc=None, body=cell_body, semisimple=false),
      ],
      style=options.cell_style,
      reset_font=true,
    )
    self.gullet.end_group()
    self.gullet.begin_group()
    guard body is [.., row] else {
      raise InternalInvariant(message="Missing array row")
    }
    row.push(cell)
    match self.peek().text {
      "&" => {
        if options.max_columns is Some(maximum) && row.length() >= maximum {
          raise InvalidArgument(message="Too many tab characters: &", loc=None)
        }
        self.consume()
      }
      "\\end" => {
        self.push_array_tag(tags, auto_tags, options.auto_tag)
        if row is [_] &&
          empty_cell &&
          (body.length() > 1 || !options.empty_single_row) &&
          !(tags is [.., Some(_)]) &&
          !(auto_tags is [.., true]) {
          ignore(body.pop())
        }
        break
      }
      "\\\\" => {
        guard !options.single_row else {
          raise InvalidArgument(message="Expected \\end", loc=None)
        }
        self.consume()
        row_gaps.push(self.parse_array_row_gap())
        self.push_array_tag(tags, auto_tags, options.auto_tag)
        hlines_before_row.push(self.consume_array_hlines())
        body.push([])
        self.begin_array_row(options.auto_tag)
      }
      token =>
        raise InvalidArgument(
          message="Expected & or \\\\ or \\end, got \{token}",
          loc=None,
        )
    }
  }
  if hlines_before_row.length() < body.length() + 1 {
    hlines_before_row.push([])
  }
  Array(
    mode=self.mode,
    body~,
    add_jot=options.add_jot,
    array_stretch~,
    columns=options.columns,
    row_gaps~,
    hskip_before_and_after=options.hskip_before_and_after,
    hlines_before_row~,
    column_separation_type=options.column_separation_type,
    tags=if options.auto_tag is Some(_) { Some(tags) } else { None },
    auto_tags=if options.auto_tag is Some(_) { Some(auto_tags) } else { None },
    leqno=options.leqno,
  )
}
