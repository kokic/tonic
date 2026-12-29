///|
/// Origins are column centers or row baselines, increasing right/down. Keep
/// them fixed while measuring arrows so the result is independent of path order.
priv struct CdGridTrack {
  origin : Double
  before : Double
  after : Double
  extra : Double
}

///|
fn cd_grid_tracks(
  sizes : Array[(Double, Double)],
  separation : Double,
  gaps : Array[@katex.Measurement?],
  ctx : Context,
) -> Array[CdGridTrack] raise RenderError {
  let tracks : Array[CdGridTrack] = []
  for i, (before, after) in sizes {
    let origin = if i == 0 {
      0.0
    } else {
      let prev = tracks[i - 1]
      let gap = match gaps.get(i - 1) {
        Some(Some(value)) => measure(value, ctx)
        _ => 0.0
      }
      prev.origin + prev.after + (separation + gap).max(0) + before
    }
    tracks.push({ origin, before, after, extra: 0, })
  }
  tracks
}

///|
fn cd_grid_commit(tracks : Array[CdGridTrack]) -> Unit {
  for i = 0, offset = 0.0 {
    guard tracks.get(i) is Some(track) else { break }
    tracks[i] = { ..track, origin: track.origin + offset, extra: 0, }
    guard tracks.get(i + 1) is Some(next) else { break }
    let overlap = track.after + next.before - (next.origin - track.origin)
    continue i + 1, offset + track.extra.max(overlap)
  }
}

///|
fn cd_grid_reserve(
  tracks : Array[CdGridTrack],
  i : Int32,
  center : Double,
  size : Double,
) -> Unit {
  let track = tracks[i]
  let radius = size / 2 + 0.15
  tracks[i] = {
    ..track,
    before: track.before.max(track.origin - center + radius),
    after: track.after.max(center - track.origin + radius),
  }
}

///|
fn cd_grid_widen(
  tracks : Array[CdGridTrack],
  a : Int32,
  b : Int32,
  amount : Double,
) -> Unit {
  guard amount > 0 && a != b else { return }
  let step = amount / (a - b).abs().to_double()
  for i in a.min(b)..<a.max(b) {
    let track = tracks[i]
    tracks[i] = { ..track, extra: track.extra.max(step), }
  }
}

///|
fn cd_grid_item(box : Box, x : Double, down : Double) -> CdItem {
  { box, center: { x, y: (box.h - box.d) / 2 - down, }, }
}

///|
/// Clipped straight edge in grid coordinates (normal, along).
priv struct CdGridSide {
  normal : Double
  lo : Double
  hi : Double
}

///|
fn cd_grid_clearance(
  sides : Array[Array[CdGridSide]],
  tracks : Array[CdGridTrack],
  a : Int32,
  b : Int32,
  pos : Double,
  normal : Double,
  radius : Double,
  along : Double,
  half : Double,
) -> Unit {
  let gap = 0.32
  fn reserve(i : Int32, fraction : Double, sign : Double) -> Unit {
    guard fraction > 0 else { return }
    for side in sides[i] {
      if along + half + gap < side.lo ||
        along - half - gap > side.hi ||
        (normal - side.normal).abs() >= radius + gap {
        continue
      }
      // A label at t gains t of any increase away from the source,
      // and 1-t away from the target. Leave room for the tip as well.
      let shortfall = radius + gap - sign * (normal - side.normal)
      cd_grid_widen(tracks, a, b, shortfall / fraction.max(0.25))
    }
  }
  let direction = if a < b { 1.0 } else { -1.0 }
  reserve(a, pos, direction)
  reserve(b, 1 - pos, -direction)
}

