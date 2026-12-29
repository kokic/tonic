///|
test "tikzcd combines arrow shifts independently on each axis" {
  let source =
    #|\begin{tikzcd}
    #|  A \ar[r,shift left=1ex,shift right=1ex,yshift=1ex,yshift=-1ex]
    #|    \ar[r,shift left=2,xshift=1pt,yshift=1ex,shift right,xshift=2pt,yshift=.5ex]
    #|    \ar[r,xshift=0,xshift=1ex,xshift=0pt] & B
    #|\end{tikzcd}
  guard @katex-parser.parse(source) is [@katex-parser.TikzCd(diagram~, ..)] else {
    fail("expected a diagram")
  }
  let arrows = diagram.arrows
  assert_eq(arrows[0].style.shift, None)
  assert_eq(arrows[0].style.yshift, None)
  assert_eq(arrows[1].style.shift, Some({ number: 0.56, unit: "ex", }))
  assert_eq(arrows[1].style.xshift, Some({ number: 3, unit: "pt", }))
  assert_eq(arrows[1].style.yshift, Some({ number: 1.5, unit: "ex", }))
  assert_eq(arrows[2].style.xshift, Some({ number: 1, unit: "ex", }))
}

///|
test "tikzcd reports a mixed-unit shift at the conflicting option" {
  let prefix = "\\begin{tikzcd} A \\ar[r,shift left,"
  let source = prefix + "shift right=1pt] & B \\end{tikzcd}"
  try @katex-parser.parse(source) catch {
    @katex-parser.InvalidArgument(loc=Some(loc), ..) =>
      assert_eq(loc.start, prefix.length())
    e => raise e
  } noraise {
    _ => fail("silently dropped a shift")
  }
}
