///|
test "cancellation strokes and argument separators" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\cancel{x}\\bcancel{y}\\xcancel{z}\\sout{a}")),
    "cancel(x) cancel(y, inverted: #true) cancel(z, cross: #true) cancel(a, angle: #90deg)",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\bcancel{a,b;c:d}")),
    "cancel(a \\, b \\; c \\: d, inverted: #true)",
  )
  @test.assert_eq(@typst.render(@katex.parse("\\xcancel{}")), "")
}
