///|
#derive(ToJson)
#warnings("-unused_constructor")
pub(all) enum ArgType {
  ColorArg
  SizeArg
  UrlArg
  RawArg
  OriginalArg
  HboxArg
  PrimitiveArg
  MathArg
  TextArg
}

///|
pub struct FunctionContext {
  parser : Parser
  func_name : String
  token : Token?
  break_on_token_text : String?
}

///|
pub fn FunctionContext::report_nonstrict(
  self : FunctionContext,
  code : String,
  message : String,
) -> Unit raise ParseFailure {
  self.parser.settings.report_nonstrict(code, message, self.token)
}

///|
pub fn FunctionContext::use_strict_behavior(
  self : FunctionContext,
  code : String,
  message : String,
) -> Bool {
  self.parser.settings.use_strict_behavior(code, message, self.token)
}

///|
pub type FunctionHandler = (
  FunctionContext,
  Array[ParseNode],
  Array[ParseNode?],
) -> ParseNode raise ParseFailure

///|
priv enum FunctionCompletionForm {
  DefaultForm
  DelimiterTokenForm
  DelimiterPairForm
}

///|
#warnings("-unused_field")
pub(all) struct FunctionSpec {
  names : Array[String]
  num_args : Int32
  num_optional_args : Int32
  arg_types : Array[ArgType]
  allowed_in_argument : Bool
  allowed_in_text : Bool
  allowed_in_math : Bool
  infix : Bool
  primitive : Bool
  primitive_after_missing_optional : Int32?
  handler : FunctionHandler?
}

///|
pub fn FunctionSpec::make(
  names : Array[String],
  num_args : Int32,
  num_optional_args~ : Int32 = 0,
  arg_types~ : Array[ArgType] = [],
  allowed_in_argument~ : Bool = false,
  allowed_in_text~ : Bool = false,
  allowed_in_math~ : Bool = true,
  infix~ : Bool = false,
  primitive~ : Bool = false,
  primitive_after_missing_optional? : Int32,
  handler? : FunctionHandler,
) -> FunctionSpec {
  {
    names,
    num_args,
    num_optional_args,
    arg_types,
    allowed_in_argument,
    allowed_in_text,
    allowed_in_math,
    infix,
    primitive,
    primitive_after_missing_optional,
    handler,
  }
}

///|
fn FunctionSpec::is_expandable(self : FunctionSpec) -> Bool {
  !self.primitive
}

///|
pub(all) struct FunctionRegistry {
  entries : Map[String, FunctionSpec]
}

///|
pub fn FunctionRegistry::make() -> FunctionRegistry {
  { entries: Map([]), }
}

///|
pub fn FunctionRegistry::register(
  self : FunctionRegistry,
  spec : FunctionSpec,
) -> Unit {
  for name in spec.names {
    self.entries[name] = spec
  }
}

///|
pub fn FunctionRegistry::get(
  self : FunctionRegistry,
  name : String,
) -> FunctionSpec? {
  self.entries.get(name)
}

///|
fn verb_spec() -> FunctionSpec {
  FunctionSpec::make(["\\verb"], 0, allowed_in_text=true, handler=verb_handler)
}

///|
fn verb_handler(
  context : FunctionContext,
  _args : Array[ParseNode],
  _opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  let loc = token_location(context.token)
  raise InvalidArgument(
    message="\\verb ended by end of line instead of matching delimiter",
    loc~,
  )
}

///|
fn relax_spec() -> FunctionSpec {
  FunctionSpec::make(
    ["\\relax"],
    0,
    allowed_in_argument=true,
    allowed_in_text=true,
    handler=relax_handler,
  )
}

///|
#warnings("-unused_error_type")
fn relax_handler(
  _context : FunctionContext,
  _args : Array[ParseNode],
  _opt_args : Array[ParseNode?],
) -> ParseNode raise ParseFailure {
  Internal(mode=_context.parser.mode)
}

///|
let builtin_function_specs : Array[(FunctionSpec, FunctionCompletionForm)] = [
    verb_spec(),
    relax_spec(),
    sqrt_spec(),
    standard_genfrac_spec(),
    infix_genfrac_spec(),
    general_genfrac_spec(),
    above_spec(),
    abovefrac_spec(),
    text_spec(),
    textcolor_spec(),
    color_spec(),
    styling_spec(),
    font_spec(),
    boldsymbol_spec(),
    old_font_spec(),
    mclass_spec(),
    binrel_spec(),
    stackrel_spec(),
    big_operator_spec(),
    mathop_spec(),
    named_operator_spec(),
    limited_named_operator_spec(),
    integral_operator_spec(),
    operatorname_spec(),
    overline_spec(),
    underline_spec(),
    smash_spec(),
    phantom_spec(),
    vphantom_spec(),
    pmb_spec(),
    vcenter_spec(),
    rule_spec(),
    raisebox_spec(),
    reflectbox_spec(),
    mathreflectbox_spec(),
    hbox_spec(),
    lap_spec(),
    mathchoice_spec(),
    sizing_spec(),
    char_spec(),
    horiz_brace_spec(),
    x_arrow_spec(),
    accent_under_spec(),
    accent_spec(),
    text_accent_spec(),
    kern_spec(),
    colorbox_spec(),
    fcolorbox_spec(),
    fbox_spec(),
    cancel_spec(),
    sout_spec(),
    angl_spec(),
    href_spec(),
    url_spec(),
    html_spec(),
    cr_spec(),
    macro_prefix_spec(),
    definition_spec(),
    let_spec(),
    futurelet_spec(),
    includegraphics_spec(),
    begin_end_spec(),
    hline_spec(),
    cd_internal_spec(),
    cd_parent_spec(),
    html_mathml_spec(),
    math_mode_spec(),
    math_closing_spec(),
  ].map(spec => (spec, DefaultForm)) +
  [
    (delim_sizing_spec(), DelimiterTokenForm),
    (left_right_closing_spec(), DelimiterTokenForm),
    (left_right_spec(), DelimiterPairForm),
    (middle_spec(), DelimiterTokenForm),
  ]

///|
/// Builds a function registry from the builtin specs plus caller-provided
/// extension specs (e.g. `\eval` registered by the `eval` package).
pub fn build_function_registry(
  extra_specs : Array[FunctionSpec],
) -> FunctionRegistry {
  let registry = FunctionRegistry::make()
  for (spec, _) in builtin_function_specs {
    registry.register(spec)
  }
  for spec in extra_specs {
    registry.register(spec)
  }
  registry
}
