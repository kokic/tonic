///|
fn digit_value(text : String, base : Int32) -> Int32? {
  let digit = match text {
    ['0'..<='9' as c] => c.to_int() - '0'
    ['A'..<='F' as c] => c.to_int() - 'A' + 10
    ['a'..<='f' as c] => c.to_int() - 'a' + 10
    _ => return None
  }
  guard digit < base else { None }
  Some(digit)
}

///|
fn saturating_append_digit(
  number : Int32,
  base : Int32,
  digit : Int32,
) -> Int32 {
  guard number <= (2147483647 - digit) / base else { 2147483647 }
  number * base + digit
}

///|
fn char_code_from_token(token : Token) -> Int32 raise ParseFailure {
  if token.text == "EOF" {
    raise InvalidArgument(message="\\char` missing argument", loc=token.loc)
  } else if token.text.length() > 1 && token.text[0] == '\\' {
    token.text[1].to_int()
  } else {
    token.text[0].to_int()
  }
}

///|
fn parse_char_number(
  context : MacroContext,
  first : Token,
  base : Int32,
) -> Int32 raise ParseFailure {
  guard digit_value(first.text, base) is Some(first_digit) else {
    raise InvalidArgument(
      message="Invalid base-\{base} digit \{first.text}",
      loc=first.loc,
    )
  }
  for number = first_digit {
    guard digit_value(context.peek_raw().text, base) is Some(digit) else {
      break number
    }
    ignore(context.next_raw())
    continue saturating_append_digit(number, base, digit)
  }
}

///|
fn char_macro(context : MacroContext) -> MacroReplacement raise ParseFailure {
  let first = context.next_raw()
  let number = match first.text {
    "`" => char_code_from_token(context.next_raw())
    "'" => parse_char_number(context, context.next_raw(), 8)
    "\"" => parse_char_number(context, context.next_raw(), 16)
    _ => parse_char_number(context, first, 10)
  }
  Text("\\@char{\{number}}")
}

///|
fn parse_argument_count(text : String) -> Int32? {
  let digits = text.trim(chars=" \t\n\r")
  guard !digits.is_empty() else { None }
  let mut number = 0
  for code in digits {
    guard code.is_ascii_digit() else { return None }
    number = saturating_append_digit(number, 10, code.to_int() - '0')
  }
  Some(number)
}

///|
priv enum CommandPolicy {
  NewCommand
  RenewCommand
  ProvideCommand
}

///|
fn define_command_macro(
  context : MacroContext,
  policy : CommandPolicy,
) -> MacroReplacement raise ParseFailure {
  guard context.consume_macro_arg() is [{ text: name, .. }] else {
    raise InvalidArgument(
      message="\\newcommand's first argument must be a macro name",
      loc=None,
    )
  }
  let exists = context.is_defined(name)
  if exists && policy is NewCommand {
    raise InvalidArgument(
      message="\\newcommand{\{name}} attempting to redefine \{name}; use \\renewcommand",
      loc=None,
    )
  }
  if !exists && policy is RenewCommand {
    raise InvalidArgument(
      message="\\renewcommand{\{name}} when command \{name} does not yet exist; use \\newcommand",
      loc=None,
    )
  }
  let body = context.consume_macro_arg()
  let (body, num_args) = if body is [{ text: "[", .. }] {
    let count = parse_optional_arg_count(context)
    (context.consume_macro_arg(), count)
  } else {
    (body, 0)
  }
  guard !(exists && policy is ProvideCommand) else { Text("") }
  context.macros.set(
    name,
    Some(Expansion(MacroExpansion::make(body, num_args~))),
  )
  Text("")
}

///|
/// Expands tokens until `]` (or EOF) and parses them as the optional
/// `[number of arguments]` declaration of `\newcommand`.
fn parse_optional_arg_count(context : MacroContext) -> Int32 raise ParseFailure {
  let builder = StringBuilder()
  for ;; {
    let token = context.expand_next_token()
    if token.text is ("]" | "EOF") {
      break
    }
    builder.write_string(token.text)
  }
  let count_text = builder.to_string()
  guard parse_argument_count(count_text) is Some(value) else {
    raise InvalidArgument(
      message="Invalid number of arguments: \{count_text}",
      loc=None,
    )
  }
  value
}

///|
fn new_command_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  define_command_macro(context, NewCommand)
}

///|
fn renew_command_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  define_command_macro(context, RenewCommand)
}

///|
fn provide_command_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  define_command_macro(context, ProvideCommand)
}
