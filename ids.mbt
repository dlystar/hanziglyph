// Ideographic Description Sequences (IDS).
//
// An IDS is Unicode's way of writing down how a hanzi is built out of
// smaller hanzi. There are fourteen binary/ternary description characters,
// each naming a *spatial relation* rather than a semantic one:
//
//     左右  ⿰  ⿱  ⿲  ⿳  ⿴  ⿵  ⿶  ⿷  ⿸  ⿹  ⿺  ⿻  ⿼  ⿽
//     left-right, above-below, left-middle-right, above-middle-below,
//     full surround, surround-from-above, surround-from-below,
//     surround-from-left, surround-from-upper-left, surround-from-upper-right,
//     surround-from-lower-left, overlay, surround-from-right,
//     surround-from-lower-right
//
// The acceptance domain is exactly U+2FF0..U+2FFD, the fourteen composition
// operators, and it is a documented contract rather than an accident: README
// carries a table naming every code point in the block with this project's
// verdict, and `ids_wbtest.mbt` asserts one representative per operator.
//
// U+2FFE (IDEOGRAPHIC DESCRIPTION CHARACTER HORIZONTAL REFLECTION) and
// U+2FFF (... ROTATION) are outside it on purpose. Both are unary transforms
// — they modify the single sequence that follows — so they have no second
// operand and no place in an enum whose defining property is `arity()`. The
// consequence callers care about is that they fail *loudly*: parsing one
// raises `MalformedIds` naming the code point, rather than skipping it.
// Silence is the dangerous outcome here; 0.2.0 lost 39 rows because an
// unknown ⿽ simply made the decomposition vanish.
//
// U+31EF (IDEOGRAPHIC DESCRIPTION CHARACTER SUBTRACTION) in the CJK Strokes
// block is unary for the same reason and is likewise not an operator. It is
// still accepted as a *leaf*, because the corpus writes stroke pieces with
// it and a leaf occupies no arity slot.
//
// So 好 is `⿰女子` — "left 女, right 子". Nesting is allowed and is the
// whole point: 照 is `⿱昭灬`, and 昭 is itself `⿰日召`, so the full tree
// has three levels. This module parses that grammar into a tree, which is
// what makes recursive questions answerable ("what is the third-level
// component on the bottom-right of 盟?").
//
// The parser is deliberately strict: an IDS that does not type-check
// against the grammar is reported as an error rather than best-effort
// repaired, because callers (dictionary renderers, teaching tools) need to
// know when their data is wrong.

///|
/// The fourteen Unicode ideographic description characters, as a closed enum.
///
/// Modelling them as an enum rather than raw `Char` lets the compiler
/// exhaustively check every place that has to handle "some spatial
/// relation", and it makes the arity of each operator a property of the
/// type rather than a lookup table.
#derive(Eq, Debug)
pub enum IdsOperator {
  LeftRight // ⿰
  AboveBelow // ⿱
  LeftMiddleRight // ⿲
  AboveMiddleBelow // ⿳
  Surround // ⿴
  SurroundFromAbove // ⿵
  SurroundFromBelow // ⿶
  SurroundFromLeft // ⿷
  SurroundFromUpperLeft // ⿸
  SurroundFromUpperRight // ⿹
  SurroundFromLowerLeft // ⿺
  Overlay // ⿻
  SurroundFromRight // ⿼
  SurroundFromLowerRight // ⿽
}

///|
pub impl Show for IdsOperator with fn to_string(self : IdsOperator) -> String {
  match self {
    LeftRight => "⿰"
    AboveBelow => "⿱"
    LeftMiddleRight => "⿲"
    AboveMiddleBelow => "⿳"
    Surround => "⿴"
    SurroundFromAbove => "⿵"
    SurroundFromBelow => "⿶"
    SurroundFromLeft => "⿷"
    SurroundFromUpperLeft => "⿸"
    SurroundFromUpperRight => "⿹"
    SurroundFromLowerLeft => "⿺"
    Overlay => "⿻"
    SurroundFromRight => "⿼"
    SurroundFromLowerRight => "⿽"
  }
}

