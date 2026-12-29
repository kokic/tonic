///|
priv struct Namespace[V] {
  builtins : Map[String, V]
  registered : Map[String, V]
  current : Map[String, V]
  hidden : Set[String]
  undo_stack : Array[Map[String, (V?, Bool)]]
}

///|
fn[V] Namespace::make(
  builtins : Map[String, V],
  registered : Map[String, V],
  initial : Map[String, V],
) -> Namespace[V] {
  { builtins, registered, current: initial, hidden: Set([]), undo_stack: [], }
}

///|
fn[V] Namespace::begin_group(self : Namespace[V]) -> Unit {
  self.undo_stack.push(Map([]))
}

///|
fn[V] Namespace::restore_group(
  self : Namespace[V],
  changes : Map[String, (V?, Bool)],
) -> Unit {
  for key, previous in changes {
    let (old_value, was_hidden) = previous
    if !was_hidden {
      self.hidden.remove(key)
    }
    match old_value {
      Some(value) => self.current[key] = value
      None => self.current.remove(key)
    }
  }
}

///|
fn[V] Namespace::end_group(self : Namespace[V]) -> Unit raise ParseFailure {
  guard self.undo_stack.pop() is Some(changes) else {
    raise InternalInvariant(
      message="Unbalanced namespace destruction: attempt to pop global namespace; please report this as a bug",
    )
  }
  self.restore_group(changes)
}

///|
fn[V] Namespace::end_groups(self : Namespace[V]) -> Unit {
  while self.undo_stack.pop() is Some(changes) {
    self.restore_group(changes)
  }
}

///|
fn[V] Namespace::has(self : Namespace[V], key : String) -> Bool {
  self.get(key) is Some(_)
}

///|
fn[V] Namespace::get(self : Namespace[V], key : String) -> V? {
  if self.current.get(key) is Some(value) {
    return Some(value)
  }
  if self.hidden.contains(key) {
    return None
  }
  if self.registered.get(key) is Some(value) {
    return Some(value)
  }
  self.builtins.get(key)
}

///|
fn[V] Namespace::get_current(self : Namespace[V], key : String) -> V? {
  self.current.get(key)
}

///|
/// Unlike removing a definition, shadowing also hides registered and builtin
/// fallbacks until this group ends. Inner definitions still take precedence.
fn[V] Namespace::shadow(self : Namespace[V], key : String) -> Unit {
  self.set(key, None)
  self.hidden.insert(key)
}

///|
fn[V] Namespace::set(
  self : Namespace[V],
  key : String,
  value : V?,
  global~ : Bool = false,
) -> Unit {
  if global {
    self.hidden.remove(key)
    for changes in self.undo_stack {
      changes.remove(key)
    }
    if self.undo_stack.last() is Some(changes) {
      changes[key] = (value, false)
    }
  } else if self.undo_stack.last() is Some(changes) && !changes.contains(key) {
    changes[key] = (self.current.get(key), self.hidden.contains(key))
  }
  match value {
    Some(v) => self.current[key] = v
    None => self.current.remove(key)
  }
}
