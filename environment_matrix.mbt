///|
fn matrix_column_count(body : Array[Array[ParseNode]]) -> Int32 {
  body.fold(init=0, (count, row) => count.max(row.length()))
}

///|
fn matrix_columns(count : Int32, alignment : String) -> Array[ArrayColumn] {
  Array::make(count, AlignColumn(alignment~, pre_gap=None, post_gap=None))
}

///|
fn array_with_columns(
  node : ParseNode,
  columns : Array[ArrayColumn],
) -> ParseNode raise ParseFailure {
  match node {
    Array(
      mode~,
      body~,
      add_jot~,
      array_stretch~,
      row_gaps~,
      hskip_before_and_after~,
      hlines_before_row~,
      column_separation_type~,
      tags~,
      auto_tags~,
      leqno~,
      ..
    ) =>
      Array(
        mode~,
        body~,
        add_jot~,
        array_stretch~,
        columns=Some(columns),
        row_gaps~,
        hskip_before_and_after~,
        hlines_before_row~,
        column_separation_type~,
        tags~,
        auto_tags~,
        leqno~,
      )
    _ => raise InternalInvariant(message="Expected matrix array")
  }
}

///|
fn matrix_delimiters(name : StringView) -> (String, String)? {
  match name {
    "pmatrix" => Some(("(", ")"))
    "bmatrix" => Some(("[", "]"))
    "Bmatrix" => Some(("\\{", "\\}"))
    "vmatrix" => Some(("|", "|"))
    "Vmatrix" => Some(("\\Vert", "\\Vert"))
    _ => None
  }
}

///|
fn matrix_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let (base_name, alignment) = match context.env_name {
    [.. base, '*'] =>
      (base, context.parser.parse_matrix_alignment().unwrap_or("c"))
    name => (name[:], "c")
  }
  let array = context.parser.parse_array_environment({
    columns: None,
    array_stretch: None,
    hskip_before_and_after: false,
    cell_style: TextStyle,
    max_columns: None,
    single_row: false,
    empty_single_row: false,
    auto_tag: None,
    leqno: false,
    add_jot: false,
    column_separation_type: None,
  })
  guard array is Array(body~, ..) else {
    raise InternalInvariant(message="Expected matrix array")
  }
  let columns = matrix_columns(matrix_column_count(body), alignment)
  let array = array_with_columns(array, columns)
  guard matrix_delimiters(base_name) is Some((left, right)) else { array }
  LeftRight(
    mode=context.parser.mode,
    body=[array],
    left~,
    right~,
    right_color=None,
  )
}

///|
fn smallmatrix_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let array = context.parser.parse_array_environment({
    columns: None,
    array_stretch: Some(0.5),
    hskip_before_and_after: false,
    cell_style: ScriptStyle,
    max_columns: None,
    single_row: false,
    empty_single_row: false,
    auto_tag: None,
    leqno: false,
    add_jot: false,
    column_separation_type: Some(SmallSeparation),
  })
  guard array is Array(body~, ..) else {
    raise InternalInvariant(message="Expected smallmatrix array")
  }
  array_with_columns(array, matrix_columns(matrix_column_count(body), "c"))
}
