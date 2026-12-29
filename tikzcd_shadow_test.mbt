///|
test "tikzcd shadows registered arrows and separators only inside the diagram" {
  let settings = @katex-parser.Settings::make(dynamic_macros={
    "\\ar": _ => Text("X"),
    "\\sep": _ => Text("Y"),
  })
  let source =
    #|\begin{tikzcd}[ampersand replacement=\sep]A\ar[r]\sep B\end{tikzcd}\ar\sep
  guard @katex-parser.parse(source, settings~)
    is [TikzCd(diagram~, ..), MathOrd(text="X", ..), MathOrd(text="Y", ..)] else {
    fail("expected both registered macros after the diagram")
  }
  assert_eq(diagram.cells[0].length(), 2)
  guard diagram.arrows is [{ target: Cell(0, 1), .. }] else {
    fail("expected one arrow into the second cell")
  }
}

///|
test "tikzcd shadows a builtin separator and restores outer definitions" {
  let source =
    #|\def\rar{X}\begin{tikzcd}[ampersand replacement=\alef]A\rar\alef B\end{tikzcd}\rar\alef
  guard @katex-parser.parse(source)
    is [
      TikzCd(diagram~, ..),
      MathOrd(text="X", ..),
      TextOrd(text="\\aleph", ..),
    ] else {
    fail("expected the original shorthand and builtin after the diagram")
  }
  assert_eq(diagram.cells[0].length(), 2)
  assert_eq(diagram.arrows.length(), 1)
}
