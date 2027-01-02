///|
test "extensible arrows omit empty labels" {
  inspect(
    @typst.render(@katex.parse("\\xleftarrow[b]{} \\xtofrom[]{a} \\xlongequal{}")),
    content="attach(stretch(arrow.l), b: b) attach(stretch(arrows.rl), t: a) stretch(=)",
  )
}