///|
/// How many operands an operator takes: 2 for most, 3 for the
/// left-middle-right and above-middle-below families.
pub fn IdsOperator::arity(self : IdsOperator) -> Int32 {
  match self {
    LeftMiddleRight | AboveMiddleBelow => 3
    _ => 2
  }
}

///|
/// Whether the operator puts one component *around* another, rather than
/// beside or under it.
///
/// The distinction matters to the lexicographic classifier: a surrounding
/// operator can be describing a real enclosure (凶 `⿶凵乂`) or merely how
/// the strokes of a single unit meet (丑 `⿼ユ十`), and only this family is
/// ambiguous in that way.
pub fn IdsOperator::is_surrounding(self : IdsOperator) -> Bool {
  match self {
    Surround
    | SurroundFromAbove
    | SurroundFromBelow
    | SurroundFromLeft
    | SurroundFromUpperLeft
    | SurroundFromUpperRight
    | SurroundFromLowerLeft
    | SurroundFromRight
    | SurroundFromLowerRight => true
    _ => false
  }
}

///|
/// The Chinese name of the relation, useful for teaching UIs and for
/// generated documentation.
pub fn IdsOperator::name_zh(self : IdsOperator) -> String {
  match self {
    LeftRight => "左右结构"
    AboveBelow => "上下结构"
    LeftMiddleRight => "左中右结构"
    AboveMiddleBelow => "上中下结构"
    Surround => "全包围结构"
    SurroundFromAbove => "上包围结构"
    SurroundFromBelow => "下包围结构"
    SurroundFromLeft => "左包围结构"
    SurroundFromUpperLeft => "左上包围结构"
    SurroundFromUpperRight => "右上包围结构"
    SurroundFromLowerLeft => "左下包围结构"
    Overlay => "重叠结构"
    SurroundFromRight => "右包围结构"
    SurroundFromLowerRight => "右下包围结构"
  }
}

///|
/// Look up the operator for an ideographic description character.
pub fn ids_operator_of(c : Char) -> IdsOperator? {
  match c {
    '⿰' => Some(LeftRight)
    '⿱' => Some(AboveBelow)
    '⿲' => Some(LeftMiddleRight)
    '⿳' => Some(AboveMiddleBelow)
    '⿴' => Some(Surround)
    '⿵' => Some(SurroundFromAbove)
    '⿶' => Some(SurroundFromBelow)
    '⿷' => Some(SurroundFromLeft)
    '⿸' => Some(SurroundFromUpperLeft)
    '⿹' => Some(SurroundFromUpperRight)
    '⿺' => Some(SurroundFromLowerLeft)
    '⿻' => Some(Overlay)
    '⿼' => Some(SurroundFromRight)
    '⿽' => Some(SurroundFromLowerRight)
    _ => None
  }
}

///|
/// Whether `c` is one of the fourteen description characters.
///
/// Worth knowing: these live at U+2FF0..U+2FFD, *below* U+3400, so they
/// are not themselves ideographs. A parser that only validates "is a
/// hanzi" would silently drop them.
///
/// The set stopped at U+2FFB for a long time, which quietly cost real
/// characters: 为 is written `⿵⿽力丶丶` upstream, and an unrecognised ⿽
/// meant the whole decomposition was discarded. U+2FFC and U+2FFD were
/// added to Unicode 4.1 alongside the reflection and rotation characters,
/// and both appear as the *outer* operator of characters in the base
/// block, so they belong here. U+2FFE (horizontal reflection) and U+2FFF
/// (rotation) are deliberately excluded: they are unary transforms, not
/// binary compositions, so they have no place in an `arity()`-annotated
/// enum.
pub fn is_ids_operator(c : Char) -> Bool {
  ids_operator_of(c) is Some(_)
}

