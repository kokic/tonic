///|
test "Typst empty fraction and radical operands" {
  @test.assert_eq(
    @typst.render(
      @katex.parse("\\frac{}{} + \\sqrt{} + \\sqrt[]{} + \\binom{}{}"),
    ),
    "() / () + sqrt(#[]) + root(#[], #[]) + binom(#[], #[])",
  )
}

///|
test "Typst keeps ordinary delimiters inside fraction operands" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\frac{(x+y)}{(z)} + \\frac{2(x)}{b^2(y)}")),
    "((x + y)) / ((z)) + (2(x)) / (b^2(y))",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\frac{2[x]}{\\sqrt{y}}")),
    "(2[x]) / sqrt(y)",
  )
}

///|
test "Typst keeps following delimiters outside fractions" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\frac{a}{b}(x) + {\\tfrac{c}{d}}[y] + f(x)")),
    "a / b (x) + c / d [y] + f(x)",
  )
}
