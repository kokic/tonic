///|
priv enum TikzContext {
  Outside
  Cell(TikzCell)
  Label
}

///|
priv struct TikzCell {
  row : Int32
  col : Int32
  separator : String
  arrows : Array[TikzPending]
}

///|
let tikz_arrow_commands : Map[String, String] = {
  "\\arrow": "",
  "\\ar": "",
  "\\rar": "r",
  "\\lar": "l",
  "\\dar": "d",
  "\\uar": "u",
  "\\drar": "dr",
  "\\dlar": "dl",
  "\\urar": "ur",
  "\\ular": "ul",
}

///|
/// Keep label tokens unexpanded: a macro can take delimited arguments or
/// introduce local definitions, and a quoted label may itself contain `]`.
fn Parser::tikz_brackets(self : Parser) -> Array[Token]? raise ParseFailure {
  self.consume_spaces_raw()
  guard self.peek_raw().text == "[" else { None }
  let opening = self.next_raw()
  let tokens : Array[Token] = []
  for depth = 0, quote = (None : Token?) {
    let token = self.next_raw()
    match token.text {
      "]" if depth == 0 && quote is None => break Some(tokens)
      "EOF" if quote is Some(open) =>
        raise InvalidArgument(message="Unclosed tikzcd label", loc=open.loc)
      "EOF" =>
        raise InvalidArgument(
          message="Unclosed tikzcd options",
          loc=opening.loc,
        )
      "\\end" if depth == 0 && quote is None =>
        raise ExpectedToken(expected="]", actual=Diagnostic::from_token(token))
      "}" if depth == 0 =>
        raise InvalidArgument(
          message="Extra } in tikzcd options",
          loc=token.loc,
        )
      _ => tokens.push(token)
    }
    match token.text {
      "{" => continue depth + 1, quote
      "}" => continue depth - 1, quote
      "\"" if depth == 0 =>
        continue depth, if quote is None { Some(token) } else { None }
      _ => continue depth, quote
    }
  }
}

///|
/// As in tikz-cd, the old form is `to={direction},options,"{label}"{style}`.
/// Pass all labels through the same option parser so arrow-wide styling is
/// applied even to labels supplied after the direction.
fn Parser::tikz_arrow_tokens(
  self : Parser,
  command : Token,
  shorthand : String,
) -> Array[Token] raise ParseFailure {
  let options = self.tikz_brackets()
  self.consume_spaces_raw()
  let direction = if !shorthand.is_empty() {
    [Token::make(shorthand, loc?=command.loc)]
  } else if self.peek_raw().text == "{" {
    self.consume_macro_arg()
  } else if options is Some(options) {
    return options
  } else {
    raise InvalidArgument(
      message="Expected [options] or {direction} after \{command.text}",
      loc=command.loc,
    )
  }
  let tokens : Array[Token] = []
  fn emit(text : String) -> Unit {
    tokens.push(Token::make(text, loc?=command.loc))
  }
  if !direction.is_empty() {
    emit("to")
    emit("=")
    emit("{")
    tokens.append(direction)
    emit("}")
  }
  if options is Some(options) {
    emit(",")
    tokens.append(options)
  }
  for ;; {
    let style = self.tikz_brackets()
    self.consume_spaces_raw()
    let next = self.peek_raw()
    guard next.text == "{" else {
      if style is Some(_) {
        raise ExpectedToken(expected="{", actual=Diagnostic::from_token(next))
      }
      break
    }
    let label = self.raw().consume_arg([])
    emit(",")
    tokens.push(Token::make("\"", loc?=label.start.loc))
    tokens.push(label.start)
    tokens.append(label.tokens)
    tokens.push(label.end)
    tokens.push(Token::make("\"", loc?=label.end.loc))
    if style is Some(style) {
      emit("{")
      tokens.append(style)
      emit("}")
    }
  }
  tokens
}

///|
fn TikzCell::consume_arrow(
  self : TikzCell,
  parser : Parser,
  token : Token,
) -> Bool raise ParseFailure {
  guard tikz_arrow_commands.get(token.text) is Some(shorthand) else { false }
  parser.consume()
  let tokens = parser.tikz_arrow_tokens(token, shorthand)
  let (options, quotes) = tikz_arrow_options(tokens, token.loc)
  self.arrows.push({
    row: self.row,
    col: self.col,
    loc: token.loc,
    options,
    quotes,
  })
  true
}