///|
fn cd_grid(
  diagram : @katex.TikzDiagram,
  cells : Array[Array[Box]],
  labels : Array[Array[Box]],
  ctx : Context,
) -> Array[Array[CdItem]] raise RenderError {
  let options = diagram.options
  let ex = svg_metric("xHeight", ctx)
  let col_sep = match options.column_sep {
    Some(value) => measure(value, ctx)
    None => 2.4
  }
  let row_sep = match options.row_sep {
    Some(value) => measure(value, ctx)
    None => 1.8
  }
  let count = cells.fold(init=0, (n, line) => n.max(line.length()))
  let widths = Array::make(count, 0.0)
  let heights = cells.map(line => {
    for i, box in line {
      widths[i] = widths[i].max(box.w)
    }
    line.fold(init=(0.0, 0.0), (size, box) => {
      (size.0.max(box.h), size.1.max(box.d))
    })
  })
  let columns = cd_grid_tracks(
    widths.map(w => (w / 2, w / 2)),
    col_sep + (if options.cramped { 0.6 } else { 2 * ex }),
    diagram.column_gaps,
    ctx,
  )
  let rows = cd_grid_tracks(
    heights,
    row_sep + (if options.cramped { 0.6 } else { 1.7 * ex }),
    diagram.row_gaps,
    ctx,
  )
  fn cell(r : Int32, c : Int32) -> CdItem raise RenderError {
    guard cells.get(r) is Some(line) && line.get(c) is Some(box) else {
      raise Unsupported("Invalid tikzcd endpoint")
    }
    cd_grid_item(box, columns[c].origin, rows[r].origin)
  }
  let diagonals : Array[(Int32, Int32, Int32, Int32, Int32)] = []
  for i, arrow in diagram.arrows {
    guard arrow.source is Cell(r, c) &&
      arrow.target is Cell(s, d) &&
      labels[i].any(box => box.w > 0 || box.h + box.d > 0) else {
      continue
    }
    // Pullback marks use a diagonal phantom as a positioning guide, not
    // as a span to stretch. Centered phantom text still needs room.
    if arrow.style.phantom &&
      r != s &&
      c != d &&
      arrow.labels.all(label => label.pos != 0.5) {
      continue
    }
    if r != s && c != d && arrow.style.bend == 0 && !arrow.style.phantom {
      diagonals.push((i, r, c, s, d))
    }
    let curve = cd_curve(cell(r, c), cell(s, d), arrow, ctx)
    let dx = curve.end.x - curve.start.x
    let dy = curve.end.y - curve.start.y
    let length = @math.hypot(dx, dy)
    let (u, v) = (dx / length, dy / length)
    let spans : Array[(Double, Double)] = []
    let mut required = 0.0
    for j, label in arrow.labels {
      let box = labels[i][j]
      let item = cd_label(curve, label, box, ctx)
      if r == s {
        cd_grid_reserve(rows, r, -item.center.y, box.h + box.d)
      } else if c == d {
        cd_grid_reserve(columns, c, item.center.x, box.w)
      }
      // Project both edges relative to the nominal position. An explicit
      // compass side or shift need not be perpendicular to the shaft.
      let radius = if label.side is Marking {
        box.w / 2
      } else {
        (u.abs() * box.w + v.abs() * (box.h + box.d)) / 2
      }
      let offset = (item.center.x - curve.start.x) * u +
        (item.center.y - curve.start.y) * v -
        label.pos * length
      let back = radius - offset
      let ahead = radius + offset
      // Cap magnification at the near-start/end setting. Stretching a path
      // cannot separate labels pinned to its endpoints or to the same point.
      required = required
        .max((back + 0.38) / label.pos.max(0.25))
        .max((ahead + 0.38) / (1.0 - label.pos).max(0.25))
      for k, (prev_back, prev_ahead) in spans {
        let other = arrow.labels[k]
        if other.side == label.side && other.pos != label.pos {
          let delta = label.pos - other.pos
          let space = if delta > 0 {
            prev_ahead + back
          } else {
            ahead + prev_back
          }
          required = required.max((space + 0.25) / delta.abs().max(0.25))
        }
      }
      spans.push((back, ahead))
    }
    cd_grid_widen(columns, c, d, (required - length) * u.abs())
    cd_grid_widen(rows, r, s, (required - length) * v.abs())
  }
  cd_grid_commit(columns)
  cd_grid_commit(rows)
  // Fit upright labels to neighbouring shafts, then remeasure once: a
  // change of slope also moves the label along the other axis.
  for _ in 0..<2 {
    if diagonals.is_empty() {
      break
    }
    let vertical : Array[Array[CdGridSide]] = Array::makei(count, _ => [])
    let horizontal : Array[Array[CdGridSide]] = Array::makei(rows.length(), _ => {
      []
    })
    for arrow in diagram.arrows {
      guard arrow.source is Cell(r, c) &&
        arrow.target is Cell(s, d) &&
        (r == s || c == d) &&
        arrow.style.bend == 0 &&
        !arrow.style.phantom else {
        continue
      }
      let curve = cd_curve(cell(r, c), cell(s, d), arrow, ctx)
      let (a, b) = (curve.start, curve.end)
      if c == d {
        vertical[c].push({ normal: a.x, lo: -a.y.max(b.y), hi: -a.y.min(b.y), })
      } else {
        horizontal[r].push({ normal: -a.y, lo: a.x.min(b.x), hi: a.x.max(b.x), })
      }
    }
    for (i, r, c, s, d) in diagonals {
      let arrow = diagram.arrows[i]
      let curve = cd_curve(cell(r, c), cell(s, d), arrow, ctx)
      for j, label in arrow.labels {
        let box = labels[i][j]
        guard (box.w > 0 || box.h + box.d > 0) && !(label.side is Marking) else {
          continue
        }
        let item = cd_label(curve, label, box, ctx)
        let (x, y) = (item.center.x, -item.center.y)
        let (w, h) = (box.w / 2, (box.h + box.d) / 2)
        cd_grid_clearance(vertical, columns, c, d, label.pos, x, w, y, h)
        cd_grid_clearance(horizontal, rows, r, s, label.pos, y, h, x, w)
      }
    }
    if !columns.any(t => t.extra > 0) && !rows.any(t => t.extra > 0) {
      break
    }
    cd_grid_commit(columns)
    cd_grid_commit(rows)
  }
  cells.mapi((r, line) => line.mapi((c, _) => cell(r, c)))
}
