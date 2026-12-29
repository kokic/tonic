///|
#derive(Debug, ToJson, Eq)
pub(all) struct TikzDiagram {
  options : TikzOptions
  cells : Array[Array[Array[ParseNode]]]
  row_gaps : Array[Measurement?]
  column_gaps : Array[Measurement?]
  arrows : Array[TikzArrow]
}

///|
#derive(Debug, ToJson, Eq)
pub(all) struct TikzOptions {
  row_sep : Measurement?
  column_sep : Measurement?
  cramped : Bool
}

///|
/// Cell(row, column) and Label(arrow, label) are zero-based. Label endpoints
/// refer to an earlier arrow, so layout can proceed in a single pass.
#derive(Debug, ToJson, Eq)
pub(all) enum TikzEndpoint {
  Cell(Int32, Int32)
  Label(Int32, Int32)
}

///|
#derive(Debug, ToJson, Eq)
pub(all) struct TikzArrow {
  source : TikzEndpoint
  target : TikzEndpoint
  style : TikzArrowStyle
  labels : Array[TikzLabel]
}

///|
#derive(Debug, ToJson, Eq)
pub(all) enum TikzTip {
  Plain
  Head
  TwoHeads
  Tail
  Bar
  Hook(flipped~ : Bool)
  Harpoon(flipped~ : Bool)
}

///|
#derive(Debug, ToJson, Eq)
pub(all) enum TikzLine {
  Solid
  Dashed
  Dotted
}

///|
/// Positive bend angles (degrees) and shifts go left of the directed path,
/// independently of which ends carry arrowheads.
#derive(Debug, ToJson, Eq)
pub(all) struct TikzArrowStyle {
  start_tip : TikzTip
  end_tip : TikzTip
  line : TikzLine
  double_line : Bool
  stroke : String?
  label_color : String?
  phantom : Bool
  crossing_over : Bool
  bend : Double
  shift : Measurement?
  xshift : Measurement?
  yshift : Measurement?
  shorten_start : Measurement?
  shorten_end : Measurement?
}

///|
/// Left and Right follow the path tangent. Above, Below, West and East are
/// fixed directions on the page.
#derive(Debug, ToJson, Eq)
pub(all) enum TikzSide {
  Left
  Right
  Above
  Below
  West
  East
  Description
  Marking
  Center
}

///|
#derive(Debug, ToJson, Eq)
pub(all) struct TikzLabel {
  body : Array[ParseNode]
  side : TikzSide
  pos : Double
  color : String?
  draw : String?
  inner_sep : Measurement?
  xshift : Measurement?
  yshift : Measurement?
}

///|
priv enum TikzRef {
  Relative(Int32, Int32)
  Absolute(Int32, Int32)
  Named(String)
}

///|
priv struct TikzPending {
  row : Int32
  col : Int32
  loc : SourceLocation?
  options : TikzArrowOptions
  quotes : Array[Array[Token]]
}
