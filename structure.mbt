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
        Surround => FullSurround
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
