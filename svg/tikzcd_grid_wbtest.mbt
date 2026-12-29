///|
test "tikzcd keeps an upright diagonal label inside neighbouring shafts" {
  let ctx : Context = Default::default()
  let square =
    #|\begin{tikzcd}
    #| A\ar[DIAGONAL,"{g_1\circ g_2\circ g_3\circ g_4}"SWAP]\ar[r,"f"]\ar[d,"g"'] & B\ar[d,"h"] \\
    #| C\ar[r,"k"'] & D
    #|\end{tikzcd}
  let compact =
    #|\begin{tikzcd}[row sep=small]
    #| A\ar[DIAGONAL,"{\frac{a+b}{c+d}\circ h_1\circ h_2}"SWAP{draw}]\ar[r]\ar[d] & B\ar[d] \\
    #| C\ar[r] & D
    #|\end{tikzcd}
  for template in [square, compact] {
    for direction in ["dr", "from=1-2,to=2-1"] {
      for swap in ["", "'"] {
        let source = template
          .replace(old="DIAGONAL", new=direction)
          .replace(old="SWAP", new=swap)
        guard @katex.parse(source) is [@katex.TikzCd(diagram~, ..)] else {
          fail("expected diagram")
        }
        let cells = diagram.cells.map(line => {
          line.map(body => expression(body, ctx))
        })
        let labels = diagram.arrows.map(arrow => {
          arrow.labels.map(label => cd_label_box(label, arrow.style, ctx))
        })
        let grid = cd_grid(diagram, cells, labels, ctx)
        let arrow = diagram.arrows[0]
        guard arrow.source is Cell(r, c) && arrow.target is Cell(s, d) else {
          fail("expected cell endpoints")
        }
        let curve = cd_curve(grid[r][c], grid[s][d], arrow, ctx)
        let box = labels[0][0]
        let item = cd_label(curve, arrow.labels[0], box, ctx)
        let axis = svg_metric("axisHeight", ctx)
        assert_true(item.center.x - box.w / 2 > grid[0][0].center.x + 0.1)
        assert_true(item.center.x + box.w / 2 < grid[0][1].center.x - 0.1)
        assert_true(
          item.center.y + (box.h + box.d) / 2 <
          grid[0][0].baseline() + axis - 0.1,
        )
        assert_true(
          item.center.y - (box.h + box.d) / 2 >
          grid[1][0].baseline() + axis + 0.1,
        )
      }
    }
  }
}
