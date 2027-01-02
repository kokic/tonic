///|
test "hbox in math preserves text and embedded math" {
  @test.assert_eq(
    @typst.render(@katex.parse("\\hbox{abc $x$}")),
    "#[#\"abc\u{a0}\"$x$]",
  )
}
