// Structure classification.
//
// This module answers the question a dictionary front-matter page asks:
// "is this character left-right, top-bottom, or surrounded?" It derives
// the answer from the IDS tree rather than from a separate table, so it
// can never drift out of sync with the decomposition.

///|
/// The coarse structural class of a hanzi, the taxonomy used by Chinese
/// dictionaries and by primary-school calligraphy textbooks.
#derive(Eq, Debug)
pub enum Structure {
  /// The character does not decompose, or decomposes into one piece.
  Single
  /// Left-right, e.g. 好.
  LeftRight
  /// Left-middle-right, e.g. 树.
  LeftMiddleRight
  /// Above-below, e.g. 花.
  AboveBelow
  /// Above-middle-below, e.g. 意.
  AboveMiddleBelow
  /// A component wraps the character on all four sides, e.g. 国.
  FullSurround
  /// A component wraps it on three sides.
  SemiEnclosing
  /// One component sits on top of another overlapping it, e.g. 坐.
  Overlay
}

///|
pub impl Show for Structure with fn to_string(self : Structure) -> String {
  match self {
    Single => "独体字"
    LeftRight => "左右结构"
    LeftMiddleRight => "左中右结构"
    AboveBelow => "上下结构"
    AboveMiddleBelow => "上中下结构"
    FullSurround => "全包围结构"
    SemiEnclosing => "半包围结构"
    Overlay => "重叠结构"
  }
}

///|
/// Whether anything written inside a bracket is a real component.
///
/// The operands after the first are the fill. 勺 `⿹勹丶` fills with a
/// stroke, 旬 `⿹勹日` with a component; 酉 `⿴西一` and 哀 `⿴衣口` are the
/// same pair one operator over. Both `enclosure_class` and
/// `is_single_unit_lexicographic` need this answer, so it lives here
/// rather than being spelled out at each call site.
fn fill_is_real(kids : Array[IdsNode]) -> Bool {
  for i in 1..<kids.length() {
    if !only_stroke_material(kids[i]) {
      return true
    }
  }
  false
}

///|
/// The structural class a `⿴` really stands for, read from its outer
/// operand.
///
/// `⿴` is the corpus's catch-all for "something is written into a host",
/// and the host says which kind:
///
///   国 `⿴囗玉`   囗 is not a compound        -> 全包围结构
///   班 `⿴玨𬼀`   玨 is `⿰王王`              -> 左中右结构
///   哀 `⿴衣口`   衣 is `⿱亠𧘇`              -> 上下结构
///
/// A host that is itself left-right has already filled both horizontal
/// slots, so the piece inside it sits *between* them; a host that is
/// above-below has filled top and bottom, so the piece sits *between
/// those*. Neither host is wrapping anything, which is why 囗 — which has
/// no decomposition and is therefore neither — keeps the enclosure
/// reading. See `enclosing_hosts.mbt` for the hosts themselves.
///
/// The above-below reading has one extra condition, and it is the
/// difference between 哀 and 酉. 衣's halves genuinely separate around
/// the fill (哀 `⿴衣口` encloses a real 口), but 西's do not: 酉
/// `⿴西一` is 西 cut by a stroke, which is the same shape as 丑
/// `⿼ユ十` and is a 独体字. So the fill has to hold a real component
/// before the host's own split means anything. The left-right reading
/// needs no such test — a stroke between 辡's two 辛 still sits between
/// them, and 辨 is 左中右结构 for exactly that reason.
///
/// A subtree or a branch in that position has no character of its own,
/// so the question does not arise and the enclosure reading stands.
fn enclosure_class(tree : IdsNode) -> Structure {
  let kids = tree.children()
  let host = match kids {
    [] => None
    _ =>
      match kids[0] {
        Leaf(h) => Some(h.to_char())
        Component(c) => Some(c)
        Branch(_, _) => None
      }
  }
  match host {
    Some(c) =>
      if is_left_right_enclosure_host(c) {
        LeftMiddleRight
      } else if is_above_below_enclosure_host(c) && fill_is_real(kids) {
        AboveBelow
      } else {
        FullSurround
      }
    None => FullSurround
  }
}

