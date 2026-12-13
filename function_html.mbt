///|
fn html_data_attributes(value : String) -> HtmlAttributes raise ParseFailure {
  let attributes : Map[String, String] = Map([])
  for item in value.split(",") {
    guard item.split_once("=") is Some((key, data_value)) else {
      raise InvalidArgument(
        message="\\htmlData key/value '\{item}' missing equals sign",
        loc=None,
      )
    }
    let key = key.trim(chars=" \t\n\r")
    attributes[html_attribute_name("data-\{key}")] = data_value.to_owned()
  }
  HtmlAttributes(attributes)
}

///|
fn html_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\htmlClass", "\\htmlId", "\\htmlStyle", "\\htmlData"],
    2,
    arg_types=[RawArg, OriginalArg],
    allowed_in_text=true,
    handler=html_handler,
  )
}

///|
fn html_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  guard require_function_arg(args, 0, context.func_name)
    is Raw(string=value, ..) else {
    raise InternalInvariant(
      message="Expected raw argument for \{context.func_name}",
    )
  }
  context.report_nonstrict(
    "htmlExtension", "HTML extension is disabled on strict mode",
  )
  let (trust_context, attributes) : (TrustContext, HtmlAttributes) = match
    context.func_name {
    "\\htmlClass" =>
      (HtmlClass(class=value), HtmlAttributes({ "class": value }))
    "\\htmlId" => (HtmlId(id=value), HtmlAttributes({ "id": value }))
    "\\htmlStyle" =>
      (HtmlStyle(style=value), HtmlAttributes({ "style": value }))
    "\\htmlData" => {
      let attributes = html_data_attributes(value)
      // A trust callback receives a mutable map, not the AST's backing map.
      (HtmlData(attributes=attributes.0.copy()), attributes)
    }
    _ => raise InternalInvariant(message="Unrecognized html command")
  }
  let body = ord_argument(require_function_arg(args, 1, context.func_name))
  if context.parser.is_trusted(trust_context) {
    Html(mode=context.parser.mode, tag=Span, attributes~, body~)
  } else {
    OrdGroup(mode=context.parser.mode, loc=None, body~, semisimple=false)
  }
}