///|
/// A parsed IDS: either a leaf (a hanzi), a component, or an operator
/// applied to its operands.
///
/// `Component` exists because some IDS use the "CJK radical" characters
/// in U+2E80..U+2EFF and U+2F00..U+2FDF, which are not in the unified
/// ideograph blocks but do appear as leaves in real Unihan data. Rejecting
/// them would make the parser unusable on a large slice of the table.
#derive(Eq, Debug)
pub enum IdsNode {
  Leaf(Han)
  Component(Char)
  Branch(IdsOperator, Array[IdsNode])
}

///|
pub impl Show for IdsNode with fn to_string(self : IdsNode) -> String {
  match self {
    Leaf(h) => h.to_char().to_string()
    Component(c) => c.to_string()
    Branch(op, kids) => {
      let buf = StringBuilder()
      buf.write_string(Show::to_string(op))
      for kid in kids {
        buf.write_string(Show::to_string(kid))
      }
      buf.to_string()
    }
  }
}

///|
/// Re-render a tree as its IDS string. Round-trips with `parse`.
pub fn IdsNode::to_ids(self : IdsNode) -> String {
  Show::to_string(self)
}

///|
/// Parse an IDS string into a tree.
///
/// ```mbt nocheck
/// let t = try @hanziglyph.parse_ids("⿰女子") catch { e => abort(e.to_string()) }
/// inspect(t.to_ids(), content="⿰女子")
/// ```
pub fn parse_ids(s : String) -> IdsNode raise HanziError {
  let chars = []
  for c in s {
    chars.push(c)
  }
  if chars.length() == 0 {
    raise MalformedIds("empty sequence")
  }
  let pos : Ref[Int32] = Ref(0)
  let node = parse_at(chars, pos)
  // Every character must have been consumed.
  if pos.val != chars.length() {
    let where_ = pos.val.to_string()
    raise MalformedIds(
      "trailing characters after position " + where_ + " in " + s,
    )
  }
  node
}

///|
/// Recursive-descent step. `pos` is threaded by mutation through the
/// caller's local, which keeps the signature small.
fn parse_at(chars : Array[Char], pos : Ref[Int32]) -> IdsNode raise HanziError {
  if pos.val >= chars.length() {
    raise MalformedIds("unexpected end of sequence")
  }
  let c = chars[pos.val]
  match ids_operator_of(c) {
    Some(op) => {
      pos.val += 1
      let kids = []
      for _ in 0..<op.arity() {
        kids.push(parse_at(chars, pos))
      }
      Branch(op, kids)
    }
    None => {
      pos.val += 1
      if is_ideograph(c) {
        Leaf({ cp: c, })
      } else if is_radical_or_component(c) {
        Component(c)
      } else {
        raise MalformedIds("unexpected character " + code_point_label(c))
      }
    }
  }
}

///|
/// Stroke shapes that the IDS corpus writes with a borrowed glyph.
///
/// `yi-bai/ids` occasionally needs a piece that has no code point — a bare
/// two-stroke vertical run, a 横折 corner, a ヨ-shaped bracket — and reaches
/// into neighbouring blocks for a lookalike rather than inventing one. The
/// five glyphs below are the whole of it:
///
///   ``  U+3022  two vertical strokes. 川 is `⿰丿`` , 非 is `⿲三``三`.
///   コ  U+30B3  a 横折 corner. 巨 is `⿷匚コ`, 已 is `⿹コ乚`.
///   ユ  U+30E6  a ヨ-shaped bracket. 丑 is `⿼ユ十`, 彐 is `⿼ユ一`.
///   リ  U+30EA  two splitting strokes. 帅 is `⿰リ巾`, 师 is `⿰リ帀`.
///   ス  U+30B9  the last stroke of 久. 久 is `⿸丿ス`.
///
/// None of these is a hanzi: not one appears as a key in the character
/// table, so accepting them as leaves cannot make a caller mistake a
/// surrogate for a searchable character. They are reported as `Component`,
/// never `Leaf`, and `is_stroke_like` treats them as non-standalone pieces,
/// so they never turn a 独体字 into a compound.
///
/// The alternative — translating each one to the ideograph it resembles
/// (コ to 匚, say) — would be worse. It would rewrite the source's claim
/// into a different claim, and `to_ids()` would no longer round-trip the
/// row it came from.
pub fn is_surrogate_component(c : Char) -> Bool {
  match c {
    '\u{3022}' | 'コ' | 'ユ' | 'リ' | 'ス' => true
    _ => false
  }
}