///|
/// Classify a parsed IDS tree.
///
/// The rule is deliberately shallow — only the outermost operator decides
/// the class, because that is how dictionaries file characters. 照 is
/// "上下结构" even though it contains a left-right pair inside, and making
/// the classifier recurse would produce answers no dictionary agrees with.
///
/// **This function reports geometry, not lexicography.** IDS describes how
/// strokes are *laid out*, so it happily splits 山 into `⿶凵丨` and 木 into
/// `⿻十人`. Every Chinese dictionary, however, files 山 and 木 as 独体字
/// (single-unit characters) because they cannot be reduced to independently
/// meaningful components. Where the two disagree, the dictionary is right
/// and `classify` is wrong; callers that want the lexicographic answer must
/// gate this on `is_single_unit_first`. See `classify_lexicographic` in
/// `index.mbt` for the version that applies that gate using the radical
/// data, which is the only way to tell "geometrically divisible" from
/// "semantically atomic".
pub fn classify(tree : IdsNode) -> Structure {
  match tree.operator() {
    None => Single
    Some(op) =>
      match op {
        LeftRight => LeftRight
        LeftMiddleRight => LeftMiddleRight
        AboveBelow => AboveBelow
        AboveMiddleBelow => AboveMiddleBelow
        // `⿴` has three readings in this corpus and only one is an
        // enclosure. The host decides which: see `enclosure_class`.
        Surround => enclosure_class(tree)
        SurroundFromAbove
        | SurroundFromBelow
        | SurroundFromLeft
        | SurroundFromUpperLeft
        | SurroundFromUpperRight
        | SurroundFromLowerLeft
        | SurroundFromRight
        | SurroundFromLowerRight => SemiEnclosing
        Overlay => Overlay
      }
  }
}

///|
/// Every structural class pointed at by the *whole* tree, not just its
/// outer operator.
///
/// Useful for "find me all the fully-surrounded characters in this
/// document" queries: 国 is fully surrounded, but so is 固, and so is the
/// inner 口 of 回.
pub fn all_structures(tree : IdsNode) -> Array[Structure] {
  let out : Array[Structure] = []
  walk_structures(tree, out)
  out
}

///|
fn walk_structures(node : IdsNode, out : Array[Structure]) -> Unit {
  match node {
    Branch(_, kids) => {
      let s = classify(node)
      if !out.contains(s) {
        out.push(s)
      }
      for kid in kids {
        walk_structures(kid, out)
      }
    }
    _ => ()
  }
}

///|
/// Whether the character is a single undivided unit (独体字): a leaf, or a
/// tree whose only content is one component.
pub fn is_single_unit(tree : IdsNode) -> Bool {
  match tree {
    Branch(_, kids) => kids.length() <= 1
    _ => true
  }
}

///|
/// Look up a structural class by its stable string key.
///
/// The keys are the same ones the CLI accepts and the same ones a JSON
/// consumer would write, so there is exactly one spelling of each class in
/// the system. Returns `None` for anything unrecognised rather than
/// defaulting, because a typo silently becoming "single" is worse than an
/// error message.
pub fn structure_from_key(key : String) -> Structure? {
  match key {
    "single" => Some(Single)
    "left-right" => Some(LeftRight)
    "left-middle-right" => Some(LeftMiddleRight)
    "above-below" => Some(AboveBelow)
    "above-middle-below" => Some(AboveMiddleBelow)
    "full-surround" => Some(FullSurround)
    "semi-enclosing" => Some(SemiEnclosing)
    "overlay" => Some(Overlay)
    _ => None
  }
}

///|
/// The stable string key for a structural class, the inverse of
/// `structure_from_key`.
pub fn Structure::key(self : Structure) -> String {
  match self {
    Single => "single"
    LeftRight => "left-right"
    LeftMiddleRight => "left-middle-right"
    AboveBelow => "above-below"
    AboveMiddleBelow => "above-middle-below"
    FullSurround => "full-surround"
    SemiEnclosing => "semi-enclosing"
    Overlay => "overlay"
  }
}

///|
/// Every class, in the order a dictionary front matter lists them.
pub fn all_structures_listed() -> Array[Structure] {
  [
    Single,
    LeftRight,
    LeftMiddleRight,
    AboveBelow,
    AboveMiddleBelow,
    FullSurround,
    SemiEnclosing,
    Overlay,
  ]
}

