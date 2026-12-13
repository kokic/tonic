///|
fn cd_cell(body : Array[ParseNode]) -> ParseNode {
  Styling(mode=Math, body~, style=DisplayStyle, reset_font=true)
}

///|
fn invalid_cd_arrow() -> ParseFailure {
  InvalidArgument(message="Expected one of \"<>AV=|.\" after @", loc=None)
}

///|
/// Scans the label above/below a CD arrow: all nodes until the arrow
/// character (exclusive). Raises when the arrow character never appears or an
/// `@` interrupts the label.
fn scan_cd_label(
  nodes : ArrayView[ParseNode],
  arrow : String,
) -> (ParseNode, ArrayView[ParseNode]) raise ParseFailure {
  for index, node in nodes {
    match node {
      MathOrd(text~, ..) | Atom(text~, ..) if text == arrow => {
        let body = nodes[:index].to_owned()
        let label = OrdGroup(mode=Math, loc=None, body~, semisimple=false)
        return (label, nodes[index + 1:])
      }
      TextOrd(text="@", ..) => break
      _ => ()
    }
  }
  raise InvalidArgument(
    message="Missing a \{arrow} character to complete a CD arrow.",
    loc=None,
  )
}

///|
fn scan_cd_arrow(
  nodes : ArrayView[ParseNode],
) -> (ParseNode, ArrayView[ParseNode]) raise ParseFailure {
  guard nodes is [node, .. rest] &&
    node is (MathOrd(text~, ..) | TextOrd(text~, ..) | Atom(text~, ..)) else {
    raise invalid_cd_arrow()
  }
  let horizontal = match text {
    ">" | "<" => true
    "A" | "V" => false
    "=" => {
      let arrow = XArrow(
        mode=Math,
        label="\\\\cdlongequal",
        body=OrdGroup(mode=Math, loc=None, body=[], semisimple=false),
        below=None,
      )
      return (arrow, rest)
    }
    "|" =>
      return (DelimSizing(mode=Math, size=2, mclass=Mord, delim="\\Vert"), rest)
    "." => return (TextOrd(mode=Math, loc=None, text=" "), rest)
    _ => raise invalid_cd_arrow()
  }
  let (upper, rest) = scan_cd_label(rest, text)
  let (lower, rest) = scan_cd_label(rest, text)
  let arrow = if horizontal {
    let label = if text == ">" { "\\\\cdrightarrow" } else { "\\\\cdleftarrow" }
    XArrow(mode=Math, label~, body=upper, below=Some(lower))
  } else {
    let direction = if text == "A" { "\\uparrow" } else { "\\downarrow" }
    CdParent(
      mode=Math,
      fragment=OrdGroup(
        mode=Math,
        loc=None,
        body=[
          CdLabel(mode=Math, side="left", label=upper),
          DelimSizing(mode=Math, size=2, mclass=Mord, delim=direction),
          CdLabel(mode=Math, side="right", label=lower),
        ],
        semisimple=false,
      ),
    )
  }
  (arrow, rest)
}

///|
/// Splits one parsed CD row into cells: `@` starts an arrow cell (arrow
/// character, optional labels above/below), everything else accumulates into
/// the current node cell. Even rows keep the trailing node cell; odd rows
/// drop the leading blank cell before their first vertical arrow.
fn cd_row(
  nodes : Array[ParseNode],
  even : Bool,
) -> Array[ParseNode] raise ParseFailure {
  let row : Array[ParseNode] = []
  for rest = nodes[:] {
    let marker = rest.search_by(node => node is TextOrd(text="@", ..))
    guard marker is Some(index) else {
      if even {
        row.push(cd_cell(rest.to_owned()))
      }
      break
    }
    if even || !row.is_empty() {
      row.push(cd_cell(rest[:index].to_owned()))
    }
    let (arrow, rest) = scan_cd_arrow(rest[index + 1:])
    row.push(cd_cell([arrow]))
    continue rest
  }
  row
}

///|
pub fn Parser::parse_cd_environment(
  self : Parser,
) -> ParseNode raise ParseFailure {
  self.gullet.macros.set("\\cr", Some(MacroDefinition::text("\\\\\\relax")))
  self.gullet.begin_group()
  defer self.gullet.end_group()
  let parsed_rows : Array[Array[ParseNode]] = []
  for ;; {
    parsed_rows.push(self.parse_expression(break_on_token_text="\\\\"))
    self.gullet.end_group()
    self.gullet.begin_group()
    match self.peek().text {
      "&" | "\\\\" => self.consume()
      "\\end" => {
        if parsed_rows is [.., []] {
          ignore(parsed_rows.pop())
        }
        break
      }
      token =>
        raise InvalidArgument(
          message="Expected \\ or \\cr or \\end, got \{token}",
          loc=None,
        )
    }
  }
  let body = parsed_rows.mapi((index, row) => cd_row(row, index % 2 == 0))
  // KaTeX parseCD always keeps the final structural empty row.
  body.push([])
  let count = body.get(0).map_or(0, row => row.length())
  let columns = Array::make(
    count,
    AlignColumn(alignment="c", pre_gap=Some(0.25), post_gap=Some(0.25)),
  )
  Array(
    mode=Math,
    body~,
    add_jot=true,
    array_stretch=1.0,
    columns=Some(columns),
    row_gaps=[None],
    hskip_before_and_after=false,
    hlines_before_row=Array::makei(body.length() + 1, _ => []),
    column_separation_type=Some(CdSeparation),
    tags=None,
    auto_tags=None,
    leqno=false,
  )
}

///|
fn cd_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  guard context.parser.settings.display_mode else {
    raise InvalidArgument(
      message="{CD} can be used only in display mode.",
      loc=None,
    )
  }
  context.parser.parse_cd_environment()
}
