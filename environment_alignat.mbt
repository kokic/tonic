///|
fn alignat_pair_count(arg : ParseNode) -> Int32 raise ParseFailure {
  let builder = StringBuilder()
  for node in ord_argument(arg) {
    guard node is (MathOrd(text~, ..) | TextOrd(text~, ..) | Atom(text~, ..)) else {
      raise InvalidArgument(message="Invalid alignment column count", loc=None)
    }
    builder.write_string(text)
  }
  guard parse_argument_count(builder.to_string()) is Some(count) else {
    raise InvalidArgument(message="Invalid alignment column count", loc=None)
  }
  count
}

///|
fn alignat_environment_handler(
  context : EnvironmentContext,
  args : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  alignment_display_mode(context, "alignedat")
  let pairs = alignat_pair_count(
    require_function_arg(args, 0, "\\begin{\{context.env_name}}"),
  )
  let auto_tag = match context.env_name {
    "alignat" => Some(true)
    "alignat*" => Some(false)
    _ => None
  }
  parse_alignment(
    context,
    aligned=false,
    max_columns=Some(pairs * 2),
    auto_tag~,
  )
}
