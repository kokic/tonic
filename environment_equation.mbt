///|
fn equation_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  guard context.parser.settings.display_mode else {
    raise InvalidArgument(
      message="{\{context.env_name}} can be used only in display mode.",
      loc=None,
    )
  }
  context.parser.parse_array_environment({
    columns: None,
    array_stretch: None,
    hskip_before_and_after: false,
    cell_style: DisplayStyle,
    max_columns: Some(1),
    single_row: true,
    empty_single_row: true,
    auto_tag: Some(context.env_name == "equation"),
    leqno: context.parser.settings.leqno,
    add_jot: false,
    column_separation_type: None,
  })
}
