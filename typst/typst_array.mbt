///|
fn render_array(
  node : @katex.ParseNode,
  state : RenderState,
  delims? : (String, String),
) -> String {
  guard node
    is Array(
      body~,
      columns~,
      hlines_before_row~,
      column_separation_type~,
      tags~,
      ..
    ) else {
    return ""
  }
  let (left, right) = delims.unwrap_or((".", "."))
  let content = match column_separation_type {
    _ if hlines_before_row.any(row => !row.is_empty()) =>
      render_array_table(body, columns, hlines_before_row, state)
    Some(GatherSeparation) if tags is Some(_) => unsupported_comment("gather")
    None | Some(GatherSeparation) => {
      guard !columns.map_or(false, contains_separator) else {
        render_array_table(body, columns, [], state)
      }
      guard column_separation_type is None else {
        render_mat_body(body, columns, "#none", state)
      }
      if left is ("\\{" | "{" | "\\lbrace") &&
        @backend.is_null_delimiter(right) &&
        columns is Some(cols) &&
        cols.all(col => col is AlignColumn(alignment="l", ..)) {
        return render_cases(body, state)
      }
      return render_mat_body(body, columns, mat_delim(left, right), state)
    }
    Some(AlignSeparation) => {
      guard delims is Some(_) else { aligned_rows(body, state).join(" \\ ") }
      // A linebreak inside `lr` doesn't make the fences span the rows.
      // One matrix cell per aligned row keeps its `&` alignment points.
      let child = { ..state.reduced(), in_arg: true, }
      let rows = aligned_rows(body, child).join("; ")
      return "mat(\{rows}, delim: \{mat_delim(left, right)})"
    }
    Some(AlignAtSeparation) => unsupported_comment("alignat")
    Some(SmallSeparation) => render_substack(body, columns, state)
    Some(CdSeparation) => unsupported_comment("cd")
  }
  wrap_lr(content, left, right)
}

///|
/// The `mat` `delim:` argument for a `\left...\right` array: the standard
/// pairs map to a quoted symbol; mismatched or uncommon pairs pass an
/// explicit `("left", "right")` pair.
fn mat_delim(left : String, right : String) -> String {
  match (left, right) {
    ("(", ")") => "\"(\""
    ("[", "]") => "\"[\""
    ("\\{", "\\}") | ("{", "}") => "\"{\""
    ("|", "|") => "\"|\""
    ("\\|", "\\|") | ("‖", "‖") => "\"‖\""
    (".", ".") => "#none"
    _ => "#(\{delim_value(left)}, \{delim_value(right)})"
  }
}

///|
fn delim_value(delim : String) -> String {
  if @backend.is_null_delimiter(delim) {
    "none"
  } else {
    quote_string(delim_symbol(delim))
  }
}

///|
fn render_mat_body(
  body : Array[Array[@katex.ParseNode]],
  columns : Array[@katex.ArrayColumn]?,
  delim : String,
  state : RenderState,
) -> String {
  let rows = body
    .map(row => row.map(cell => render_native_cell(cell, state)).join(", "))
    .join("; ")
  guard !rows.is_empty() else { unsupported_comment("empty array") }
  let align_arg = columns.bind(column_align_args).unwrap_or("")
  "mat(\{rows}, delim: \{delim}\{align_arg})"
}

///|
/// `\substack` expands to the one-column `subarray` environment; `smallmatrix`
/// (also `SmallSeparation`) has one column per row. There is no 0.15 `stack`
/// math function, so a single-column array is emitted as `mat(...)` with
/// `;`-separated rows, which renders as a compact centered stack. A
/// multi-column `smallmatrix` stays unsupported.
fn render_substack(
  body : Array[Array[@katex.ParseNode]],
  columns : Array[@katex.ArrayColumn]?,
  state : RenderState,
) -> String {
  guard columns is (None | Some([]) | Some([AlignColumn(..)])) else {
    return unsupported_comment("smallmatrix")
  }
  let child = { ..state.reduced(), in_arg: true, }
  let rows = body
    .map(row => row.map(cell => render_cell(cell, child)).join(", "))
    .join("; ")
  guard rows != "" else { unsupported_comment("empty array") }
  "mat(\{rows}, delim: #none)"
}

