///|
fn build_expression(
  nodes : Array[@katex.ParseNode],
  options : Options,
  real_group~ : Bool = true,
  root~ : Bool = false,
  surrounding_left~ : String = "leftmost",
  surrounding_right~ : String = "rightmost",
) -> Array[HtmlNode] {
  let groups : Array[HtmlNode] = []
  for node in nodes {
    let output = build_node(node, options)
    if output.kind == "fragment" {
      for child in output.children {
        groups.push(child)
      }
    } else {
      groups.push(output)
    }
  }
  try_combine_chars(groups)
  guard real_group else { groups }
  space_expression(
    groups,
    options,
    root~,
    surrounding_left~,
    surrounding_right~,
  )
  groups
}

///|
priv struct GluePosition {
  parent : Array[HtmlNode]
  index : Int32
  container : Options
}

///|
fn space_expression(
  groups : Array[HtmlNode],
  options : Options,
  root~ : Bool = false,
  surrounding_left~ : String = "leftmost",
  surrounding_right~ : String = "rightmost",
) -> Unit {
  let gaps : Array[(HtmlNode, HtmlNode, Options, GluePosition)] = []
  let mut previous = make_span([surrounding_left], [])
  let mut previous_size = options.size
  fn visit(node : HtmlNode, current : Options, pos : GluePosition) -> Unit {
    let active = node.sizing.map_or(current, pair => pair.0)
    if node.is_transparent() {
      // Only the gap before the first atom crosses this wrapper's boundary.
      let start = gaps.length()
      for i, child in node.children {
        if gaps.length() == start {
          visit(child, active, pos)
        } else {
          visit(child, active, {
            parent: node.children,
            index: i,
            container: active,
          })
        }
      }
    } else if !node.has_class("mspace") {
      cancel_binary(previous, node)
      // The atoms' shared size (or the real group's size at a transition)
      // determines the gap. Its DOM position only determines the CSS em.
      let shared = if previous_size == active.size { active } else { options }
      gaps.push((previous, node, shared, pos))
      previous = node
      previous_size = active.size
    } else if root && node.has_class("katex-newline") {
      previous = make_span(["leftmost"], [])
    }
  }
  for i, node in groups {
    visit(node, options, { parent: groups, index: i, container: options, })
  }
  visit(make_span([surrounding_right], []), options, {
    parent: groups,
    index: groups.length(),
    container: options,
  })
  // A later atom can cancel an earlier mbin. Insert in reverse to keep indices valid.
  for i = gaps.length() - 1; i >= 0; i = i - 1 {
    let (left, right, shared, pos) = gaps[i]
    if implicit_glue(left, right, shared) is Some(glue) {
      if shared.size != pos.container.size {
        apply_sizing(glue, shared, pos.container)
      }
      pos.parent.insert(pos.index, glue)
    }
  }
}

///|
fn node_class(node : HtmlNode) -> String {
  node.classes.get(0).unwrap_or("")
}

///|
fn cancel_binary(previous : HtmlNode, node : HtmlNode) -> Unit {
  let prev_type = node_class(previous)
  let current_type = node_class(node)
  let right_cancels = match current_type {
    "rightmost" | "mrel" | "mclose" | "mpunct" => true
    _ => false
  }
  let left_cancels = match prev_type {
    "leftmost" | "mbin" | "mopen" | "mrel" | "mop" | "mpunct" => true
    _ => false
  }
  if prev_type == "mbin" && right_cancels {
    previous.classes[0] = "mord"
  } else if current_type == "mbin" && left_cancels {
    node.classes[0] = "mord"
  }
}

///|
fn implicit_glue(
  previous : HtmlNode,
  node : HtmlNode,
  options : Options,
) -> HtmlNode? {
  let amount = @backend.math_spacing(
    node_class(previous),
    node_class(node),
    node.has_class("mtight"),
    { thin: "3", operator: "3", medium: "4", thick: "5", },
  )
  amount.map(amount => {
    make_glue(
      {
        number: match amount {
          "3" => 3.0
          "4" => 4.0
          _ => 5.0
        },
        unit: "mu",
      },
      options,
    )
  })
}
