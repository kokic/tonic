// Arrays, matrices and alignment environments.
// Mirrors KaTeX's array layout (row vlist heights, hlines, separators, tags);
// the table geometry is expressed in the shared em/y-up SVG space.

///|
priv struct ArrRow {
  cells : Array[Box]
  y : Double
}

///|
fn arr_is_small(separation : @katex.ColumnSeparationType?) -> Bool {
  separation is Some(@katex.ColumnSeparationType::SmallSeparation)
}

///|
fn arr_is_cd(separation : @katex.ColumnSeparationType?) -> Bool {
  separation is Some(@katex.ColumnSeparationType::CdSeparation)
}

///|
fn arr_separator_line(
  parts : Array[String],
  x : Double,
  h : Double,
  d : Double,
  t : Double,
  dashed : Bool,
) -> Unit {
  if dashed {
    let dash = 0.16
    let gap = 0.12
    let mut y = -d
    while y < h {
      let top = (y + dash).min(h)
      parts.push(dec_ink([dec_rect_pts(x - t / 2.0, y, t, top - y)], false))
      y = y + dash + gap
    }
  } else {
    parts.push(dec_ink([dec_rect_pts(x - t / 2.0, -d, t, h + d)], false))
  }
}

///|
fn arr_box(
  body : Array[Array[@katex.ParseNode]],
  add_jot : Bool,
  array_stretch : Double,
  columns : Array[@katex.ArrayColumn]?,
  row_gaps : Array[@katex.Measurement?],
  hskip : Bool,
  hlines_before_row : Array[Array[Bool]],
  separation : @katex.ColumnSeparationType?,
  tags : Array[Array[@katex.ParseNode]?]?,
  auto_tags : Array[Bool]?,
  leqno : Bool,
  ctx : Context,
) -> Box raise RenderError {
  // Auto tags need a document-wide equation counter, which has no SVG analogue.
  let _ = auto_tags
  if body.length() == 0 {
    return empty_box()
  }
  let point = measure({ number: 1.0, unit: "pt", }, ctx)
  let rule_thickness = 0.07
  let small = arr_is_small(separation)
  let array_col_sep = if small { 0.333 / 2.0 } else { 5.0 * point }
  // MathJax's mtable strut is 0.75em/0.25em per row; the default inter-row
  // spacing (4pt) is 0.4 of that strut and scales with \arraystretch.
  let strut = if small {
    0.0
  } else {
    array_stretch *
    (if arr_is_cd(separation) { 3.0 * svg_metric("xHeight", ctx) } else { 1.0 })
  }
  let strut_h = 0.75 * strut
  let strut_d = 0.25 * strut
  // The add-jot tables already get their inter-row space from `add_jot`,
  // which is MathJax's rowspacing for the alignment environments.
  let row_spacing = if small {
    0.2
  } else if add_jot {
    0.0
  } else {
    0.4 * strut
  }
  let cell_ctx = if small { ctx.script() } else { { ..ctx, display: false, } }
  let rows : Array[ArrRow] = []
  let hlines : Array[(Double, Bool)] = []
  let mut total = 0.0
  let place_lines = (lines : Array[Bool]) => {
    let mut index = 0
    for dashed in lines {
      if index > 0 {
        total = total + 0.25
      }
      hlines.push((total + rule_thickness / 2, dashed))
      total += rule_thickness
      index = index + 1
    }
  }
  place_lines(hlines_before_row.get(0).unwrap_or([]))
  let mut column_count = 0
  for row_index = 0; row_index < body.length(); row_index = row_index + 1 {
    let input_row = body[row_index]
    let mut h = strut_h
    let mut d = strut_d
    let cells = input_row.map(cell => {
      let box = render_node(cell, cell_ctx)
      h = h.max(box.h)
      d = d.max(box.d)
      box
    })
    let gap = match row_gaps.get(row_index) {
      Some(Some(value)) => measure(value, ctx)
      _ => 0.0
    }
    if gap > 0.0 {
      d = d.max(gap + strut_d)
    }
    if add_jot && row_index < body.length() - 1 {
      d = d + 3.0 * point
    }
    column_count = column_count.max(input_row.length())
    total = total + h
    rows.push({ cells, y: total, })
    total = total + d
    let half_gap = if row_index + 1 < body.length() {
      (row_spacing + gap.min(0)) / 2
    } else {
      0.0
    }
    total += half_gap
    place_lines(hlines_before_row.get(row_index + 1).unwrap_or([]))
    total += half_gap
  }
  let offset = total / 2.0 + svg_metric("axisHeight", ctx)
  let descriptions = columns.unwrap_or([])
  let parts : Array[String] = []
  let mut x = 0.0
  let mut column_index = 0
  let mut description_index = 0
  while column_index < column_count || description_index < descriptions.length() {
    let mut first_separator = true
    for ;; {
      guard descriptions.get(description_index)
        is Some(@katex.ArrayColumn::SeparatorColumn(separator~)) else {
        break
      }
      if !first_separator {
        x = x + 0.2
      }
      arr_separator_line(
        parts,
        x + rule_thickness / 2,
        offset,
        total - offset,
        rule_thickness,
        separator == ":",
      )
      x += rule_thickness
      description_index = description_index + 1
      first_separator = false
    }
    if column_index < column_count {
      let (align, pre_gap, post_gap) = match
        descriptions.get(description_index) {
        Some(@katex.ArrayColumn::AlignColumn(alignment~, pre_gap~, post_gap~)) =>
          (
            alignment,
            pre_gap.unwrap_or(array_col_sep),
            post_gap.unwrap_or(array_col_sep),
          )
        _ => ("c", array_col_sep, array_col_sep)
      }
      if (column_index > 0 || hskip) && pre_gap != 0.0 {
        x = x + pre_gap
      }
      let mut column_width = 0.0
      for row in rows {
        if row.cells.get(column_index) is Some(cell) {
          column_width = column_width.max(cell.w)
        }
      }
      for row in rows {
        if row.cells.get(column_index) is Some(cell) {
          let dx = match align {
            "l" => 0.0
            "r" => column_width - cell.w
            _ => (column_width - cell.w) / 2.0
          }
          parts.push(placed(cell, x + dx, offset - row.y))
        }
      }
      x = x + column_width
      if (column_index < column_count - 1 || hskip) && post_gap != 0.0 {
        x = x + post_gap
      }
    }
    column_index = column_index + 1
    description_index = description_index + 1
  }
  let table_width = x
  for line in hlines {
    let (position, dashed) = line
    let y = offset - position
    if dashed {
      let dash = 0.16
      let gap = 0.12
      let mut left = 0.0
      while left < table_width {
        let right = (left + dash).min(table_width)
        parts.push(
          dec_ink(
            [
              dec_rect_pts(
                left,
                y - rule_thickness / 2.0,
                right - left,
                rule_thickness,
              ),
            ],
            false,
          ),
        )
        left = left + dash + gap
      }
    } else {
      parts.push(
        dec_ink(
          [
            dec_rect_pts(
              0.0,
              y - rule_thickness / 2.0,
              table_width,
              rule_thickness,
            ),
          ],
          false,
        ),
      )
    }
  }
  let tag_boxes : Array[(Double, Box)] = []
  let mut tag_width = 0.0
  if tags is Some(tag_rows) {
    for index = 0; index < rows.length(); index = index + 1 {
      match tag_rows.get(index) {
        Some(Some(tag)) if tag.length() > 0 => {
          let box = expression(tag, ctx)
          tag_width = tag_width.max(box.w)
          tag_boxes.push((rows[index].y, box))
        }
        _ => ()
      }
    }
  }
  let gap = if tag_width > 0.0 { 0.5 } else { 0.0 }
  let mut width = table_width
  if leqno && tag_width > 0.0 {
    let shift = svg_units(tag_width + gap)
    let shifted : Array[String] = []
    for part in parts {
      shifted.push(
        "<g transform=\"translate(" + shift + " 0)\">" + part + "</g>",
      )
    }
    parts.clear()
    for part in shifted {
      parts.push(part)
    }
    width = width + tag_width + gap
  } else if tag_width > 0.0 {
    width = width + gap + tag_width
  }
  for entry in tag_boxes {
    let (position, box) = entry
    let tag_x = if leqno { 0.0 } else { table_width + gap }
    parts.push(placed(box, tag_x, offset - position))
  }
  svg_scale_child(
    svg_make_box(width, offset, total - offset, parts.join("")),
    ctx,
    cell_ctx,
  )
}
