///|
fn cd_cell(body : Array[ParseNode]) -> ParseNode {
  Styling(mode=Math, body~, style=DisplayStyle, reset_font=true)
}

///|
fn cd_arrow_character(node : ParseNode) -> String? {
  match node {
    MathOrd(text~, ..) | TextOrd(text~, ..) | Atom(text~, ..) => Some(text)
    _ => None
  }
}

///|
fn cd_label_end(node : ParseNode, end : String) -> Bool {
  match node {
    MathOrd(text~, ..) | Atom(text~, ..) => text == end
    _ => false
  }
}

///|
fn cd_empty_label() -> ParseNode {
  OrdGroup(mode=Math, loc=None, body=[], semisimple=false)
}

///|
fn cd_arrow(
  arrow : String,
  upper : ParseNode,
  lower : ParseNode,
) -> ParseNode raise ParseFailure {
  match arrow {
    ">" =>
      XArrow(mode=Math, label="\\\\cdrightarrow", body=upper, below=Some(lower))
    "<" =>
      XArrow(mode=Math, label="\\\\cdleftarrow", body=upper, below=Some(lower))
    "=" =>
      XArrow(
        mode=Math,
        label="\\\\cdlongequal",
        body=cd_empty_label(),
        below=None,
      )
    "|" => DelimSizing(mode=Math, size=2, mclass=Mord, delim="\\Vert")
    "." => TextOrd(mode=Math, loc=None, text=" ")
    "A" | "V" => {
      let direction = if arrow == "A" { "\\uparrow" } else { "\\downarrow" }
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
    _ =>
      raise InvalidArgument(
        message="Expected one of \"<>AV=|.\" after @",
        loc=None,
      )
  }
}

///|
/// Scans the label above/below a CD arrow: all nodes until the arrow
/// character (exclusive). Raises when the arrow character never appears or an
/// `@` interrupts the label.
fn scan_cd_label(
  nodes : Array[ParseNode],
  index : Int32,
  arrow : String,
) -> (Array[ParseNode], Int32) raise ParseFailure {
  let label : Array[ParseNode] = []
  let mut index = index
  while index < nodes.length() {
    let current = nodes[index]
    if cd_label_end(current, arrow) {
      return (label, index + 1)
    }
    if current is TextOrd(text="@", ..) {
      raise InvalidArgument(
        message="Missing a \{arrow} character to complete a CD arrow.",
        loc=None,
      )
    }
    label.push(current)
    index = index + 1
  }
  raise InvalidArgument(
    message="Missing a \{arrow} character to complete a CD arrow.",
    loc=None,
  )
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
  let cell : Array[ParseNode] = []
  let mut index = 0
  while index < nodes.length() {
    let node = nodes[index]
    if node is TextOrd(text="@", ..) {
      row.push(cd_cell(cell.copy()))
      cell.clear()
      index = index + 1
      guard nodes.get(index) is Some(character_node) else {
        raise InvalidArgument(
          message="Expected one of \"<>AV=|.\" after @",
          loc=None,
        )
      }
      guard cd_arrow_character(character_node) is Some(arrow) else {
        raise InvalidArgument(
          message="Expected one of \"<>AV=|.\" after @",
          loc=None,
        )
      }
      index = index + 1
      let labels : Array[ParseNode] = []
      if arrow == ">" || arrow == "<" || arrow == "A" || arrow == "V" {
        for _ in 0..<2 {
          let (label_body, next_index) = scan_cd_label(nodes, index, arrow)
          index = next_index
          labels.push(
            OrdGroup(mode=Math, loc=None, body=label_body, semisimple=false),
          )
        }
      } else if arrow != "=" && arrow != "|" && arrow != "." {
        raise InvalidArgument(
          message="Expected one of \"<>AV=|.\" after @",
          loc=None,
        )
      } else {
        labels.push(cd_empty_label())
        labels.push(cd_empty_label())
      }
      row.push(cd_cell([cd_arrow(arrow, labels[0], labels[1])]))
    } else {
      cell.push(node)
      index = index + 1
    }
  }
  if even {
    row.push(cd_cell(cell.copy()))
  } else if !row.is_empty() {
    let _ = row.remove(0)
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
        if parsed_rows.last() is Some([]) {
          let _ = parsed_rows.pop()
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
  let body : Array[Array[ParseNode]] = []
  for index, row in parsed_rows {
    body.push(cd_row(row, index % 2 == 0))
  }
  // KaTeX parseCD always keeps the final structural empty row.
  body.push([])
  let count = body.get(0).map_or(0, row => row.length())
  let columns = Array::make(
    count,
    AlignColumn(alignment="c", pre_gap=Some(0.25), post_gap=Some(0.25)),
  )
  let row_gap_count = body.length() + 1
  let hlines_before_row = Array::makei(row_gap_count, _ => [])
  Array(
    mode=Math,
    body~,
    add_jot=true,
    array_stretch=1.0,
    columns=Some(columns),
    row_gaps=[None],
    hskip_before_and_after=false,
    hlines_before_row~,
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
