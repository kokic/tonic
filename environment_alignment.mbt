///|
fn alignment_columns(count : Int32, aligned : Bool) -> Array[ArrayColumn] {
  Array::makei(count, index => {
    let alignment = if index % 2 == 0 { "r" } else { "l" }
    let pre_gap = if index % 2 == 0 && index > 0 && aligned { 1.0 } else { 0.0 }
    AlignColumn(alignment~, pre_gap=Some(pre_gap), post_gap=Some(0.0))
  })
}

///|
fn alignment_rhs_cell(cell : ParseNode) -> ParseNode raise ParseFailure {
  match cell {
    Styling(
      mode~,
      style~,
      reset_font~,
      body=[OrdGroup(mode=inner_mode, loc~, body~, semisimple~)],
    ) =>
      Styling(mode~, style~, reset_font~, body=[
        OrdGroup(
          mode=inner_mode,
          loc~,
          body=[
            OrdGroup(mode=inner_mode, loc=None, body=[], semisimple=false),
            ..body,
          ],
          semisimple~,
        ),
      ])
    _ => raise InternalInvariant(message="Expected alignment cell")
  }
}

///|
fn alignment_display_mode(
  context : EnvironmentContext,
  inline_name : String,
) -> Unit raise ParseFailure {
  if context.env_name != inline_name && !context.parser.settings.display_mode {
    raise InvalidArgument(
      message="{\{context.env_name}} can be used only in display mode.",
      loc=None,
    )
  }
}

///|
fn parse_alignment(
  context : EnvironmentContext,
  aligned~ : Bool,
  max_columns~ : Int32?,
  auto_tag~ : Bool?,
) -> ParseNode raise ParseFailure {
  let array = context.parser.parse_array_environment({
    columns: None,
    array_stretch: None,
    hskip_before_and_after: false,
    cell_style: DisplayStyle,
    max_columns,
    single_row: false,
    empty_single_row: true,
    auto_tag,
    leqno: context.parser.settings.leqno,
    add_jot: true,
    column_separation_type: Some(
      if aligned {
        AlignSeparation
      } else {
        AlignAtSeparation
      },
    ),
  })
  guard array is Array(body~, ..) else {
    raise InternalInvariant(message="Expected alignment array")
  }
  for row in body {
    for index = 1; index < row.length(); index = index + 2 {
      row[index] = alignment_rhs_cell(row[index])
    }
  }
  array_with_columns(
    array,
    alignment_columns(matrix_column_count(body), aligned),
  )
}

///|
fn aligned_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  alignment_display_mode(context, "aligned")
  let (max_columns, auto_tag) = match context.env_name {
    "split" => (Some(2), None)
    "align" => (None, Some(true))
    "align*" => (None, Some(false))
    _ => (None, None)
  }
  parse_alignment(
    context,
    aligned=context.env_name == "aligned",
    max_columns~,
    auto_tag~,
  )
}

///|
fn gather_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  alignment_display_mode(context, "gathered")
  let auto_tag = match context.env_name {
    "gather" => Some(true)
    "gather*" => Some(false)
    _ => None
  }
  context.parser.parse_array_environment({
    columns: Some([AlignColumn(alignment="c", pre_gap=None, post_gap=None)]),
    array_stretch: None,
    hskip_before_and_after: false,
    cell_style: DisplayStyle,
    max_columns: Some(1),
    single_row: false,
    empty_single_row: true,
    auto_tag,
    leqno: context.parser.settings.leqno,
    add_jot: true,
    column_separation_type: Some(GatherSeparation),
  })
}
