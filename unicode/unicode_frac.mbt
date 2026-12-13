///|
/// Delimiters span both rows of a barless binomial, but sit on the
/// fraction bar for a delimited fraction.
fn frac_block(
  numer : @katex.ParseNode,
  denom : @katex.ParseNode,
  has_bar_line : Bool,
  left : String?,
  right : String?,
  state : RenderState,
) -> Block {
  let child = state.fraction_child()
  let num = Block::from(render_node_internal(numer, child))
  let den = Block::from(render_node_internal(denom, child))
  let w = num.width().max(den.width())
  let delimited = left is Some(_) || right is Some(_)
  if !has_bar_line && delimited {
    let l = left.map_or("", render_delimiter)
    let r = right.map_or("", render_delimiter)
    let lines = [
      "\{l}\{center_text(num.render(), w)}\{r}",
      "\{l}\{center_text(den.render(), w)}\{r}",
    ]
    return {
      lines,
      width: w + display_width(l) + display_width(r),
      baseline: 0,
    }
  }
  let bar_w = w + 2
  let frac = if has_bar_line {
    let bar = Block::from(
      line_style_frac_bar(state.config.line_style).repeat(bar_w),
    )
    num.center(bar_w).above(bar).above(den.center(bar_w))
  } else {
    num.center(bar_w).above(den.center(bar_w))
  }
  let frac = { ..frac, baseline: num.height(), }
  guard delimited else { frac }
  wrap_delims(frac, left, right)
}

///|
/// Wrap a block with single-line delimiters aligned at its baseline row, so
/// that a delimiter beside a block fraction sits exactly on the fraction bar.
fn wrap_delims(block : Block, left : String?, right : String?) -> Block {
  let l = left.map_or(Block::empty(), d => Block::from(render_delimiter(d)))
  let r = right.map_or(Block::empty(), d => Block::from(render_delimiter(d)))
  l.beside(block).beside(r)
}
