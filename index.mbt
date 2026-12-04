// The index: the in-memory database the library queries against.
//
// Everything above this module is pure computation on values you hand it.
// This module is the one place that holds a *table* of hanzi, which is what
// makes questions like "which characters contain 口 as a component" or
// "list every 9-stroke character under radical 日" answerable.
//
// The index is built by loading records, not by reading files: the library
// deliberately has no opinion about storage format, so the same records can
// come from a compiled-in table, a JSON file, or a network response, and
// the core stays usable on `wasm` where there is no filesystem.

///|
/// One row of knowledge about a single hanzi.
///
/// Every field is optional except the character itself, because the four
/// data sources cover different subsets: stroke counts are near-universal,
/// but IDS decompositions exist for roughly a third of the unified set.
/// Modelling "unknown" as `Option` rather than as a sentinel value means
/// callers cannot accidentally treat "we don't know" as "zero".
pub struct HanziRecord {
  han : Han
  strokes : StrokeCount?
  radical_pos : RadicalPosition?
  ids : IdsNode?
}

///|
/// Read the total stroke count, if one was loaded.
pub fn HanziRecord::stroke_total(self : HanziRecord) -> Int32? {
  match self.strokes {
    Some(s) => Some(s.total())
    None => None
  }
}

///|
/// Read the radical, if one was loaded.
pub fn HanziRecord::radical(self : HanziRecord) -> Radical? {
  match self.radical_pos {
    Some(p) => Some(p.radical())
    None => None
  }
}

///|
/// The lexicographic structural class, the one a dictionary front matter
/// would print.
///
/// This is not simply `classify` applied to the IDS tree. IDS is
/// geometrically precise and lexicographically coarse: it writes 木 as
/// `⿻十人` and 日 as `⿴囗一`, which a naive reading turns into 重叠结构 and
/// 全包围结构. Dictionaries call both 独体字. The correction combines the
/// decomposition with the radical, which is the signal that distinguishes
/// "splits into parts" from "is made of strokes that happen to be letters".
///
/// Characters with no decomposition return `None` rather than `Single`:
/// "we have no data" and "this character is atomic" are different claims,
/// and a caller building a 独体字 list should not silently absorb every
/// character the data happens to be missing.
///
/// **Except** when the radical data already settles the question. 185 base
/// block characters have no IDS line — mostly the highest-frequency
/// single-unit characters (一 九 了 之 人 口 女 又 山 水 飞 马 鬼 鹿) plus
/// radical variants (扌 讠 辶 阝). For the 78 of them with zero residual
/// strokes the answer is not missing, it is *known*: Unihan records them as
/// `<radical>.0`, which means the character is its own radical and has
/// nothing beside it. Returning `None` there hides a fact we hold, so the
/// residual test runs first and the IDS tree is only consulted when the
/// radical disagrees. The 106 with positive residual stay `None` — for
/// those the radical says "compound" but the decomposition genuinely is
/// absent, and inventing one would be guessing.
pub fn HanziRecord::structure(self : HanziRecord) -> Structure? {
  match self.ids {
    Some(t) =>
      if is_single_unit_lexicographic(t, self.radical_pos) {
        Some(Single)
      } else {
        Some(classify(t))
      }
    None =>
      match self.radical_pos {
        // Zero residual: the character *is* its radical, so it is atomic
        // by the same rule `is_single_unit_lexicographic` applies.
        Some(p) => if p.residual() == 0 { Some(Single) } else { None }
        None => None
      }
  }
}

///|
/// The raw IDS geometry, ignoring the 独体字 correction.
///
/// Exposed because a calligraphy tool may genuinely want to know that 山
/// occupies the `⿶` shape, even though a dictionary files it as single.
pub fn HanziRecord::geometric_structure(self : HanziRecord) -> Structure? {
  match self.ids {
    Some(t) => Some(classify(t))
    None => None
  }
}

///|
/// A queryable collection of hanzi records.
///
/// Backed by a plain array plus lazily-built side indexes. The side indexes
/// are rebuilt from scratch on every mutation rather than maintained
/// incrementally: for the scale this library targets (tens of thousands of
/// characters, loaded once at startup) incremental maintenance is a source
/// of bugs with no observable benefit.
pub struct HanziIndex {
  priv records : Array[HanziRecord]
  priv positions : Map[Char, Int32]
  /// Radical number -> positions, rebuilt on demand.
  priv by_radical : Map[Int32, Array[Int32]]
  /// Component char -> positions, rebuilt on demand.
  priv by_component : Map[Char, Array[Int32]]
  /// Total strokes -> positions, rebuilt on demand.
  priv by_strokes : Map[Int32, Array[Int32]]
  mut dirty : Bool
}

///|
/// An empty index.
pub fn HanziIndex::new() -> HanziIndex {
  {
    records: [],
    positions: {},
    by_radical: {},
    by_component: {},
    by_strokes: {},
    dirty: false,
  }
}

