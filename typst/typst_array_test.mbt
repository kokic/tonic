///|
test "table preserves short rows and dashed column boundaries" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\begin{array}{c:c}a\\\\b&c\\end{array}")),
    (
      #|#table(
      #|  columns: 2,
      #|  align: center,
      #|  stroke: none,
      #|  [$a$], table.vline(stroke: (thickness: 0.5pt, dash: (2pt, 1pt))), [],
      #|  [$b$], [$c$],
      #|)
    ),
  )
}

///|
test "rcases uses the native right brace" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\begin{rcases}a&b\\\\c&d\\end{rcases}")),
    "cases(a & b, c & d, reverse: #true)",
  )
}

///|
test "smallmatrix preserves multiple columns" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\begin{smallmatrix}a&b\\\\c&d\\end{smallmatrix}")),
    "mat(a, b; c, d, delim: #none)",
  )
}