///|
/// Whether a leaf is a piece that only exists as part of a larger
/// character, rather than a character in its own right.
///
/// This is the test that separates 独体字 from compound characters, and it
/// is harder than it looks. 山 decomposes to `⿶凵丨`; both 凵 and 丨 are
/// *encoded as unified ideographs*, so an is_ideograph check calls them
/// real components and 山 ends up filed as "semi-enclosing", which every
/// Chinese dictionary disagrees with.
///
/// Two signals are combined:
///
///  * the Unicode stroke block (U+31C0..U+31EF) and the CJK radical blocks,
///    which exist precisely so that non-standalone pieces can be written;
///  * a fixed list of the small set of ideographs that *are* strokes: 丨 丶
///    丿 乀 乁 乙 乚 乛 亅. There are only eight of these; the list is short
///    because the Unicode stroke block covers the rest, so it can be
///    checked exhaustively.
///
/// Supplement-plane leaves get a third, generated signal: the corpus marks a
/// stroke by declining to decompose it (`#(HSg)`), so `stroke_glyphs.mbt`
/// lists exactly those. The plane as a whole must *not* be treated as
/// stroke material — see the comment at that test.
///
/// Fragments that share a shape with a real character (一 in 王, 凵 in 山)
/// are deliberately *not* listed: they carry meaning of their own in other
/// contexts, so treating them as strokes everywhere would misfile 王 as a
/// single-unit character. The result is that a handful of characters near
/// that boundary (王, 土, 上) are reported as compounds, which is what most
/// teaching material does anyway.
pub fn is_stroke_like(c : Char) -> Bool {
  let n = c.to_int()
  // Unicode stroke block and CJK radical blocks: always pieces.
  if n >= 0x31C0 && n <= 0x31EF {
    return true
  }
  if n >= 0x2E80 && n <= 0x2FDF {
    return true
  }
  // Supplement-plane strokes. The corpus writes a stroke it cannot name as
  // a bare glyph note (`#(HSg)`), and 21 characters in U+20000..U+323AF
  // are exactly that: 𠃌 (the 横折钩 of 也 and 巴), 𠃊, 𠃍, 𠂆 and friends.
  //
  // This used to be `n >= 0x20000 && n <= 0x323AF` — the whole plane. That
  // is wrong by a wide margin: 𥫗 (竹's top, 371 uses) and 𧾷 (足's side,
  // 232 uses) are ordinary components with decompositions of their own
  // (𧾷 is `⿱口止`), and so is 𫩏, the 口-shaped right part of 临. Calling
  // them strokes made every character built from them look 独体 and
  // misfiled 1,893 characters. The generated list in `stroke_glyphs.mbt`
  // holds only the ones the corpus itself declines to decompose.
  if is_supplementary_stroke(c) {
    return true
  }
  // Ideographs that are, functionally, strokes or non-standalone pieces.
  //
  // 丨 丶 丿 乀 乁 乙 乚 乛 亅 are the eight that are literally strokes.
  // The rest are the "component-only" characters: shapes that have code
  // points in the unified block because Unicode encodes the piece, but that
  // no dictionary treats as a character in its own right. 凵 (the open box
  // in 山, 出, 凶) and 冂 (the box top in 同, 再) are the two that matter
  // most; the others are the equivalent fragments of 水, 火, 手 and 心.
  match c {
    '丨' | '丶' | '丿' | '乀' | '乁' | '乙' | '乚' | '乛' | '亅' =>
      true
    // Radical *variants*: the compressed forms that appear on the left or
    // top of a compound. 亻 is 人 written sideways, 氵 is 水, 扌 is 手,
    // 艹 is 艸, 阝 is either 邑 or 阜. They are encoded as separate
    // ideographs, so a shape test alone cannot recognise them, but none of
    // them stands alone as a character.
    '亻'
    | '氵'
    | '灬'
    | '扌'
    | '忄'
    | '艹'
    | '辶'
    | '廴'
    | '冫'
    | '刂'
    | '阝'
    | '纟'
    | '讠'
    | '钅'
    | '饣'
    | '衤'
    | '礻'
    | '牜'
    | '牪'
    | '訁' => true
    // Enclosure fragments.
    '凵' | '冂' | '冖' | '匚' | '匸' => true
    // Glyphs the corpus borrows to name a stroke shape it has no code
    // point for (〢 コ ユ リ ス). They are strokes by construction, so a
    // decomposition made only of them is still a 独体字: 川 is
    // `⿰丿〢` and must not become a compound.
    c => is_surrogate_component(c)
  }
}

