///|
fn includegraphics_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\includegraphics"],
    1,
    num_optional_args=1,
    arg_types=[RawArg, UrlArg],
    handler=includegraphics_handler,
  )
}

///|
fn graphics_size(text : StringView) -> Measurement raise ParseFailure {
  match parse_size_measurement(text, bare_unit="bp") {
    Measured(size) => size
    InvalidUnit(unit) =>
      raise InvalidArgument(
        message="Invalid unit: '\{unit}' in \\includegraphics.",
        loc=None,
      )
    InvalidSize =>
      raise InvalidArgument(
        message="Invalid size: '\{text}' in \\includegraphics",
        loc=None,
      )
  }
}

///|
fn graphics_default_alt(src : String) -> String {
  let tail = src.rev_after("/").unwrap_or(src[:])
  let name = tail.rev_after("\\").unwrap_or(tail)
  name.rev_before(".").unwrap_or("").to_owned()
}

///|
fn includegraphics_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let options = match opt_args {
    [Some(Raw(string=value, ..)), ..] => value
    [Some(_), ..] =>
      raise InternalInvariant(message="Expected raw graphics options")
    _ => ""
  }
  let mut width = { number: 0.0, unit: "em", }
  let mut height = { number: 0.9, unit: "em", }
  let mut totalheight = { number: 0.0, unit: "em", }
  let mut alt : StringView = ""
  for item in options.split(",") {
    guard item.split_once("=") is Some((key, value)) && !value.contains("=") else {
      continue
    }
    let key = key.trim(chars=" \t\n\r")
    let value = value.trim(chars=" \t\n\r")
    match key {
      "alt" => alt = value
      "width" => width = graphics_size(value)
      "height" => height = graphics_size(value)
      "totalheight" => totalheight = graphics_size(value)
      _ =>
        raise InvalidArgument(
          message="Invalid key: '\{key}' in \\includegraphics.",
          loc=None,
        )
    }
  }
  guard require_function_arg(args, 0, context.func_name) is Url(url=src, ..) else {
    raise InternalInvariant(
      message="Expected URL argument for \\includegraphics",
    )
  }
  let alt = if alt.is_empty() {
    graphics_default_alt(src)
  } else {
    alt.to_owned()
  }
  if context.parser.is_trusted(
      UrlTrust(command="\\includegraphics", url=src, protocol=None),
    ) {
    IncludeGraphics(
      mode=context.parser.mode,
      alt~,
      width~,
      height~,
      totalheight~,
      src~,
    )
  } else {
    TextOrd(mode=Text, loc=None, text=alt)
  }
}
