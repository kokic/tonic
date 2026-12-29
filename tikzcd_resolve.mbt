///|
/// All cells exist before any paths are drawn. A named label, in contrast,
/// acquires a position only when its path is drawn.
fn tikz_resolve(
  parser : Parser,
  options : TikzOptions,
  cells : Array[Array[Array[ParseNode]]],
  row_gaps : Array[Measurement?],
  column_gaps : Array[Measurement?],
  aliases : Map[String, (Int32, Int32)],
  arrows : Array[TikzPending],
) -> ParseNode raise ParseFailure {
  let names : Map[String, TikzEndpoint] = Map([])
  for name, (row, col) in aliases {
    names[name] = Cell(row, col)
  }
  let arrows = arrows.mapi((index, pending) => {
    let { row, col, options: spec, quotes, loc, } = pending
    fn resolve(endpoint : TikzRef) -> TikzEndpoint raise ParseFailure {
      let (r, c) = match endpoint {
        Relative(dr, dc) => (row + dr, col + dc)
        Absolute(r, c) => (r, c)
        Named(name) => {
          guard names.get(name) is Some(endpoint) else {
            raise InvalidArgument(
              message="Unknown tikzcd endpoint: \{name}",
              loc~,
            )
          }
          return endpoint
        }
      }
      guard cells.get(r) is Some(line) && c >= 0 && c < line.length() else {
        raise InvalidArgument(
          message="No tikzcd cell at row \{r + 1}, column \{c + 1}",
          loc~,
        )
      }
      Cell(r, c)
    }
    let source = resolve(spec.source)
    let target = resolve(spec.target)
    guard source != target else {
      raise InvalidArgument(
        message="A tikzcd arrow needs distinct endpoints",
        loc~,
      )
    }
    // Delay expansion until all cell groups have closed: a global definition
    // in a label can affect later labels and the outer input, not the matrix.
    let labels = quotes.mapi((i, quote) => {
      let (name, label) = tikz_quoted_label(parser, quote, spec)
      if name is Some(name) {
        guard !names.contains(name) else {
          raise InvalidArgument(message="Duplicate tikzcd name: \{name}", loc~)
        }
        names[name] = Label(index, i)
      }
      label
    })
    TikzArrow::{ source, target, style: spec.style, labels, }
  })
  TikzCd(mode=Math, diagram={ options, cells, row_gaps, column_gaps, arrows, })
}