///|
/// Whether `c` is a CJK radical / component glyph that legitimately occurs
/// as a leaf in IDS data but is not a unified ideograph.
pub fn is_radical_or_component(c : Char) -> Bool {
  let n = c.to_int()
  // Kangxi Radicals
  if n >= 0x2E80 && n <= 0x2EFF {
    return true
  }
  // CJK Radicals Supplement
  if n >= 0x2F00 && n <= 0x2FDF {
    return true
  }
  // CJK Strokes. These are the standard encoding for a named stroke, and
  // the IDS corpus uses them as leaves constantly: 九 is `⿻丿㇈`, 及 is
  // `⿻㇋人`, 亏 is `⿱二㇉`. `is_stroke_like` in structure.mbt has always
  // treated this whole block as non-standalone pieces, so refusing them
  // here meant the generator emitted data the parser then refused to
  // load — silently, because `record_of_row` turns a parse failure into
  // a missing decomposition.
  if n >= 0x31C0 && n <= 0x31EF {
    return true
  }
  // Borrowed glyphs standing in for unencoded stroke shapes. See
  // `is_surrogate_component`.
  if is_surrogate_component(c) {
    return true
  }
  // Ideographic Description Characters are handled separately, but
  // including them here would let a malformed tree swallow them.
  false
}

///|
/// The immediate components of a tree, outermost relation first.
///
/// For a leaf or a component this is empty — "what is 女 made of" is not a
/// question the IDS data answers, and pretending otherwise (by recursing
/// into a different table) would mix two inconsistent sources.
pub fn IdsNode::children(self : IdsNode) -> Array[IdsNode] {
  match self {
    Branch(_, kids) => kids
    _ => []
  }
}

///|
/// The operator at this node, if it is a branch.
pub fn IdsNode::operator(self : IdsNode) -> IdsOperator? {
  match self {
    Branch(op, _) => Some(op)
    _ => None
  }
}

///|
/// Depth of the tree: 0 for a leaf, 1 for a flat decomposition.
pub fn IdsNode::depth(self : IdsNode) -> Int32 {
  match self {
    Branch(_, kids) => {
      let mut deepest = 0
      for kid in kids {
        let d = kid.depth()
        if d > deepest {
          deepest = d
        }
      }
      deepest + 1
    }
    _ => 0
  }
}

///|
/// Every distinct leaf in the tree, in first-appearance order.
///
/// This is what a "which characters contain 口" index is built from. Order
/// is preserved rather than sorted so that repeated calls are stable and
/// the output is diffable.
pub fn IdsNode::leaves(self : IdsNode) -> Array[Char] {
  let out : Array[Char] = []
  collect_leaves(self, out)
  out
}

///|
fn collect_leaves(node : IdsNode, out : Array[Char]) -> Unit {
  match node {
    Leaf(h) => {
      let c = h.to_char()
      if !out.contains(c) {
        out.push(c)
      }
    }
    Component(c) => if !out.contains(c) { out.push(c) }
    Branch(_, kids) =>
      for kid in kids {
        collect_leaves(kid, out)
      }
  }
}

///|
/// Count how many leaves the tree has in total, counting duplicates.
///
/// 品 is `⿱口⿰口口`, so it has 3 of them even though `leaves` returns 1.
pub fn IdsNode::leaf_occurrences(self : IdsNode, target : Char) -> Int32 {
  match self {
    Leaf(h) => if h.to_char() == target { 1 } else { 0 }
    Component(c) => if c == target { 1 } else { 0 }
    Branch(_, kids) => {
      let mut n = 0
      for kid in kids {
        n += kid.leaf_occurrences(target)
      }
      n
    }
  }
}
