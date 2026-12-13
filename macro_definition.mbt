///|
pub(all) struct MacroExpansion {
  tokens : Array[Token]
  num_args : Int32
  delimiters : Array[Array[String]]?
  unexpandable : Bool
}

///|
pub(all) enum MacroDefinition {
  Text(String)
  Expansion(MacroExpansion)
  Dynamic(MacroHandler)
}

///|
fn MacroDefinition::text(expansion : String) -> MacroDefinition {
  Text(expansion)
}

///|
#warnings("-unused_value")
fn MacroDefinition::expansion(expansion : MacroExpansion) -> MacroDefinition {
  Expansion(expansion)
}

///|
pub fn MacroExpansion::make(
  tokens : Array[Token],
  num_args~ : Int32 = 0,
  delimiters? : Array[Array[String]],
  unexpandable~ : Bool = false,
) -> MacroExpansion {
  { tokens, num_args, delimiters, unexpandable, }
}

///|
priv struct MacroArgument {
  start : Token
  end : Token
  tokens : Array[Token]
}