///|
fn TikzCell::parse_options(
  self : TikzCell,
  parser : Parser,
  aliases : Map[String, (Int32, Int32)],
) -> String? raise ParseFailure {
  guard parser.peek().text == "|" else { None }
  let bar = parser.next()
  guard parser.peek_raw().text == "[" && parser.tikz_brackets() is Some(items) else {
    parser.next_token = Some(bar)
    return None
  }
  parser.expect("|")
  tikz_split(items).fold(init=None, (color, item) => {
    let loc = token_location(item.get(0))
    match tikz_assignment(item) {
      ("alias" | "name", Some(name)) => {
        guard !aliases.contains(name) else {
          raise InvalidArgument(message="Duplicate tikzcd name: \{name}", loc~)
        }
        aliases[name] = (self.row, self.col)
        color
      }
      ("color" | "text", Some(value)) | (value, None) =>
        Some(tikz_color(value, loc))
      (key, _) =>
        raise InvalidArgument(
          message="Unsupported tikzcd cell option: '\{key}'",
          loc~,
        )
    }
  })
}

///|
fn TikzCell::parse(
  self : TikzCell,
  outer : Parser,
  aliases : Map[String, (Int32, Int32)],
) -> Array[ParseNode] raise ParseFailure {
  let parser = { ..outer, tikz_context: Cell(self), }
  let color = self.parse_options(parser, aliases)
  let body = parser.parse_expression(break_on_token_text=self.separator)
  outer.next_token = parser.next_token
  match color {
    None => body
    Some(color) => [Color(mode=Math, color~, body~)]
  }
}

///|
fn Parser::tikz_gap(self : Parser) -> Measurement? raise ParseFailure {
  self.consume_spaces_raw()
  let token = self.peek_raw()
  guard token.text == "[" && self.tikz_brackets() is Some(tokens) else { None }
  Some(tikz_length(tikz_text(tokens), token.loc))
}

///|
fn tikzcd_environment_handler(
  context : EnvironmentContext,
  _ : Array[ParseNode],
  _ : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let parser = context.parser
  guard parser.tikz_context is Outside else {
    raise InvalidArgument(
      message="Nested tikzcd diagrams are not supported",
      loc=parser.peek_raw().loc,
    )
  }
  let (options, separator) = tikz_options(parser.tikz_brackets().unwrap_or([]))
  for name, _ in tikz_arrow_commands {
    parser.gullet.macros.shadow(name)
  }
  parser.gullet.macros.shadow(separator)
  let cells : Array[Array[Array[ParseNode]]] = []
  let row_gaps : Array[Measurement?] = []
  let column_gaps : Array[Measurement?] = []
  let aliases : Map[String, (Int32, Int32)] = Map([])
  let arrows : Array[TikzPending] = []
  for row = ([] : Array[Array[ParseNode]]) {
    // Even the first peek can expand a definition such as \newcommand.
    parser.gullet.begin_group()
    defer parser.gullet.end_group()
    parser.consume_spaces()
    if row.is_empty() && !cells.is_empty() && parser.peek().text == "\\end" {
      ignore(row_gaps.pop())
      break
    }
    let cell : TikzCell = {
      row: cells.length(),
      col: row.length(),
      separator,
      arrows,
    }
    row.push(cell.parse(parser, aliases))
    let token = parser.peek()
    match token.text {
      "\\end" => {
        cells.push(row)
        break
      }
      "\\\\" => {
        parser.consume()
        cells.push(row)
        row_gaps.push(parser.tikz_gap())
        continue []
      }
      text if text == separator => {
        parser.consume()
        if parser.tikz_gap() is Some(gap) {
          while column_gaps.length() <= cell.col {
            column_gaps.push(None)
          }
          if column_gaps[cell.col] is Some(previous) && previous != gap {
            raise InvalidArgument(
              message="Conflicting tikzcd column gaps",
              loc=token.loc,
            )
          }
          column_gaps[cell.col] = Some(gap)
        }
        continue row
      }
      _ =>
        raise InvalidArgument(
          message="Expected \{separator}, \\\\ or \\end in tikzcd, got \{token.text}",
          loc=token.loc,
        )
    }
  }
  tikz_resolve(parser, options, cells, row_gaps, column_gaps, aliases, arrows)
}
