///|
fn render_tag(
  body : Array[@katex.ParseNode],
  tag : Array[@katex.ParseNode],
  state : RenderState,
) -> MathMlNode {
  let pad = element("mtd", attributes=[("width", "50%")])
  element(
    "mtable",
    children=[
      element("mtr", children=[
        pad,
        element("mtd", children=[make_row(render_expression(body, state))]),
        pad,
        element("mtd", children=[make_row(render_expression(tag, state))]),
      ]),
    ],
    attributes=[("width", "100%")],
  )
}

///|
/// Renders an array as an `mtable`: one `mtr` per row with `mtd` cells,
/// tagged rows padded with glue and an equation-number cell (mirroring
/// KaTeX's MathML array builder), plus the row/column spacing attributes
/// derived from the column spec and the `\hline`/`\hdashline` rules.
fn render_array(
  body : Array[Array[@katex.ParseNode]],
  columns : Array[@katex.ArrayColumn]?,
  array_stretch : Double,
  hlines : Array[Array[Bool]],
  separation : @katex.ColumnSeparationType?,
  tags : Array[Array[@katex.ParseNode]?]?,
  auto_tags : Array[Bool]?,
  leqno : Bool,
  add_jot : Bool,
  state : RenderState,
) -> MathMlNode {
  let rows = body.mapi((i, cells) => {
    let row = cells.map(cell => {
      element("mtd", children=[render_group(cell, state)])
    })
    let manual_tag = tags.map_or(false, all_tags => all_tags[i] is Some(_))
    let automatic_tag = auto_tags.map_or(false, all_tags => all_tags[i])
    if manual_tag || automatic_tag {
      // Mirror KaTeX's array mathml builder: a tagged row is padded with empty
      // glue cells and an equation-number cell (the tag text itself is only
      // rendered on the HTML side).
      let glue = element("mtd", attributes=[("class", "mtr-glue")])
      let tag_cell = element("mtd", attributes=[("class", "mml-eqn-num")])
      element(
        "mtr",
        children=if leqno {
          [tag_cell, glue, ..row, glue]
        } else {
          [glue, ..row, glue, tag_cell]
        },
      )
    } else {
      element("mtr", children=row)
    }
  })

  let row_spacing = {
    guard array_stretch != 0.5 else { "0.1em" }
    em(0.16 + array_stretch - 1 + (if add_jot { 0.09 } else { 0.0 }))
  }
  let attrs = [
    ("rowspacing", row_spacing),
    ..array_column_attributes(columns.unwrap_or([]), separation),
    ..row_lines(hlines).map_or([], lines => [("rowlines", lines)]),
  ]
  element("mtable", children=rows, attributes=attrs)
}

///|
fn row_lines(hlines : Array[Array[Bool]]) -> String? {
  guard hlines is [_, .. interior, _] && interior.any(line => !line.is_empty()) else {
    None
  }
  let lines = interior.map(line => {
    match line {
      [] => "none"
      [true, ..] => "dashed"
      [false, ..] => "solid"
    }
  })
  Some(lines.join(" "))
}

///|
fn array_column_attributes(
  columns : Array[@katex.ArrayColumn],
  separation : @katex.ColumnSeparationType?,
) -> Array[(String, String)] {
  let alignments = []
  let lines = []
  for column in columns {
    match column {
      AlignColumn(alignment="l", ..) => alignments.push("left")
      AlignColumn(alignment="r", ..) => alignments.push("right")
      AlignColumn(..) => alignments.push("center")
      SeparatorColumn(separator~) =>
        lines.push(if separator == ":" { "dashed" } else { "solid" })
    }
  }
  [
    ("columnspacing", column_spacing(separation, alignments.length())),
    ..if !alignments.is_empty() {
      [("columnalign", alignments.join(" "))]
    },
    ..if !lines.is_empty() {
      [("columnlines", lines.join(" "))]
    },
  ]
}

///|
fn em(value : Double) -> String {
  "\{((value * 100.0).round() / 100.0).to_string()}em"
}

///|
fn column_spacing(kind : @katex.ColumnSeparationType?, count : Int32) -> String {
  guard kind is Some(kind) else { return "1em" }
  match kind {
    AlignSeparation => {
      guard count > 1 else { "" }
      Array::makei(count - 1, index => "\{index % 2}em").join(" ")
    }
    AlignAtSeparation | GatherSeparation => "0em"
    SmallSeparation => "0.2778em"
    CdSeparation => "0.5em"
  }
}

///|
fn render_cd_label(
  side : String,
  label : @katex.ParseNode,
  state : RenderState,
) -> MathMlNode {
  let attrs = [
    ("width", "0"),
    ("voffset", "0.7em"),
    ..if side == "left" {
      [("lspace", "-1width")]
    },
  ]
  element(
    "mstyle",
    children=[
      element(
        "mpadded",
        children=[element("mrow", children=[render_group(label, state)])],
        attributes=attrs,
      ),
    ],
    attributes=[("displaystyle", "false"), ("scriptlevel", "1")],
  )
}

///|
fn render_cr(new_line : Bool, size : @katex.Measurement?) -> MathMlNode {
  let attrs = [
    ..if new_line {
      [("linebreak", "newline")]
    },
    ..size.map_or([], value => [("height", measurement(value))]),
  ]
  element("mspace", attributes=attrs)
}
