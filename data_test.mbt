// Tests against the compiled-in table.
//
// These are the tests that would catch a bad regeneration of
// `data_table.mbt`: they assert on characters whose values are fixed by the
// Unicode standard and by every Chinese dictionary, so a data regression
// fails here rather than in a user's dictionary UI.

///|
test "builtin table loads every base-block character" {
  // The generator covers U+4E00..U+9FFF exhaustively; Unihan has strokes and
  // a radical position for all 20,992 of them.
  assert_eq(@hanziglyph.builtin_row_count(), 20992)
}

///|
test "load_builtin indexes them all" {
  let index = @hanziglyph.load_builtin()
  assert_eq(index.len(), 20992)
}

///|
test "stroke counts match the dictionary" {
  let index = @hanziglyph.load_builtin()
  let check = fn(c : Char, want : Int32) raise {
    let rec = index.get(c).unwrap()
    assert_eq(rec.stroke_total().unwrap(), want)
  }
  check('一', 1)
  check('山', 3)
  check('好', 6)
  check('国', 8)
  check('照', 13)
  check('龍', 16)
  check('鬱', 29)
}

///|
test "radical positions match the dictionary" {
  let index = @hanziglyph.load_builtin()
  let radical_of = fn(c : Char) -> Int32 {
    index.get(c).unwrap().radical().unwrap().number()
  }
  // 山 is itself radical 46.
  assert_eq(radical_of('山'), 46)
  // 好 is filed under 女 (38) with 3 residual strokes.
  assert_eq(radical_of('好'), 38)
  // 国 is filed under 囗 (31).
  assert_eq(radical_of('国'), 31)
  // 照 is filed under 火 (86).
  assert_eq(radical_of('照'), 86)
}

///|
test "radical and residual strokes agree with the total" {
  let index = @hanziglyph.load_builtin()
  let rec = index.get('好').unwrap()
  let pos = rec.radical_pos.unwrap()
  // 女 takes 3 strokes, plus 3 residual = 6 total.
  assert_eq(pos.implied_total(), 6)
  assert_eq(rec.stroke_total().unwrap(), 6)
}

///|
test "IDS decompositions are parsed, not just stored" {
  let index = @hanziglyph.load_builtin()
  let rec = index.get('好').unwrap()
  let tree = rec.ids.unwrap()
  assert_eq(tree.to_ids(), "⿰女子")
  assert_eq(Show::to_string(rec.structure().unwrap()), "左右结构")
}

///|
test "nested IDS survives the round trip through the table" {
  let index = @hanziglyph.load_builtin()
  let tree = index.get('照').unwrap().ids.unwrap()
  // 照 = ⿱昭灬. The table records one level of decomposition, so 昭 stays
  // a leaf here even though it decomposes further: a single source cannot
  // claim both "照 is split into 昭 and 灬" and "照 is split into 日, 召 and
  // 灬" without contradicting itself.
  assert_eq(tree.depth(), 1)
  assert_eq(tree.to_ids(), "⿱昭灬")
  assert_eq(
    Show::to_string(index.get('照').unwrap().structure().unwrap()),
    "上下结构",
  )
  // The *nested* form is still parseable when a caller supplies it.
  let deep = ids("⿱⿰日召灬")
  assert_eq(deep.depth(), 2)
  assert_eq(deep.leaves().length(), 3)
}

///|
test "surrounded characters classify correctly" {
  let index = @hanziglyph.load_builtin()
  let cls = fn(c : Char) -> String {
    Show::to_string(index.get(c).unwrap().structure().unwrap())
  }
  assert_eq(cls('国'), "全包围结构")
  assert_eq(cls('回'), "全包围结构")
}

///|
test "the vast majority of the table has a decomposition" {
  let index = @hanziglyph.load_builtin()
  let mut with_ids = 0
  for rec in index.records() {
    if rec.ids is Some(_) {
      with_ids += 1
    }
  }
  // 20,768 of 20,992 survive the sanitizer: that is 98.9%. The 224 gaps
  // are characters whose decomposition needs a component the parser has no
  // alphabet for (an unencoded piece, a circled numeral standing in for
  // one). Recording them as "unknown" is honest; inventing a leaf would
  // not be.
  assert_true(with_ids * 1000 >= index.len() * 989)
  assert_true(with_ids < index.len())
}

///|
test "every loaded record has a stroke count and a radical" {
  let index = @hanziglyph.load_builtin()
  for rec in index.records() {
    assert_true(rec.strokes is Some(_))
    assert_true(rec.radical_pos is Some(_))
    let pos = rec.radical_pos.unwrap()
    assert_true(pos.radical().number() >= 1)
    assert_true(pos.radical().number() <= 214)
  }
}

///|
test "component index finds characters built from a component" {
  let index = @hanziglyph.load_builtin()
  // 口 appears as a direct component of 746 characters. The number is
  // smaller than one might guess because the table records one level of
  // decomposition: 国 is "⿴囗玉", so it contains 囗 (the enclosure form)
  // rather than 口, and 照 contains 昭 rather than 日.
  let hits = index.containing('口')
  assert_true(hits.length() > 500)
  // 好 must be among the characters containing 女.
  let with_nv = index.containing('女')
  let found = with_nv.any(fn(h) { h.to_char() == '好' })
  assert_true(found)
}

///|
test "radical index returns characters in residual-stroke order" {
  let index = @hanziglyph.load_builtin()
  let under_ri = index.by_radical(72) // 日
  assert_true(under_ri.length() > 50)
  let mut prev = -1
  for h in under_ri {
    let rec = index.get(h.to_char()).unwrap()
    let residual = rec.radical_pos.unwrap().residual()
    assert_true(residual >= prev)
    prev = residual
  }
}

///|
test "stroke-count index is consistent with the records" {
  let index = @hanziglyph.load_builtin()
  let one_stroke = index.by_stroke_count(1)
  // Ten characters take a single stroke: 一 丨 丶 丿 乙 亅 and the four
  // CJK-stroke-only forms that Unihan also files in the base block.
  assert_eq(one_stroke.length(), 10)
  assert_true(one_stroke.any(fn(h) { h.to_char() == '一' }))
  // And the index agrees with the records it was built from.
  for h in one_stroke {
    assert_eq(index.get(h.to_char()).unwrap().stroke_total().unwrap(), 1)
  }
}
