///|
test "size commands take one nonempty math argument" {
  inspect(
    @typst.render(@katex.parse("{\\small a,b}{\\large}")),
    content="text(size: #0.9em, a \\, b)",
  )
}

///|
test "brace annotations and opposite-side scripts" {
  inspect(
    @typst.render(@katex.parse("\\overbrace{a,b}^{n,m}_i + \\underbrace{x}_m^j")),
    content="overbrace(a \\, b, n \\, m)_i + underbrace(x, m)^j",
  )
}

///|
test "explicit math spaces survive, break hints do not add space" {
  inspect(
    @typst.render(@katex.parse("a\\ b~c\\space d\\allowbreak e\\nobreak f")),
    content="a space.nobreak b space.nobreak c space.nobreak d e f",
  )
}
