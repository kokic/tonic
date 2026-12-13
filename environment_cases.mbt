///|
fn cases_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let array = context.parser.parse_array_environment({
    columns: Some([
      AlignColumn(alignment="l", pre_gap=Some(0.0), post_gap=Some(1.0)),
      AlignColumn(alignment="l", pre_gap=Some(0.0), post_gap=Some(0.0)),
    ]),
    array_stretch: Some(1.2),
    hskip_before_and_after: false,
    cell_style: if context.env_name is ("dcases" | "drcases") {
      DisplayStyle
    } else {
      TextStyle
    },
    max_columns: None,
    single_row: false,
    empty_single_row: false,
    auto_tag: None,
    leqno: false,
    add_jot: false,
    column_separation_type: None,
  })
  let (left, right) = match context.env_name {
    "rcases" | "drcases" => (".", "\\}")
    _ => ("\\{", ".")
  }
  LeftRight(
    mode=context.parser.mode,
    body=[array],
    left~,
    right~,
    right_color=None,
  )
}
