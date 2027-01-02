///|
test "color names follow CSS and separators stay inside the colored body" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\textcolor{CornflowerBlue}{a,b;c}")),
    "text(fill: #rgb(\"#6495ed\"), a \\, b \\; c)",
  )
  @test.assert_eq(@typst.render(@katex.parse("\\textcolor{RED}{}")), "")
}
