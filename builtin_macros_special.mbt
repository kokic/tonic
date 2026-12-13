///|
fn tokens_to_text(tokens : Array[Token]) -> String {
  let builder = StringBuilder()
  for token in tokens {
    builder.write_string(token.text)
  }
  builder.to_string()
}

///|
fn message_macro(context : MacroContext) -> MacroReplacement raise ParseFailure {
  let args = context.consume_args(1, None)
  (context.macro_reporter)(MacroMessage(tokens_to_text(args[0])))
  Text("")
}

///|
fn error_message_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let args = context.consume_args(1, None)
  (context.macro_reporter)(MacroErrorMessage(tokens_to_text(args[0])))
  Text("")
}

///|
fn show_macro(context : MacroContext) -> MacroReplacement raise ParseFailure {
  let token = context.next_raw()
  let status = if context.is_defined(token.text) {
    "defined"
  } else {
    "undefined"
  }
  (context.macro_reporter)(MacroShow("\{token.text}: \{status}"))
  Text("")
}

///|
fn tag_literal_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  guard !context.macros.has("\\df@tag") else {
    raise InvalidArgument(message="Multiple \\tag", loc=None)
  }
  Text("\\gdef\\df@tag{\\text{#1}}")
}

///|
fn braket_separator_handler(
  one : Bool,
  doubled : Bool,
  middle : Array[Token],
  middle_double : Array[Token],
  old_middle : MacroDefinition?,
  old_middle_double : MacroDefinition?,
) -> MacroDefinition {
  Dynamic(context => {
    if one {
      context.macros.set("|", old_middle)
      if !middle_double.is_empty() {
        context.macros.set("\\|", old_middle_double)
      }
    }
    let mut use_double = doubled
    if !doubled && !middle_double.is_empty() {
      let next = context.peek_raw()
      if next.text == "|" {
        let _ = context.next_raw()
        use_double = true
      }
    }
    if use_double {
      Tokens(middle_double)
    } else {
      Tokens(middle)
    }
  })
}

///|
/// Shared implementation of the `\Braket`-style macros (`\braket`, `\Braket`,
/// `\set`, `\Set`): consumes the four parts (left, middle, middle-double,
/// right) of the dynamic `|`/`\|` separator definitions, installs handlers
/// that expand `|` inside the argument to the appropriate middle part (or to
/// the enclosing delimiter when the braces are doubled), then expands the
/// actual argument — wrapped by the right and left parts — and restores the
/// previous separator handlers afterwards. `one` selects the single-bar
/// (`\braket`/`\set`) vs double-bar (`\Braket`/`\Set`) middle.
fn braket_helper(
  context : MacroContext,
  one : Bool,
) -> MacroReplacement raise ParseFailure {
  let parts = context.consume_args(4, None)
  let left = parts[0]
  let middle = parts[1]
  let middle_double = parts[2]
  let right = parts[3]
  let old_middle = context.macros.get_current("|")
  let old_middle_double = context.macros.get_current("\\|")
  context.begin_group()
  defer context.end_group()
  context.macros.set(
    "|",
    Some(
      braket_separator_handler(
        one, false, middle, middle_double, old_middle, old_middle_double,
      ),
    ),
  )
  if !middle_double.is_empty() {
    context.macros.set(
      "\\|",
      Some(
        braket_separator_handler(
          one, true, middle, middle_double, old_middle, old_middle_double,
        ),
      ),
    )
  }
  let input = left.copy()
  input.append(context.consume_macro_arg())
  input.append(right)
  Tokens(context.expand_tokens(input))
}

///|
fn braket_macro(context : MacroContext) -> MacroReplacement raise ParseFailure {
  braket_helper(context, false)
}

///|
fn set_macro(context : MacroContext) -> MacroReplacement raise ParseFailure {
  braket_helper(context, true)
}
