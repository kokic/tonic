///|
test "tikzcd caps explicit lengths, not the assembled diagram" {
  let source =
    #|\begin{tikzcd}[column sep=10000em]
    #| \rule{10000em}{1em} \ar[r, xshift=-10000em, "\rule{10000em}{1em}"{inner sep=10000em, yshift=10000em}] & B
    #|\end{tikzcd}
  let nodes = @katex.parse(source)
  let limited = @html.render_with_tikzcd(
    nodes,
    config=@html.RenderConfig::make(max_size=1),
  )
  let expected = @katex.parse(source.replace_all(old="10000em", new="1em"))
  assert_true(limited.contains("<svg"))
  assert_eq(limited, @html.render_with_tikzcd(expected))
  assert_true(@svg.render_fragment(nodes).width > 10000)
}

///|
test "tikzcd respects the minimum fraction rule thickness" {
  let html = @html.render_with_tikzcd(
    @katex.parse("\\begin{tikzcd}\\frac{a}{b}\\end{tikzcd}"),
    config=@html.RenderConfig::make(min_rule_thickness=0.125),
  )
  let rule = html.after("<rect ").unwrap().before(">").unwrap()
  assert_true(rule.contains("height=\"125\""))
}

///|
test "tikzcd protects tall delimiter viewports from KaTeX CSS" {
  let source =
    #|\begin{tikzcd}\begin{pmatrix}a\\b\\c\\d\end{pmatrix}\end{tikzcd}
  let html = @html.render_with_tikzcd(@katex.parse(source))
  guard html.split("<svg ").collect() is [_, _, left, right] else {
    fail("expected an inline diagram and two delimiter extenders")
  }
  for part in [left, right] {
    let tag = part.before(">").unwrap()
    let style = tag.after("style=\"").unwrap().before("\"").unwrap()
    assert_true(style.contains("position:static"))
    for key in ["width", "height"] {
      let size = tag.after("\{key}=\"").unwrap().before("\"").unwrap()
      assert_true(style.contains("\{key}:\{size}px"))
    }
  }
}
