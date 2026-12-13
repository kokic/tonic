///|
fn href_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\href"],
    2,
    arg_types=[UrlArg, OriginalArg],
    allowed_in_text=true,
    handler=href_handler,
  )
}

///|
fn url_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\url"],
    1,
    arg_types=[UrlArg],
    allowed_in_text=true,
    handler=url_handler,
  )
}

///|
fn href_argument(
  args : Array[ParseNode],
  index : Int32,
  func_name : String,
) -> String raise ParseFailure {
  guard require_function_arg(args, index, func_name) is Url(url~, ..) else {
    raise InternalInvariant(message="Expected URL argument for \{func_name}")
  }
  url
}

///|
fn href_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let href = href_argument(args, 0, context.func_name)
  let body = require_function_arg(args, 1, context.func_name)
  context.wrap_href("\\href", href, body)
}

///|
fn url_handler(
  context : FunctionContext,
  args : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let href = href_argument(args, 0, context.func_name)
  let chars = [
    for ch in href => {
      TextOrd(
        mode=Text,
        loc=None,
        text=if ch == '~' { "\\textasciitilde" } else { ch.to_string() },
      )
    }
  ]
  let body = ParseNode::Text(
    mode=context.parser.mode,
    font="\\texttt",
    body=chars,
  )
  context.wrap_href("\\url", href, body)
}

///|
fn FunctionContext::wrap_href(
  self : FunctionContext,
  command : String,
  href : String,
  body : ParseNode,
) -> ParseNode {
  let trust = UrlTrust(command~, url=href, protocol=None)
  guard self.parser.is_trusted(trust) else { return body }
  Href(mode=self.parser.mode, href~, body=ord_argument(body))
}