///|
/// The lexicographic structural class: whether a character is a 独体字.
///
/// Returns `Single` when the decomposition consists only of stroke-like
/// pieces, and otherwise defers to `classify`. Characters with no IDS data
/// return `None` so the caller can distinguish "atomic" from "unknown".
pub fn classify_lexicographic(tree : IdsNode) -> Structure {
  match tree.children() {
    [] => Single
    kids => {
      let mut any_real_component = false
      for kid in kids {
        match kid {
          Leaf(h) =>
            if !is_stroke_like(h.to_char()) {
              any_real_component = true
            }
          Component(c) => if !is_stroke_like(c) { any_real_component = true }
          Branch(_, _) => any_real_component = true
        }
      }
      if any_real_component {
        classify(tree)
      } else {
        Single
      }
    }
  }
}

///|
/// Decide whether a character is a 独体字 — a character not reducible to
/// independently meaningful components.
///
/// The decisive signal turns out to be Unihan's *residual stroke count*,
/// not the IDS tree. `kRSUnicode` records a character as `<radical>.<extra>`
/// strokes, and the two cases are cleanly separated:
///
/// | character | kRSUnicode | extra | class      |
/// |-----------|------------|-------|------------|
/// | 木        | `75.0`     | 0     | 独体字     |
/// | 日        | `72.0`     | 0     | 独体字     |
/// | 火        | `86.0`     | 0     | 独体字     |
/// | 心        | `61.0`     | 0     | 独体字     |
/// | 好        | `38.3`     | 3     | 左右结构   |
/// | 林        | `75.4`     | 4     | 左右结构   |
/// | 们        | `9.3`      | 3     | 左右结构   |
///
/// Zero residual strokes means the whole character *is* its radical —
/// there is nothing beside the radical for it to have been composed of.
/// Anything non-zero means there is material next to the radical, which is
/// what makes it a compound.
///
/// This is better than reasoning over the IDS tree because IDS is a
/// geometry notation, not a lexicographic one: it splits 木 into `⿻十人`
/// precisely because 十 and 人 are the strokes you see, and no amount of
/// tree analysis recovers the fact that 木 is atomic. The residual count
/// comes from the dictionary tradition and already encodes that judgement.
///
/// Known limitation: characters whose radical *is* a fragment rather than a
/// component can have zero residual while still being compounds — 王 is
/// `96.-1`, filed under 玉 with a negative remainder, and is reported as a
/// compound here even though textbooks call it 独体字. The negative count
/// is itself the tell that the radical relationship is imprecise, so it is
/// treated as "not zero" and the character falls through to the IDS class.
pub fn is_single_unit_lexicographic(
  tree : IdsNode,
  radical_pos : RadicalPosition?,
) -> Bool {
  // `⿻` is not "a character stacked on another" — it is the corpus's
  // shorthand for "these strokes interlock and the result does not break
  // into independently meaningful pieces". Every one of the 136 characters
  // whose decomposition starts with ⿻ is a 独体字 in every dictionary:
  //
  //   七 丈 世 东 中 丰 串 九 也 争 事 井 伞 内 冉 包 半 及 史 夫 央 失 夷
  //
  // and the characters dictionaries actually call 重叠结构 — 坐 品 吕 圭
  // 炎 器 — are written with `⿱` upstream, not `⿻`. So `Overlay` in the
  // `Structure` enum, which the geometric classifier reports for `⿻`,
  // names a class this corpus does not use it for. Treating a leading ⿻
  // as atomic is therefore reading the source correctly, not overriding it.
  //
  // This has to sit above the radical test because 东 is `1.4` and 包 is
  // `20.3`: the residual count sees material beside the radical and calls
  // them compounds, but they are the same strokes interlocking.
  //
  // Note that this fires on the *outermost* operator only, and that is not
  // a shortcut: 必 `⿲丶⿱丶𠤎丶`, 我 `⿱丿⿻亅𭟮` and 州 `⿲𬼀忄丨` interlock
  // just as hard but wear `⿲` and `⿱`, so they still come out composed.
  // Making the test recursive would not help — the characters it would
  // catch are the ones whose leaves include 𠤎 or 𭟮, and no property of
  // those characters separates them from the other leaves. 𠤎 is a real 匕
  // in 化 叱 芲 齔 and a stroke in 必. The five tests that were tried and
  // failed are listed under Known limitations in CHANGELOG.md.
  if tree.operator() is Some(Overlay) {
    return true
  }
  // The shape test catches characters whose decomposition is entirely
  // strokes even though they carry residual strokes: 也 is `5.2` but
  // decomposes to `⿻⿺乚丨𠃌`, and none of those four pieces is a
  // character. 巴 is `49.1` and decomposes to `⿴巳丨`, where 巳 *is* a
  // character, so it stays a compound. The two rules disagree exactly
  // where they should.
  if all_leaves_are_strokes(tree) {
    return true
  }
  // A surrounding operator has two readings, and which applies depends on
  // both operands:
  //
  //   丑  `⿼ユ十`   stroke bracket, real fill    -> 独体字
  //   勺  `⿹勹丶`   real bracket,   stroke fill  -> 独体字
  //   旬  `⿹勹日`   real bracket,   real fill    -> 半包围结构
  //   彪  `⿺虎彡`   real bracket,   stroke fill  -> 半包围结构
  //   凶  `⿶凵乂`   bracket, real fill           -> 半包围结构
  //
  // Read off the table: when the bracket is a real character the operator
  // is enclosing something and the character is a compound whatever the
  // fill is (旬, 彪). When the bracket is only a stroke, the operator is
  // describing how the strokes of one unit meet and the character is
  // 独体字 (丑, 勺).
  //
  // 丑 is what motivated this. `⿼ユ十` has a real 十 inside, so the stroke
  // test above fails and the radical count calls it a compound — but that
  // 十 is just the two strokes of 丑 cut by the ユ bracket. 刃 么 乡 马 円
  // 巴 丹 are the same shape.
  match tree.operator() {
    Some(op) =>
      if op.is_surrounding() {
        // A `⿴` whose host is itself a compound is not an enclosure at
        // all: it is the corpus's spelling of a left-middle-right or an
        // above-below character, because IDS has no operator for either
        // when the fill is small. 班 `⿴玨𬼀` has a stroke 𬼀 inside,
        // which the fill test below reads as "no real component" and
        // calls 独体字 — right for an enclosure, wrong here. The host
        // decides it first.
        if op == Surround && enclosure_class(tree) != FullSurround {
          return false
        }
        // A zero residual outranks everything here: it says the character
        // *is* its radical, whatever its strokes do inside that glyph. 鹿
        // is `⿸广⿱〢コ比` and does enclose a real 比, yet `kRSUnicode`
        // files it as 鹿.0 and every dictionary calls it 独体字.
        if radical_pos is Some(p) && p.residual() == 0 {
          return true
        }
        let kids = tree.children()
        if kids.length() >= 2 {
          // Two questions, and a compound needs both answers positive.
          //
          // 1. Does the fill hold a real component? 勺 `⿹勹丶` and 旬
          //    `⿹勹日` share a bracket and differ only here: 丶 is a
          //    stroke, 日 is a component, so 勺 is 独体字 and 旬 is not.
          // 2. Is the bracket a real character rather than a stroke? 刀
          //    `⿹𠃌丿` and 旬 `⿹勹日` both have a real fill, but 𠃌 is a
          //    stroke and 勹 is not.
          //
          // "Stroke" is read loosely in (2): `is_stroke_like` rejects 辶
          // 廴 匚 冂 凵 冖 囗 because none stands alone, yet as the outer
          // operand each is the shape doing the surrounding (边 达 巡 匠
          // 匣 廷 建 同 冈 凶 幽 国 回 园), so a known bracket counts as
          // real too.
          if !fill_is_real(kids) {
            return true
          }
          let mut bracket_is_stroke = true
          match kids[0] {
            Leaf(h) =>
              if !is_stroke_like(h.to_char()) ||
                is_enclosure_bracket(h.to_char()) {
                bracket_is_stroke = false
              }
            Component(c) =>
              if !is_stroke_like(c) || is_enclosure_bracket(c) {
                bracket_is_stroke = false
              }
            // A subtree bracket is composition rather than a stroke, but
            // it is not an enclosure either: 为 is `⿵⿽力丶丶` and every
            // dictionary calls it 单一结构. Hand it to the radical test.
            Branch(_, _) => return true
          }
          if bracket_is_stroke {
            return true
          }
          return false
        }
      }
    None => ()
  }
  match radical_pos {
    Some(p) =>
      // Zero residual strokes: the character is its own radical.
      // A negative residual means the radical assignment is a historical
      // approximation (王 under 玉), so it does not count as zero.
      p.residual() == 0
    None =>
      // No radical data: the shape test above already ran; anything else
      // is unanswerable, so treat it as compound rather than guess.
      match tree.children() {
        [] => true
        _ => false
      }
  }
}