///|
/// Typst `mat` only supports a single uniform alignment, so per-column specs
/// are emitted only when every column agrees.
fn column_align_args(columns : Array[@katex.ArrayColumn]) -> String? {
  guard columns is [AlignColumn(alignment~, ..), .. rest] &&
    alignment is ("l" | "r") &&
    rest.all(col => {
      col is AlignColumn(alignment=other, ..) && other == alignment
    }) else {
    return None
  }
  Some(", align: #\{align_name(alignment)}")
}

///|
fn contains_separator(columns : Array[@katex.ArrayColumn]) -> Bool {
  columns.any(column => column is SeparatorColumn(..))
}

///|
/// Emits an array with horizontal lines or `|` column separators as a Typst
/// `#table(...)`: cells are `[$...$]` content, `table.hline()` draws the
/// `\hline`/`\hdashline` marks (dashed for the latter), and `table.vline()`
/// draws the separator columns. Vlines are written once, with the first row:
/// a flow-placed `table.vline()` spans the whole table column (v0.15.0
/// source: `start` defaults to 0, `end` to the last row).
fn render_array_table(
  body : Array[Array[@katex.ParseNode]],
  columns : Array[@katex.ArrayColumn]?,
  hlines_before_row : Array[Array[Bool]],
  state : RenderState,
) -> String {
  let vline_boundaries : Set[Int32] = Set([])
  let aligns : Array[String] = []
  for col in columns.unwrap_or([]) {
    match col {
      AlignColumn(alignment~, ..) => aligns.push(align_name(alignment))
      SeparatorColumn(..) => vline_boundaries.insert(aligns.length())
    }
  }
  let ncols = match (columns, body) {
    (None, [row, ..]) => row.length()
    _ => aligns.length()
  }
  let lines : Array[String] = [
    "#table(",
    "  columns: \{ncols},",
    "  align: \{render_table_align(aligns)},",
    "  stroke: none,",
  ]
  for i in 0..<=body.length() {
    if hlines_before_row.get(i) is Some(row_lines) && !row_lines.is_empty() {
      lines.push("  \{render_table_hline(row_lines)},")
    }
    guard body.get(i) is Some(row) else { break }
    let cells = row.mapi((j, cell) => {
      let content = "[$\{render_cell(cell, state)}$]"
      guard i == 0 && vline_boundaries.contains(j) else { content }
      "table.vline(), \{content}"
    })
    if i == 0 && vline_boundaries.contains(ncols) {
      cells.push("table.vline()")
    }
    lines.push("  \{cells.join(", ")},")
  }
  lines.push(")")
  lines.join("\n")
}

///|
fn align_name(alignment : String) -> String {
  match alignment {
    "l" => "left"
    "r" => "right"
    _ => "center"
  }
}

///|
fn render_table_align(aligns : Array[String]) -> String {
  if aligns.all(a => a == "center") {
    "center"
  } else {
    "(\{aligns.join(", ")})"
  }
}

///|
fn render_table_hline(row_lines : Array[Bool]) -> String {
  if row_lines.any(line => line) {
    "table.hline(stroke: (thickness: 0.5pt, dash: (2pt, 1pt)))"
  } else {
    "table.hline()"
  }
}

///|
/// Ordinary matrix/cases cells inherit Typst layout. The parser's outer
/// text style still selects the TeX `\mathchoice` branch; a style command
/// written *inside* the cell is rendered normally.
fn render_native_cell(cell : @katex.ParseNode, state : RenderState) -> String {
  let child = { ..state.reduced(), in_arg: true, }
  match cell {
    Styling(style=TextStyle, reset_font=true, body=[group], ..) =>
      render_cell(group, { ..child, tex: TextStyle, })
    _ => render_cell(cell, child)
  }
}

///|
fn render_cell(cell : @katex.ParseNode, state : RenderState) -> String {
  let rendered = render_node(cell, state)
  if rendered == "" {
    "zws"
  } else {
    rendered
  }
}

///|
/// Typst `cases` takes one variadic argument per branch (row); cells within a
/// branch are aligned with `&`.
fn render_cases(
  body : Array[Array[@katex.ParseNode]],
  state : RenderState,
) -> String {
  let items = body.map(row => {
    row.map(cell => render_native_cell(cell, state)).join(" & ")
  })
  "cases(\{items.join(", ")})"
}

///|
/// Aligned rows: cells joined with `&`, rows with `\ `. Empty cells render
/// as nothing — the alignment point alone suffices (`&  &`).
fn aligned_rows(
  body : Array[Array[@katex.ParseNode]],
  state : RenderState,
) -> Array[String] {
  body.map(row => row.map(cell => render_node(cell, state)).join(" & "))
}
