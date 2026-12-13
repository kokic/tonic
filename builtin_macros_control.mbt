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
  let pattern = context.consume_macro_arg()
  let yes = context.consume_macro_arg()
  let no = context.consume_macro_arg()
  context.consume_spaces_raw()
  let next = context.peek_raw()
  Tokens(if pattern is [token] && token.text == next.text { yes } else { no })
}

///|
fn text_or_math_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  let text = context.consume_macro_arg()
  let math = context.consume_macro_arg()
  Tokens(if context.mode is Text { text } else { math })
}