///|
/// Number of records loaded.
pub fn HanziIndex::len(self : HanziIndex) -> Int32 {
  self.records.length()
}

///|
/// Whether the index holds nothing.
pub fn HanziIndex::is_empty(self : HanziIndex) -> Bool {
  self.records.length() == 0
}

///|
/// Insert or replace the record for a hanzi.
///
/// Replacing rather than appending when the character is already present
/// keeps `len()` meaning "distinct characters known", which is the number
/// anyone printing a dataset size actually wants.
pub fn HanziIndex::upsert(self : HanziIndex, rec : HanziRecord) -> Unit {
  let c = rec.han.to_char()
  match self.positions.get(c) {
    Some(i) => self.records[i] = rec
    None => {
      let i = self.records.length()
      self.records.push(rec)
      self.positions[c] = i
    }
  }
  self.dirty = true
}

///|
/// Look up a single character.
pub fn HanziIndex::get(self : HanziIndex, c : Char) -> HanziRecord? {
  match self.positions.get(c) {
    Some(i) => Some(self.records[i])
    None => None
  }
}

///|
/// Look up by `Han` value.
pub fn HanziIndex::find(self : HanziIndex, h : Han) -> HanziRecord? {
  self.get(h.to_char())
}

///|
/// Rebuild the side indexes if any write has happened since the last build.
///
/// Called by every query entry point, so callers never have to think about
/// it. Kept `priv` because exposing it would only invite callers to build
/// it eagerly and then be surprised when a later `upsert` invalidates it.
fn HanziIndex::ensure_fresh(self : HanziIndex) -> Unit {
  if !self.dirty {
    return
  }
  self.by_radical.clear()
  self.by_component.clear()
  self.by_strokes.clear()
  for i in 0..<self.records.length() {
    let rec = self.records[i]
    match rec.radical_pos {
      Some(p) => {
        let n = p.radical().number()
        match self.by_radical.get(n) {
          Some(list) => list.push(i)
          None => self.by_radical[n] = [i]
        }
      }
      None => ()
    }
    match rec.strokes {
      Some(s) => {
        let n = s.total()
        match self.by_strokes.get(n) {
          Some(list) => list.push(i)
          None => self.by_strokes[n] = [i]
        }
      }
      None => ()
    }
    match rec.ids {
      Some(tree) =>
        for leaf in tree.leaves() {
          match self.by_component.get(leaf) {
            Some(list) => list.push(i)
            None => self.by_component[leaf] = [i]
          }
        }
      None => ()
    }
  }
  self.dirty = false
}

///|
/// All characters filed under Kangxi radical `n`.
///
/// Sorted by residual stroke count, which is the order a paper dictionary
/// uses and therefore the order a "look it up by radical" UI wants.
pub fn HanziIndex::by_radical(self : HanziIndex, n : Int32) -> Array[Han] {
  self.ensure_fresh()
  let out : Array[Han] = []
  match self.by_radical.get(n) {
    Some(list) => {
      let recs = []
      for i in list {
        recs.push(self.records[i])
      }
      recs.sort_by(fn(a, b) {
        let ra = match a.radical_pos {
          Some(p) => p.residual()
          None => 0
        }
        let rb = match b.radical_pos {
          Some(p) => p.residual()
          None => 0
        }
        ra.compare(rb)
      })
      for r in recs {
        out.push(r.han)
      }
    }
    None => ()
  }
  out
}

///|
/// All characters that use `component` anywhere in their IDS tree.
///
/// This is the query that a "which characters are built from 口" study tool
/// needs, and the one that is painful to do without a dedicated index
/// because it requires walking every decomposition.
pub fn HanziIndex::containing(
  self : HanziIndex,
  component : Char,
) -> Array[Han] {
  self.ensure_fresh()
  let out : Array[Han] = []
  match self.by_component.get(component) {
    Some(list) =>
      for i in list {
        out.push(self.records[i].han)
      }
    None => ()
  }
  out
}

///|
/// All characters with exactly `n` total strokes.
pub fn HanziIndex::by_stroke_count(self : HanziIndex, n : Int32) -> Array[Han] {
  self.ensure_fresh()
  let out : Array[Han] = []
  match self.by_strokes.get(n) {
    Some(list) =>
      for i in list {
        out.push(self.records[i].han)
      }
    None => ()
  }
  out
}

///|
/// All characters of a given structural class.
///
/// Linear scan rather than an index: structure is derived from IDS and
/// there are only nine classes, so the scan is simple and the index would
/// be almost as large as the data.
pub fn HanziIndex::by_structure(
  self : HanziIndex,
  want : Structure,
) -> Array[Han] {
  let out : Array[Han] = []
  for rec in self.records {
    match rec.structure() {
      Some(s) => if s == want { out.push(rec.han) }
      None => ()
    }
  }
  out
}

///|
/// Every record, in insertion order.
pub fn HanziIndex::records(self : HanziIndex) -> Array[HanziRecord] {
  self.records.copy()
}
