// GENERATED FILE - do not edit by hand.
//
// Produced by `scripts/build_table.py` from ids_lv2.txt.
//
// Supplement-plane characters the corpus writes as a bare glyph note
// (`#(HSg)`), meaning they are strokes rather than decomposable hanzi.
// A character with a real decomposition is a component even when it
// lives in the same plane: 𧾷 is `⿱口止`, so 跛 is a compound.

///|
/// Stroke glyphs in the supplementary planes, keyed by code point.
let stroke_glyphs : Array[Char] = [
  '\u{20086}',
  '\u{200C9}',
  '\u{200CA}',
  '\u{200CB}',
  '\u{200CC}',
  '\u{200CD}',
  '\u{200CE}',
  '\u{200D1}',
  '\u{2010C}',
  '\u{2010E}',
  '\u{20544}',
  '\u{20674}',
  '\u{2092C}',
  '\u{21C23}',
  '\u{21FE8}',
  '\u{223A7}',
  '\u{2456A}',
  '\u{2CF01}',
  '\u{2CF02}',
  '\u{2CF04}',
  '\u{3136B}',
]

///|
/// Whether `c` is one of those strokes.
///
/// Used by `is_stroke_like` to decide leaves in U+20000..U+323AF. The
/// block is far too wide to treat wholesale: it holds 𥫗 and 𧾷, which
/// are components, beside 𠃌 and 𠃊, which are strokes.
pub fn is_supplementary_stroke(c : Char) -> Bool {
  let n = c.to_int()
  if n < 0x20000 || n > 0x323AF {
    return false
  }
  stroke_glyphs.contains(c)
}
