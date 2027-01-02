///|
test "phantom dimensions and invisible middle" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\left. x \\middle. y \\right.")),
    "x y",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\phantom{x,y}\\phantom{}\\hphantom{y}")),
    "std.hide(x \\, y) #[] #context h(measure($y$).width)",
  )
}

///|
test "Typst length literals" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\rule{18mu}{1sp}")),
    "class(\"normal\", #context rect(width: 1em, height: 0.0000152587890625pt, fill: text.fill))",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\kern1pc\\kern1bp\\kern1px")),
    "#h(12pt) #h(1.00375pt) #h(1.00375pt)",
  )
}
