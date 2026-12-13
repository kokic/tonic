///|
fn infix_side_group(mode : Mode, body : Array[ParseNode]) -> ParseNode {
  match body {
    [group] if group is OrdGroup(..) => group
    _ => OrdGroup(mode~, loc=None, body~, semisimple=false)
  }
}

///|
fn Parser::handle_infix_nodes(
  self : Parser,
  body : Array[ParseNode],
) -> Array[ParseNode] raise ParseFailure {
  let mut infix : (Int32, String)? = None
  for index, node in body {
    guard node is Infix(replace_with~, loc~, ..) else { continue }
    guard infix is None else {
      raise InvalidArgument(message="only one infix operator per group", loc~)
    }
    infix = Some((index, replace_with))
  }
  guard infix is Some((index, func_name)) else { return body }
  let numer = infix_side_group(self.mode, body[:index].to_owned())
  let denom = infix_side_group(self.mode, body[index + 1:].to_owned())
  let args = if func_name == "\\\\abovefrac" {
    [numer, body[index], denom]
  } else {
    [numer, denom]
  }
  let handler = self.function_registry.get(func_name).bind(spec => spec.handler)
  let context : FunctionContext = {
    parser: self,
    func_name,
    token: None,
    break_on_token_text: None,
  }
  [context.call(handler, args, [])]
}
