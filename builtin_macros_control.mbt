///|
fn noexpand_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let token = context.next_raw()
  if context.is_expandable(token.text) {
    Tokens([{ ..token, noexpand: true, treat_as_relax: true, }])
  } else {
    Tokens([token])
  }
}

///|
fn expandafter_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let token = context.next_raw()
  let _ = context.expand_once(expandable_only=true)
  Tokens([token])
}

///|
fn first_of_two_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let first = context.consume_macro_arg()
  let _ = context.consume_macro_arg()
  Tokens(first)
}

///|
fn second_of_two_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let _ = context.consume_macro_arg()
  Tokens(context.consume_macro_arg())
}

///|
fn if_next_char_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let args = context.consume_args(3, None)
  context.consume_spaces_raw()
  let next = context.peek_raw()
  let selected = if args[0].length() == 1 && args[0][0].text == next.text {
    args[1]
  } else {
    args[2]
  }
  Tokens(selected)
}

///|
fn text_or_math_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let args = context.consume_args(2, None)
  Tokens(if context.mode == Text { args[0] } else { args[1] })
}
