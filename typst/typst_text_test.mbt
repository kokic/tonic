///|
test "text punctuation and nested text containers stay in text mode" {
  @test.assert_eq(@typst.render(@katex.parse("\\text{a-b*|}")), "\"a-b*|\"")
  @test.assert_eq(
    @typst.render(@katex.parse("\\text{\\hbox{a-b}\\textcolor{red}{c d $x$}}")),
    "#[#\"a-b\"#text(fill: rgb(\"#ff0000\"))[#\"c\u{a0}d\u{a0}\"$x$]]",
  )
}

///|
test "math font commands distinguish upright and italic variants" {
  @test.assert_eq(
    @typst.render(
      @katex.parse("\\mathbf{x}\\boldsymbol{x}\\mathsf{x}\\mathsfit{x}"),
    ),
    "bold(upright(x)) bold(x) sans(upright(x)) italic(sans(x))",
  )
  @test.assert_eq(@typst.render(@katex.parse("\\mathbf{}\\mathit{}")), "")
}
