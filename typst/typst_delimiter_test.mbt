///|
test "delimiter aliases and unmatched fences are literal Typst glyphs" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\left< x \\middle\\lparen y \\right|")),
    "lr(\\⟨ x mid(\\() y |)",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\left\\lbrace x \\right\\gt")),
    "lr(\\{ x \\⟩)",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\left. x \\middle| y \\right.")),
    "lr(x mid(∣) y)",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\big\\lceil x \\big.")),
    "lr(size: #1.2em, \\⌈) x",
  )
}
