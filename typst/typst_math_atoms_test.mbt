///|
test "Typst joins only digits of the same math operand" {
  @test.assert_eq(
    @typst.render(@katex.parse("x_{123} \\frac{12.34}{567}")),
    "x_123 12.34 / 567",
  )
  @test.assert_eq(
    @typst.render(@katex.parse(".12. + 1{23}4 + 12^3 + 4_56")),
    ". 12 . + 1 23 4 + 1 2^3 + 4_5 6",
  )
}

///|
test "Typst literal math characters and distinct relation commands" {
  @test.assert_eq(
    @typst.render(@katex.parse("\"\\_\\char94 \\char126")),
    "\\\" \\_ \\^ \\~",
  )
  @test.assert_eq(
    @typst.render(@katex.parse("\\perp\\ncong\\bot≆\\models")),
    "⟂ ≇ ⊥ ≆ ⊨",
  )
}

///|
test "Typst empty scripts and operator limits" {
  @test.assert_eq(
    @typst.render(@katex.parse("{}^x x^{} {ab}_{}")),
    "zws^x x^() attach(a b, b: #[])",
  )
  @test.assert_eq(
    @typst.render(
      @katex.parse("\\intop_a \\intop\\limits_a \\intop\\nolimits_b"),
    ),
    "limits(∫)_a limits(∫, inline: #true)_a scripts(∫)_b",
  )
  @test.assert_eq(
    @typst.render(
      @katex.parse(
        "\\operatorname*{foo}\\limits_x \\limsup\\limits_x \\liminf_y",
      ),
    ),
    "limits(op(\"foo\"), inline: #true)_x limits(limsup, inline: #true)_x liminf_y",
  )
}