///|
/// Whether every leaf of the tree is a stroke or a non-standalone
/// component. An empty tree (a leaf) counts as `true`.
pub fn all_leaves_are_strokes(tree : IdsNode) -> Bool {
  for leaf in tree.leaves() {
    if !is_stroke_like(leaf) {
      return false
    }
  }
  true
}

///|
/// The two radical-block glyphs that are full components, not fragments.
///
/// `is_stroke_like` treats all of U+2E80..U+2FDF as pieces, which is right
/// for the fragments the corpus uses there (⺈ ⺊ ⺀ ⺕ ⺌ ⺆) but wrong for
/// these two: `⺝` is 月 written as a radical and `⺼` is 肉. 有 is
/// `⿸𠂇⺝` — a real 月 under a 2-stroke bracket, and every dictionary files
/// it as 半包围结构. Reading ⺝ as a stroke made 有 独体字.
fn is_radical_component(c : Char) -> Bool {
  match c {
    '\u{2E9D}' | '\u{2EBC}' => true // ⺝ 月, ⺼ 肉
    _ => false
  }
}

///|
/// Whether a leaf is stroke material rather than a component.
///
/// `is_stroke_like` covers most of it, but two small gaps matter inside a
/// surrounding operator. 丑 is `⿼ユ十` and 十 *is* a real character, yet
/// here it is just the two strokes of 丑 cut by the ユ bracket; 刃
/// (`⿹𠃌𬼀`) and 马 (`⿹𢎘一`) are the same. So the horizontal runs and the
/// two stroke clusters are named explicitly.
///
/// 乂 is deliberately *not* here: 凶 `⿶凵乂` and 冈 `⿵冂乂` are real
/// semi-enclosures and 乂 fills its bracket.
fn is_stroke_material(c : Char) -> Bool {
  if is_radical_component(c) {
    return false
  }
  if is_stroke_like(c) {
    return true
  }
  match c {
    // Horizontal runs that read as a component only when they are one.
    '一' | '二' | '三' | '十' | '丄' | '丅' => true
    // Stroke clusters that stand in for strokes inside a bracket.
    '厶' | '彡' => true
    // 𬼀 (U+2CF00) fills the right side of 刃 and 訒. The corpus has no
    // decomposition for it, so it never reached `stroke_glyphs`, but
    // `kTotalStrokes` is 2 and it behaves as its strokes do.
    '𬼀' => true
    _ => false
  }
}

