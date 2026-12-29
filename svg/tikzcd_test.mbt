///|
test "tikzcd renders a square with grouped labels and a dashed diagonal" {
  let source =
    #|\begin{tikzcd}
    #|  A \arrow[r, "{(f,g)}", "h"'] \ar[d] \arrow[dr, dashed, bend left] & B \ar[d] \\
    #|  C \ar[r] & D
    #|\end{tikzcd}
  let nodes = @katex.parse(source)
  guard nodes is [@katex.TikzCd(diagram~, ..)] else {
    fail("expected a diagram")
  }
  assert_eq(diagram.arrows.length(), 5)
  guard diagram.arrows[0].labels is [upper, lower] else {
    fail("expected two labels")
  }
  assert_eq(upper.side, @katex.Left)
  assert_eq(lower.side, @katex.Right)
  assert_eq(diagram.arrows[2].target, @katex.Cell(1, 1))
  assert_true(@svg.render(nodes).contains("stroke-dasharray"))
}

///|
test "tikzcd widens the default column gap for long labels" {
  fn width(source : String) -> Double raise {
    @svg.render_fragment(@katex.parse(source)).width
  }
  let label = "f_1 + f_2 + f_3 + f_4 + f_5"
  let diagram = "\\begin{tikzcd} A \\arrow[r, \"\{label}\"] & B \\end{tikzcd}"
  let gap = width(diagram) - width("A") - width("B")
  assert_true(gap > width("\\scriptstyle " + label))
  let phantom =
    #|\begin{tikzcd} A \ar[r, phantom, "\text{isomorphic}"] & B \end{tikzcd}
  assert_true(
    width(phantom) - width("A") - width("B") > width("\\text{isomorphic}"),
  )
}

///|
test "tikzcd resolves named coordinates and local label positions" {
  let source =
    #|\begin{tikzcd}
    #| A \ar[r, ""{name=0, anchor=center, inner sep=0}, "f" near start, midway] & B \\
    #| C \ar[r, ""{name=1, anchor=center, inner sep=0}] & D
    #| \ar[Rightarrow, from=0, to=1, "\alpha"]
    #|\end{tikzcd}
  let nodes = @katex.parse(source)
  guard nodes is [@katex.TikzCd(diagram~, ..)] else {
    fail("expected a diagram")
  }
  assert_eq(diagram.arrows[0].labels[1].pos, 0.25)
  assert_eq(diagram.arrows[2].source, @katex.Label(0, 0))
  assert_eq(diagram.arrows[2].target, @katex.Label(1, 0))
  ignore(@svg.render(nodes))
}

///|
test "tikzcd keeps raw macro arguments within their quoted label" {
  let source =
    #|\begin{tikzcd} A \ar[r, "\let\f="]x} & B \end{tikzcd}
  try @katex.parse(source) catch {
    @katex.ExpectedToken(actual={ loc: Some(loc), .. }, ..) =>
      assert_eq(source[loc.start:loc.end].to_owned(), "\"")
    e => raise e
  } noraise {
    _ => fail("macro consumed material after a closing quote")
  }
}

///|
test "tikzcd rejects missing endpoints and unclosed label groups" {
  for target in ["rr", "to=missing"] {
    let source = "\\begin{tikzcd} A \\arrow[\{target}] & B \\end{tikzcd}"
    try @katex.parse(source) catch {
      @katex.InvalidArgument(loc=Some(_), ..) => ()
      e => raise e
    } noraise {
      _ => fail("accepted invalid target: \{target}")
    }
  }
  let malformed =
    #|\begin{tikzcd} A \arrow[r, "{(f,g)"] & B \end{tikzcd}
  try @katex.parse(malformed) catch {
    @katex.InvalidArgument(..) | @katex.ExpectedToken(..) => ()
    e => raise e
  } noraise {
    _ => fail("accepted unclosed label group")
  }
}
