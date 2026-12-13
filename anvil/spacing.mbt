///|
/// TeX math spacing rules. Based on KaTeX spacingData.ts and TeXbook Ch.18.
///
/// This module provides backend-agnostic spacing logic: 8x8 atom spacing tables,
/// bin atom cancellation, and a join helper. Concrete space representations are
/// supplied via `SpacingSpec`.

///|
/// Concrete space representations for a rendering backend.
/// Different backends (unicode text, HTML/CSS, LaTeX) provide their own spec.
#derive(Eq)
pub(all) struct SpacingSpec {
  thick : String
  medium : String
  thin : String
  operator : String
}

///|
/// Converts AtomFamily to the corresponding spacing type string.
pub fn atom_family_name(family : @katex.AtomFamily) -> String {
  match family {
    @katex.AtomFamily::Mord => "mord"
    @katex.AtomFamily::Mop => "mop"
    @katex.AtomFamily::Mbin => "mbin"
    @katex.AtomFamily::Mrel => "mrel"
    @katex.AtomFamily::Mopen => "mopen"
    @katex.AtomFamily::Mclose => "mclose"
    @katex.AtomFamily::Mpunct => "mpunct"
    @katex.AtomFamily::Minner => "minner"
  }
}

///|
/// Normal (display/text) spacing table between atom types.
fn normal_spacing(left : String, right : String, spec : SpacingSpec) -> String? {
  match (left, right) {
    ("mop", "mord" | "mop" | "mbig") => Some(spec.operator)
    ("mord" | "mclose" | "minner", "mbin")
    | ("mbig", "mord" | "mop" | "mopen" | "minner" | "mbin")
    | ("mbin", "mord" | "mop" | "mbig" | "mopen" | "minner") =>
      Some(spec.medium)
    ("mord" | "mop" | "mbig" | "mclose" | "mpunct" | "minner", "mrel")
    | ("mrel", "mord" | "mop" | "mbig" | "mopen" | "minner") => Some(spec.thick)
    ("mord" | "mclose", "mop" | "mbig" | "minner")
    | ("mop", "minner")
    | ("mbig", "mclose" | "mpunct")
    | ("mpunct", "mclose")
    | (
      "mpunct"
      | "minner",
      "mord"
      | "mop"
      | "mbig"
      | "mopen"
      | "mpunct"
      | "minner",
    ) => Some(spec.thin)
    _ => None
  }
}

///|
/// Tight (script/scriptscript) spacing table.
fn tight_spacing(left : String, right : String, spec : SpacingSpec) -> String? {
  match (left, right) {
    ("mord" | "mop" | "mbig" | "mclose" | "minner", "mop")
    | ("mop" | "mbig", "mord")
    | ("mbig", "minner") => Some(spec.thin)
    _ => None
  }
}

///|
/// Look up spacing between two atom types.
pub fn math_spacing(
  left_type : String,
  right_type : String,
  tight : Bool,
  spec : SpacingSpec,
) -> String? {
  if tight {
    tight_spacing(left_type, right_type, spec)
  } else {
    normal_spacing(left_type, right_type, spec)
  }
}

///|
/// A renderable atom with its math class and baseline info.
pub(all) struct SpacableItem {
  atom_type : String?
  text : String
  baseline : Int32
}

///|
/// True when a type to the left of a binary atom cancels its binary spacing.
/// TeXbook Rules 5-6.
fn cancels_left_of_bin(ty : String) -> Bool {
  ty is ("leftmost" | "mbin" | "mopen" | "mrel" | "mop" | "mpunct" | "mbig")
}

///|
/// True when a type to the right of a binary atom cancels its binary spacing.
fn cancels_right_of_bin(ty : String) -> Bool {
  ty is ("rightmost" | "mrel" | "mclose" | "mpunct")
}

///|
/// Apply bin cancellation: Mbin atoms become Mord in certain contexts.
pub fn cancel_bin_atoms(items : Array[SpacableItem]) -> Array[SpacableItem] {
  let n = items.length()
  guard n != 0 else { return items }

  // Handle leftmost boundary
  if items[0].atom_type is Some("mbin") {
    items[0] = { ..items[0], atom_type: Some("mord"), }
  }

  // Handle adjacent pairs
  for i = 1; i < n; i = i + 1 {
    let prev_ty = items[i - 1].atom_type
    let curr_ty = items[i].atom_type
    match (prev_ty, curr_ty) {
      (Some("mbin"), Some(right)) =>
        if cancels_right_of_bin(right) {
          items[i - 1] = { ..items[i - 1], atom_type: Some("mord"), }
        }
      (Some(left), Some("mbin")) =>
        if cancels_left_of_bin(left) {
          items[i] = { ..items[i], atom_type: Some("mord"), }
        }
      _ => ()
    }
  }

  // Handle rightmost boundary
  if items[n - 1].atom_type is Some("mbin") {
    items[n - 1] = { ..items[n - 1], atom_type: Some("mord"), }
  }

  items
}

///|
/// Join spacable items into a string, inserting spacing between adjacent
/// non-space atoms according to the given `SpacingSpec`.
pub fn join_with_spacing(
  items : Array[SpacableItem],
  tight : Bool,
  spec : SpacingSpec,
) -> String {
  let out = StringBuilder()
  let mut previous = None
  for item in items {
    if previous is Some(left) &&
      item.atom_type is Some(right) &&
      math_spacing(left, right, tight, spec) is Some(space) {
      out.write_string(space)
    }
    out.write_string(item.text)
    previous = item.atom_type
  }
  out.to_string()
}
