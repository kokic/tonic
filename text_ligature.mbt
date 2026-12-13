///|
fn form_text_ligatures(body : Array[ParseNode]) -> Array[ParseNode] {
  let output : Array[ParseNode] = []
  fn merge(first : SourceLocation?, last : SourceLocation?, text : String) {
    let loc = match (first, last) {
      (Some(start), Some(end)) if start.input == end.input =>
        Some(SourceLocation::range(start, end))
      _ => None
    }
    output.push(TextOrd(mode=Text, loc~, text~))
  }
  for rest = body[:] {
    match rest {
      [
        TextOrd(text="-", loc=first, ..),
        TextOrd(text="-", ..),
        TextOrd(text="-", loc=last, ..),
        .. tail,
      ] => {
        merge(first, last, "---")
        continue tail
      }
      [
        TextOrd(text=left, loc=first, ..),
        TextOrd(text=right, loc=last, ..),
        .. tail,
      ] if left is ("-" | "'" | "`") && left == right => {
        merge(first, last, left + right)
        continue tail
      }
      [node, .. tail] => {
        output.push(node)
        continue tail
      }
      [] => break output
    }
  }
}
