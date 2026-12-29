///|
test "tikzcd evaluates labels outside the cell's local group" {
  let source =
    #|\def\f{X}\begin{tikzcd}\def\f{Y}\f \ar[r,"\f"] & B\end{tikzcd}
  guard @katex-parser.parse(source) is [TikzCd(diagram~, ..)] else {
    fail("expected diagram")
  }
  assert_true(diagram.cells[0][0] is [MathOrd(text="Y", ..)])
  assert_true(diagram.arrows[0].labels[0].body is [MathOrd(text="X", ..)])
}

///|
test "tikzcd evaluates labels in path order after the last cell" {
  let source =
    #|\def\f{X}\begin{tikzcd}A \ar[r,"\gdef\f{Z}\f","\def\f{Y}\f"] & \f \ar[l,"\f"]\end{tikzcd}\f
  guard @katex-parser.parse(source)
    is [TikzCd(diagram~, ..), MathOrd(text="Z", ..)] else {
    fail("expected global label definition after the diagram")
  }
  assert_true(diagram.cells[0][1] is [MathOrd(text="X", ..)])
  assert_true(diagram.arrows[0].labels[0].body is [MathOrd(text="Z", ..)])
  assert_true(diagram.arrows[0].labels[1].body is [MathOrd(text="Y", ..)])
  assert_true(diagram.arrows[1].labels[0].body is [MathOrd(text="Z", ..)])
}

///|
test "tikzcd keeps raw macro arguments within a deferred label" {
  let source =
    #|\begin{tikzcd} A \ar[r, "\let\f="]x & B \end{tikzcd}
  try @katex-parser.parse(source) catch {
    @katex-parser.ExpectedToken(actual={ loc: Some(loc), .. }, ..) =>
      assert_eq(source[loc.start:loc.end].to_owned(), "\"")
    e => raise e
  } noraise {
    _ => fail("macro consumed material after a closing quote")
  }
}

///|
test "tikzcd locates missing arguments at the braced label boundary" {
  let prefix = "\\begin{tikzcd}A \\ar{r}{\\frac"
  try @katex-parser.parse(prefix + "} & B\\end{tikzcd}") catch {
    @katex-parser.InvalidArgument(loc=Some(loc), ..) =>
      assert_eq(loc.start, prefix.length())
    e => raise e
  } noraise {
    _ => fail("expected a missing argument")
  }
}

///|
test "tikzcd labels share the expansion budget" {
  let source =
    #|\def\f{X}\begin{tikzcd}A \ar[r,"\f","\f"] & \f\end{tikzcd}
  let settings = @katex-parser.Settings::make(max_expand=2)
  try @katex-parser.parse(source, settings~) catch {
    @katex-parser.TooManyExpansions(limit=2) => ()
    e => raise e
  } noraise {
    _ => fail("expected a shared expansion limit")
  }
}

///|
test "tikzcd combines repeated label offsets" {
  let source =
    #|\begin{tikzcd}A\ar[r,"f"{xshift=4pt,xshift=-4pt,yshift=4pt,yshift=-4pt}] & B\end{tikzcd}
  guard @katex-parser.parse(source) is [TikzCd(diagram~, ..)] else {
    fail("expected diagram")
  }
  assert_true(diagram.arrows[0].labels is [{ xshift: None, yshift: None, .. }])
}

///|
test "tikzcd labels forbid nested diagrams" {
  let nested =
    #|\begin{tikzcd}A \ar[r,"\begin{tikzcd}C\end{tikzcd}"] & B\end{tikzcd}
  try @katex-parser.parse(nested) catch {
    @katex-parser.InvalidArgument(
      message="Nested tikzcd diagrams are not supported",
      loc=Some(loc),
    ) => assert_eq(nested[loc.start:loc.end].to_owned(), "C")
    e => raise e
  } noraise {
    _ => fail("expected a nested diagram error")
  }
}
