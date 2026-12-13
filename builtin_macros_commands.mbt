///|
fn digit_value(text : String) -> Int32? {
  if text.length() != 1 {
    None
  } else {
    Some(@string.parse_int(text[:], radix=16)) catch {
      _ => None
    }
  }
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
  guard digit_value(first.text) is Some(value) && value < base else {
    raise InvalidArgument(
      message="Invalid base-\{base} digit \{first.text}",
      loc=first.loc,
    )
  }
  let first_digit = value
  for number = first_digit {
    let token = context.peek_raw()
    match digit_value(token.text) {
      Some(digit) if digit < base => {
        let _ = context.next_raw()
        let next = if number > (2147483647 - digit) / base {
          2147483647
        } else {
          number * base + digit
        }
        continue next
      }
      _ => break number
    }
  }
}

///|
fn char_macro(context : MacroContext) -> MacroReplacement raise ParseFailure {
  let first = context.next_raw()
  let number = if first.text == "`" {
    char_code_from_token(context.next_raw())
  } else {
    let (base, digit) = if first.text == "'" {
      (8, context.next_raw())
    } else if first.text == "\"" {
      (16, context.next_raw())
    } else {
      (10, first)
    }
    parse_char_number(context, digit, base)
  }
  Text("\\@char{\{number}}")
}

///|
fn parse_argument_count(text : String) -> Int32? {
  let mut number = 0
  let mut saw_digit = false
  let mut trailing_space = false
  for code in text {
    if code >= '0' && code <= '9' && !trailing_space {
      saw_digit = true
      let digit = code.to_int() - ('0' : Char).to_int()
      number = if number > (2147483647 - digit) / 10 {
        2147483647
      } else {
        number * 10 + digit
      }
    } else if code == ' ' || code == '\t' || code == '\n' || code == '\r' {
      if saw_digit {
        trailing_space = true
      }
    } else {
      return None
    }
  }
  if saw_digit {
    Some(number)
  } else {
    None
  }
}

///|
fn define_command_macro(
  context : MacroContext,
  exists_ok : Bool,
  nonexists_ok : Bool,
  skip_if_exists : Bool,
) -> MacroReplacement raise ParseFailure {
  let name_arg = context.consume_arg(None).tokens
  guard name_arg.length() == 1 else {
    raise InvalidArgument(
      message="\\newcommand's first argument must be a macro name",
      loc=None,
    )
  }
  let name = name_arg[0].text
  let exists = context.is_defined(name)
  guard !exists || exists_ok else {
    raise InvalidArgument(
      message="\\newcommand{\{name}} attempting to redefine \{name}; use \\renewcommand",
      loc=None,
    )
  }
  guard exists || nonexists_ok else {
    raise InvalidArgument(
      message="\\renewcommand{\{name}} when command \{name} does not yet exist; use \\newcommand",
      loc=None,
    )
  }
  let body = context.consume_arg(None).tokens
  let (body, num_args) = if body.length() == 1 && body[0].text == "[" {
    let count = parse_optional_arg_count(context)
    (context.consume_arg(None).tokens, count)
  } else {
    (body, 0)
  }
  if !(exists && skip_if_exists) {
    context.macros.set(
      name,
      Some(MacroDefinition::expansion(MacroExpansion::make(body, num_args~))),
    )
  }
  Text("")
}

///|
/// Expands tokens until `]` (or EOF) and parses them as the optional
/// `[number of arguments]` declaration of `\newcommand`.
fn parse_optional_arg_count(context : MacroContext) -> Int32 raise ParseFailure {
  let builder = StringBuilder()
  for ;; {
    let token = context.expand_next_token()
    if token.text == "]" || token.text == "EOF" {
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
  define_command_macro(context, false, true, false)
}

///|
fn renew_command_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  define_command_macro(context, true, false, false)
}

///|
fn provide_command_macro(
  context : MacroContext,
) -> MacroReplacement raise ParseFailure {
  define_command_macro(context, true, true, true)
}