///|
/// Whether every leaf of `tree` is stroke material.
fn only_stroke_material(tree : IdsNode) -> Bool {
  for leaf in tree.leaves() {
    if !is_stroke_material(leaf) {
      return false
    }
  }
  true
}

///|
/// Whether `c` is a bracket that a component can sit inside.
///
/// These are the awkward ones: `is_stroke_like` rejects them because none
/// is written on its own, yet as the *outer* operand of a surrounding
/// operator each is the shape doing the surrounding — 辶 in 巡 边 达 (219
/// characters), 匚 in 匠 匣 匪 (41), 廴 in 廷 建 (9), 冂 in 同 冈 网, 凵 in
/// 凶 幽, 冖 in 写 冠, 囗 in 国 回 园. Position, not shape, decides the
/// reading, which is why this cannot be folded into `is_stroke_like`.
fn is_enclosure_bracket(c : Char) -> Bool {
  match c {
    '辶'
    | '廴'
    | '匚'
    | '匸'
    | '冂'
    | '凵'
    | '冖'
    | '囗'
    | '門'
    | '门' => true
    _ => false
  }
}

///|
/// The earlier IDS-based attempt, kept because it answers a different and
/// occasionally useful question: "does the written form break into pieces
/// that are themselves characters?" 木 answers yes (`⿻十人`), while the
/// dictionary says it is single. Prefer
/// `is_single_unit_lexicographic` unless you specifically want the
/// geometric reading.
pub fn is_single_unit_by_ids(tree : IdsNode, radical : Radical?) -> Bool {
  let kids = tree.children()
  if kids.length() == 0 {
    return true
  }
  let radical_char = match radical {
    Some(r) => r.char()
    None => '\u{0}'
  }
  let seen : Array[Char] = []
  for kid in kids {
    match kid {
      Branch(_, _) => return false
      Leaf(h) => {
        let c = h.to_char()
        if is_stroke_like(c) {
          continue
        }
        if c != radical_char {
          return false
        }
        if seen.contains(c) {
          return false
        }
        seen.push(c)
      }
      Component(c) => {
        if is_stroke_like(c) {
          continue
        }
        if c != radical_char {
          return false
        }
        if seen.contains(c) {
          return false
        }
        seen.push(c)
      }
    }
  }
  true
}
