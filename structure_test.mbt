// Tests for structure classification and the radical tables.

///|
test "classify follows the outermost operator only" {
  // 好 = ⿰女子: left-right.
  assert_eq(
    Show::to_string(@hanziglyph.classify(ids("⿰女子"))),
    "左右结构",
  )
  // 花 = ⿱艹化: top-bottom, and the classifier does not care that 化 is
  // itself left-right. Dictionaries file 花 as 上下结构 and so do we.
  assert_eq(
    Show::to_string(@hanziglyph.classify(ids("⿱艹化"))),
    "上下结构",
  )
  // 树 = ⿰木⿰又寸: the outer relation decides.
  assert_eq(
    Show::to_string(@hanziglyph.classify(ids("⿰木⿰又寸"))),
    "左右结构",
  )
  // 国 = ⿴囗玉: fully surrounded.
  assert_eq(
    Show::to_string(@hanziglyph.classify(ids("⿴囗玉"))),
    "全包围结构",
  )
  // 问 = ⿵门口: surrounded from above, which is a semi-enclosure.
  assert_eq(
    Show::to_string(@hanziglyph.classify(ids("⿵门口"))),
    "半包围结构",
  )
  // 达 = ⿺辶大: surrounded from the lower left.
  assert_eq(
    Show::to_string(@hanziglyph.classify(ids("⿺辶大"))),
    "半包围结构",
  )
}

///|
test "a leaf is a single-unit character" {
  assert_eq(Show::to_string(@hanziglyph.classify(ids("山"))), "独体字")
  assert_true(@hanziglyph.is_single_unit(ids("山")))
}

///|
test "abstract operator trees do not invent a decomposition" {
  // ⿰ with only leaves has no inner structure to report, so `depth` is 1
  // and `children` is empty. A caller that wants "what is 山 made of" gets
  // an empty answer rather than a fabricated one.
  let leaf = ids("山")
  assert_eq(leaf.depth(), 0)
  assert_eq(leaf.children().length(), 0)
  assert_true(leaf.operator() is None)
}

///|
test "all_structures reaches nested relations" {
  // 照 = ⿱昭灬 contains a top-bottom relation only at the level recorded.
  let found = @hanziglyph.all_structures(ids("⿱⿰日召灬"))
  let labels = found.map(fn(s) { Show::to_string(s) })
  assert_true(labels.contains("上下结构"))
  assert_true(labels.contains("左右结构"))
}

///|
test "radical table is complete and ordered" {
  let all = @hanziglyph.all_radicals()
  assert_eq(all.length(), 214)
  // Radical 1 is 一 with one stroke; radical 214 is 龠 with nine.
  assert_eq(all[0].1, '一')
  assert_eq(all[0].2, 1)
  assert_eq(all[213].1, '龠')
  assert_eq(all[213].2, 17)
}

///|
test "radical lookup by glyph round trips" {
  for (radical, glyph, _) in @hanziglyph.all_radicals() {
    let found = @hanziglyph.radical_of_glyph(glyph).unwrap()
    assert_eq(found.number(), radical.number())
  }
}

///|
test "radical stroke counts match the traditional chart" {
  assert_eq(@hanziglyph.radical_stroke_count(1), 1) // 一
  assert_eq(@hanziglyph.radical_stroke_count(46), 3) // 山
  assert_eq(@hanziglyph.radical_stroke_count(85), 4) // 水
  assert_eq(@hanziglyph.radical_stroke_count(86), 4) // 火
  assert_eq(@hanziglyph.radical_stroke_count(214), 17) // 龠
  // 禸 is the exception that makes the "radicals 61-115 take four strokes"
  // rule false: it sits at 114 and takes four, while 115 禾 takes five.
  assert_eq(@hanziglyph.radical_stroke_count(114), 4)
  assert_eq(@hanziglyph.radical_stroke_count(115), 5)
}

///|
test "out-of-range radical lookups degrade instead of panicking" {
  // These helpers are used while rendering a radical picker, so a bad
  // number should produce a visible placeholder rather than take the
  // process down.
  assert_eq(@hanziglyph.radical_char(0), '\u{FFFD}')
  assert_eq(@hanziglyph.radical_char(999), '\u{FFFD}')
  assert_eq(@hanziglyph.radical_stroke_count(0), 0)
  assert_eq(@hanziglyph.radical_stroke_count(999), 0)
}

///|
test "ideograph detection covers the extension blocks" {
  assert_true(@hanziglyph.is_ideograph('一')) // base block
  assert_true(@hanziglyph.is_ideograph('㐀')) // extension A
  assert_true(@hanziglyph.is_ideograph('𠀀')) // extension B
  assert_true(@hanziglyph.is_ideograph('豈')) // compatibility
  assert_false(@hanziglyph.is_ideograph('A'))
  assert_false(@hanziglyph.is_ideograph('あ')) // kana, not hanzi
  assert_false(@hanziglyph.is_ideograph('⿰')) // an operator, not a character
}

///|
test "Han rejects non-ideographs" {
  let rejected = try {
    let _ = @hanziglyph.Han::from_char('A')
    false
  } catch {
    NotAnIdeograph(_) => true
    _ => false
  }
  assert_true(rejected)
  let han = @hanziglyph.Han::from_char('山')
  assert_eq(han.code_label(), "U+5C71")
  assert_eq(han.to_char(), '山')
}

// ---------------------------------------------------------------------------
// Lexicographic classification.
//
// These are the tests that pin down the difference between the geometric
// reading of an IDS string and the answer a dictionary gives. They exist
// because the first implementation got every one of them wrong.

///|
test "single-unit characters are recognised despite splitting in IDS" {
  let index = @hanziglyph.load_builtin()
  let single : Array[Char] = [
    '山', '木', '日', '月', '火', '土', '田', '目', '手', '心', '大',
    '足', '刀', '力', '方', '片', '鸟', '长', '马', '也',
  ]
  for c in single {
    let rec = index.get(c).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
}

///|
test "compound characters are not mistaken for single units" {
  let index = @hanziglyph.load_builtin()
  let expected : Array[(Char, String)] = [
    ('好', "左右结构"),
    ('国', "全包围结构"),
    ('照', "上下结构"),
    ('品', "上下结构"),
    ('树', "左右结构"),
    ('花', "上下结构"),
    ('时', "左右结构"),
    ('晴', "左右结构"),
    ('间', "半包围结构"),
    ('们', "左右结构"),
    ('他', "左右结构"),
    ('你', "左右结构"),
    ('休', "左右结构"),
    ('明', "左右结构"),
    ('村', "左右结构"),
    ('林', "左右结构"),
    ('炎', "上下结构"),
    ('淼', "上下结构"),
    ('谢', "左右结构"),
    ('语', "左右结构"),
    ('晶', "上下结构"),
    ('森', "上下结构"),
    ('吕', "上下结构"),
  ]
  for (c, want) in expected {
    let rec = index.get(c).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), want)
  }
}

///|
test "the geometric reading is still available and still differs" {
  let index = @hanziglyph.load_builtin()
  // 木 is 独体字 lexicographically, but its written form genuinely is
  // 十 over 人. Both answers are true of different questions.
  let rec = index.get('木').unwrap()
  assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  assert_eq(Show::to_string(rec.geometric_structure().unwrap()), "重叠结构")
}

///|
test "repeated parts make a compound even when the radical is the part" {
  // 林 is filed under 木 and decomposes to 木 + 木. Being filed under one
  // of its own parts is not enough to make it atomic.
  let index = @hanziglyph.load_builtin()
  let rec = index.get('林').unwrap()
  assert_eq(rec.radical().unwrap().number(), 75)
  assert_eq(Show::to_string(rec.structure().unwrap()), "左右结构")
}

///|
test "zero residual strokes implies a single unit" {
  // This is the rule the classifier rests on, asserted directly so that if
  // it ever stops holding the test says why rather than just "wrong".
  let index = @hanziglyph.load_builtin()
  for
    c in ['木', '日', '火', '心', '土', '目', '手', '足', '大', '刀'] {
    let rec = index.get(c).unwrap()
    assert_eq(rec.radical_pos.unwrap().residual(), 0)
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
  for c in ['好', '们', '休', '林', '炎'] {
    let rec = index.get(c).unwrap()
    assert_true(rec.radical_pos.unwrap().residual() > 0)
    assert_true(Show::to_string(rec.structure().unwrap()) != "独体字")
  }
}

///|
test "a zero residual settles the class even with no IDS" {
  // The radical-only path in `structure()`. Whatever the decomposition
  // situation, a character filed as `<radical>.0` is its own radical with
  // nothing beside it, so the answer is 独体字.
  //
  // Some of these now carry an IDS (the corpus had them all along; see
  // `strip_modifiers` in build_table.py), some still do not. The test
  // asserts the *answer*, not which path produced it, so it keeps holding
  // as more decompositions are recovered — which is the point: the two
  // signals must not disagree.
  let index = @hanziglyph.load_builtin()
  for
    c in ['一', '人', '口', '女', '又', '水', '飞', '鬼', '鹿', '身'] {
    let rec = index.get(c).unwrap()
    assert_eq(rec.radical_pos.unwrap().residual(), 0)
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
}

///|
test "no IDS and positive residual stays unknown" {
  // The complement of the rule above. When the radical says there is
  // material beside the radical glyph but no decomposition survived, the
  // honest answer is "unknown": claiming Single would be guessing.
  //
  // 之 (`4.3`) and 了 (`6.1`) are the two that still fall here; the
  // generator rejects their IDS because it is a bare stroke run, not a
  // structure. 九 and 包 used to be in this list and no longer are —
  // they were recovered by `strip_modifiers` and the CJK Strokes range,
  // which is exactly the kind of change this test is here to notice.
  let index = @hanziglyph.load_builtin()
  for c in ['之', '了'] {
    let rec = index.get(c).unwrap()
    assert_true(rec.ids is None)
    assert_true(rec.radical_pos.unwrap().residual() > 0)
    assert_true(rec.structure() is None)
  }
  // And the recovered ones really did become answerable.
  assert_eq(
    Show::to_string(index.get('九').unwrap().structure().unwrap()),
    "独体字",
  )
  assert_eq(
    Show::to_string(index.get('包').unwrap().structure().unwrap()),
    "独体字",
  )
}

///|
test "the no-IDS fallback agrees with the IDS path where both can answer" {
  // Wherever a character has both signals, the zero-residual shortcut must
  // reach the same verdict as the full tree walk — otherwise the fallback
  // would be a second, silently diverging rule.
  let index = @hanziglyph.load_builtin()
  for
    c in ['木', '日', '火', '心', '土', '目', '耳', '臣', '臼', '身'] {
    let rec = index.get(c).unwrap()
    assert_eq(rec.radical_pos.unwrap().residual(), 0)
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
}

///|
test "structure keys round trip" {
  for s in @hanziglyph.all_structures_listed() {
    let key = s.key()
    let back = @hanziglyph.structure_from_key(key).unwrap()
    assert_eq(back.key(), key)
  }
  // Every listed class round trips, and unknown keys are rejected rather
  // than mapped onto a fallback.
  assert_eq(@hanziglyph.structure_from_key("overlay").unwrap().key(), "overlay")
  assert_true(@hanziglyph.structure_from_key("nonsense") is None)
}

///|
test "positional modifiers do not hide a decomposition" {
  // yi-bai pins down which stroke of a component is used with `[1:]`,
  // `[:-1]`, `[.,]` and friends. The bracket is provenance, not
  // structure, so `strip_modifiers` removes it and the tree survives.
  // Before that, 73 base-block characters were reported as having no
  // decomposition at all purely because of a bracket.
  let index = @hanziglyph.load_builtin()
  let cases : Array[(Char, String)] = [
    ('东', "独体字"),
    ('争', "独体字"),
    ('冉', "独体字"),
    ('函', "独体字"),
    ('尹', "独体字"),
    ('妻', "上下结构"),
    ('曹', "上下结构"),
  ]
  for pair in cases {
    let (c, want) = pair
    let rec = index.get(c).unwrap()
    assert_true(rec.ids is Some(_))
    assert_eq(Show::to_string(rec.structure().unwrap()), want)
  }
}

///|
test "the CJK Strokes block parses as components" {
  // ㇈ ㇉ ㇋ ㇂ ㇇ ㇀ are U+31C0..U+31EF, the standard encoding for a named
  // stroke. `is_stroke_like` always treated the block as non-standalone
  // pieces, but the parser's `is_radical_or_component` did not, so rows
  // containing them were emitted and then silently rejected on load.
  let index = @hanziglyph.load_builtin()
  for c in ['九', '丸', '飞', '亏', '与', '及'] {
    let rec = index.get(c).unwrap()
    assert_true(rec.ids is Some(_))
  }
  assert_eq(
    Show::to_string(index.get('九').unwrap().structure().unwrap()),
    "独体字",
  )
  assert_eq(
    Show::to_string(index.get('飞').unwrap().structure().unwrap()),
    "独体字",
  )
  // 亏 is `⿱二㇉` — a real above-below compound, not a single unit.
  assert_eq(
    Show::to_string(index.get('亏').unwrap().structure().unwrap()),
    "上下结构",
  )
}

///|
test "the two new surrounding operators classify as semi-enclosing" {
  // ⿼ (U+2FFC) and ⿽ (U+2FFD) are ordinary binary composition, and 为
  // is written `⿵⿽力丶丶` upstream. Without them the whole row was
  // dropped.
  let index = @hanziglyph.load_builtin()
  let rec = index.get('为').unwrap()
  assert_eq(rec.ids.unwrap().to_ids(), "⿵⿽力丶丶")
  // 为 is 独体字, not 半包围结构: 汉典, 百度百科 and 康熙字典网 all list it
  // as 单一/独体结构. The `⿵` here describes how the four strokes meet,
  // not a component sitting inside a bracket — the interior is 丶 only.
  // The *geometry* still reads as an enclosure, which is what
  // `geometric_structure` is for.
  assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  assert_eq(
    Show::to_string(rec.geometric_structure().unwrap()),
    "半包围结构",
  )
  assert_eq(@hanziglyph.ids_operator_of('⿽').unwrap().arity(), 2)
  assert_eq(@hanziglyph.ids_operator_of('⿼').unwrap().arity(), 2)
}

///|
test "a leading ⿻ means a single unit, not a stacked compound" {
  // This is the subtle one. `⿻` looks like "one thing on another", and
  // the enum even calls it Overlay, but in this corpus it means "these
  // strokes interlock and the result does not break into independently
  // meaningful pieces". All 136 characters whose decomposition starts
  // with ⿻ are 独体字 in every dictionary; the characters dictionaries
  // call 重叠结构 (坐 品 吕 圭 炎 器) are written with ⿱ upstream, so that
  // class never comes from ⿻ at all.
  let index = @hanziglyph.load_builtin()
  for
    c in [
      '七', '丈', '世', '东', '中', '丰', '串', '九', '也', '争', '事',
      '井', '伞', '内', '冉', '包', '半', '及', '史', '夫', '央', '失',
      '夷',
    ] {
    let rec = index.get(c).unwrap()
    // The decomposition really does start with ⿻ ...
    assert_eq(rec.ids.unwrap().to_ids()[0:1], "⿻")
    // ... and the dictionary reading is still 独体字.
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
  // The geometric reading is unchanged and still calls it Overlay.
  assert_eq(
    Show::to_string(index.get('东').unwrap().geometric_structure().unwrap()),
    "重叠结构",
  )
}

///|
test "genuine stacked characters stay above-below" {
  // The complement of the ⿻ rule: characters that really are one quarter
  // piled on another keep their compound class. 坐 品 吕 圭 炎 器 all
  // decompose with ⿱ upstream, which is why Overlay is never produced
  // for them.
  let index = @hanziglyph.load_builtin()
  for c in ['坐', '品', '吕', '圭', '炎', '器', '照', '想'] {
    let rec = index.get(c).unwrap()
    let s = Show::to_string(rec.structure().unwrap())
    assert_true(s == "上下结构" || s == "上中下结构")
  }
}

///|
test "supplementary-plane components are not strokes" {
  // The plane U+20000..U+323AF holds two very different kinds of glyph.
  // Treating all of it as stroke material was the bug this test pins
  // down: 𥫗 (竹's top, 371 uses), 𧾷 (足's side, 232 uses) and 𫩏 (临's
  // right part) are ordinary components with decompositions of their
  // own — 𧾷 is `⿱口止` — so the characters built from them are
  // compounds, not 独体字.
  assert_true(!@hanziglyph.is_stroke_like('𥫗'))
  assert_true(!@hanziglyph.is_stroke_like('𧾷'))
  assert_true(!@hanziglyph.is_stroke_like('𫩏'))
  // The strokes of the same plane stay strokes: 𠃌 is the 横折钩 of 也
  // and 巴, 𠃊 and 𠃍 are the corner-and-hook pieces of 亡 and 书.
  assert_true(@hanziglyph.is_stroke_like('𠃌'))
  assert_true(@hanziglyph.is_stroke_like('𠃊'))
  assert_true(@hanziglyph.is_stroke_like('𠃍'))
  // The list comes from the corpus, which marks a stroke by declining to
  // decompose it. It is short on purpose: 21 characters, not the plane.
  assert_true(@hanziglyph.is_supplementary_stroke('𠃌'))
  assert_true(!@hanziglyph.is_supplementary_stroke('𥫗'))
  // Outside the plane the test never fires, whatever the character.
  assert_true(!@hanziglyph.is_supplementary_stroke('竹'))
}

///|
test "characters built on supplementary components classify as compounds" {
  // 临 = ⿰〢⿳𠂉丶𫩏. Both 〢 and 𫩏 used to be read as strokes, so the
  // whole tree looked stroke-only and 临 came out 独体字. It is
  // unambiguously 左右结构.
  //
  // 竺 = ⿱𥫗二 and 趵 = ⿰𧾷勺 are the two highest-traffic leaves in the
  // plane (603 characters between them); 劳 = ⿱𫇦力 and 杨 = ⿰木𠃓
  // cover two more shapes.
  let index = @hanziglyph.load_builtin()
  let cases : Array[(Char, String)] = [
    ('临', "左右结构"),
    ('竺', "上下结构"),
    ('趵', "左右结构"),
    ('劳', "上下结构"),
    ('杨', "左右结构"),
    ('姜', "上下结构"),
    ('伟', "左右结构"),
  ]
  for pair in cases {
    let (c, want) = pair
    assert_eq(Show::to_string(index.get(c).unwrap().structure().unwrap()), want)
  }
  // The stroke-only characters in the same plane keep their single class.
  for c in ['也', '习', '书', '巨', '久', '已'] {
    assert_eq(
      Show::to_string(index.get(c).unwrap().structure().unwrap()),
      "独体字",
    )
  }
}

///|
test "a stroke bracket does not make a compound" {
  // IDS uses surrounding operators for two different things: a component
  // wrapping another (旬 `⿹勹日`), and the strokes of one unit meeting
  // (丑 `⿼ユ十`). The bracket decides. Every character below has a
  // stroke-shaped bracket and is 独体字 in 汉典 and 康熙字典.
  let index = @hanziglyph.load_builtin()
  let singles : Array[Char] = [
    '丑', '巨', '久', '已', '刀', '刁', '刃', '勺', '勿', '匀', '匆',
    '匕', '么', '乡', '入', '乃', '也', '习', '书', '马', '鸟', '丹',
    '丼', '丌', '円', '巴', '山', '飞',
  ]
  for c in singles {
    assert_eq(
      Show::to_string(index.get(c).unwrap().structure().unwrap()),
      "独体字",
    )
  }
  // The complement: the same operators with a real bracket *are*
  // enclosures, so these must not be swept up by the rule above.
  let compounds : Array[(Char, String)] = [
    ('凶', "半包围结构"),
    ('冈', "半包围结构"),
    ('句', "半包围结构"),
    ('匈', "半包围结构"),
    ('旬', "半包围结构"),
    ('同', "半包围结构"),
    ('周', "半包围结构"),
    ('问', "半包围结构"),
    ('病', "半包围结构"),
    ('远', "半包围结构"),
    ('句', "半包围结构"),
    ('庄', "半包围结构"),
    ('房', "半包围结构"),
    ('虎', "半包围结构"),
    ('庆', "半包围结构"),
    ('边', "半包围结构"),
    ('达', "半包围结构"),
    ('巡', "半包围结构"),
    ('匠', "半包围结构"),
    ('匣', "半包围结构"),
    ('廷', "半包围结构"),
    ('建', "半包围结构"),
    ('幽', "半包围结构"),
    ('国', "全包围结构"),
    ('回', "全包围结构"),
    ('园', "全包围结构"),
  ]
  for pair in compounds {
    let (c, want) = pair
    assert_eq(Show::to_string(index.get(c).unwrap().structure().unwrap()), want)
  }
  // The bracket test has to be its own list rather than a reading of
  // `is_stroke_like`, because the two groups disagree. 廴 匚 冂 凵 冖 are
  // rejected as pieces (they have no standalone use) and 囗 is a real
  // radical, yet all six surround when they are the outer operand.
  for c in ['廴', '匚', '冂', '凵', '冖'] {
    assert_true(@hanziglyph.is_stroke_like(c))
  }
  assert_true(!@hanziglyph.is_stroke_like('囗'))
}

///|
test "a zero residual still outranks the surrounding operator" {
  // 鹿 is `⿸广⿱〢コ比` and does enclose a real 比, but kRSUnicode files it
  // as 鹿.0 — the character *is* its own radical. Dictionaries call it
  // 独体字, and the residual count is the stronger signal.
  let index = @hanziglyph.load_builtin()
  for c in ['鹿', '风', '鸟'] {
    let rec = index.get(c).unwrap()
    assert_eq(rec.radical_pos.unwrap().residual(), 0)
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
}

///|
test "a left-right host turns ⿴ into left-middle-right" {
  // `⿴` normally means "wraps on all four sides" (国 `⿴囗玉`). The
  // corpus also borrows it where the host is already left-right and the
  // third piece sits in the gap: 班 `⿴玨𬼀` (玨 = ⿰王王), 衔 `⿴行钅`
  // (行 = ⿰彳亍), 辨 `⿴辡𬼀` (辡 = ⿰辛辛). No IDS operator spells
  // "left-middle-right with a default middle", so this is what it looks
  // like instead.
  //
  // The five below are the characters that were wrong: each has a stroke
  // in the middle, so the fill test called it 独体字 and the geometric
  // classifier called it 全包围结构. Neither is right — they are
  // left-middle-right in every dictionary.
  let index = @hanziglyph.load_builtin()
  let cases : Array[(Char, String)] = [
    ('班', "左中右结构"),
    ('衔', "左中右结构"),
    ('辨', "左中右结构"),
    ('辩', "左中右结构"),
    ('辫', "左中右结构"),
  ]
  for pair in cases {
    let rec = index.get(pair.0).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), pair.1)
    // The geometric reading has to agree: `geometric_structure` skips the
    // 独体字 correction but still has to know that this ⿴ is not an
    // enclosure, or the two answers would name different shapes.
    assert_eq(
      Show::to_string(rec.geometric_structure().unwrap()),
      "左中右结构",
    )
  }

  // Every host the generator found, not just the ones that were wrong.
  // 瓣 辦 辧 辬 fill the middle with a real component and used to be
  // classified 全包围结构; 術 衖 衞 and friends are the same shape.
  for
    c in [
      '瓣', '辦', '辧', '辬', '弻', '術', '衖', '衒', '衠', '銜', '鵆',
    ] {
    let rec = index.get(c).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), "左中右结构")
  }
}

///|
test "a non-left-right host leaves ⿴ as an enclosure" {
  // The complement. 囗 has no decomposition at all and is not left-right,
  // so 国 园 回 固 囚 stay fully surrounded. This is the case that would
  // break if the rule read the operator instead of the host.
  let index = @hanziglyph.load_builtin()
  for c in ['国', '园', '回', '固', '囚', '困', '围'] {
    let rec = index.get(c).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), "全包围结构")
  }
  // 囗 is not a left-right host and not an above-below one either, which
  // is why it keeps the enclosure reading rather than being folded into
  // one of the compound readings.
  assert_true(!@hanziglyph.is_left_right_enclosure_host('囗'))
  assert_true(!@hanziglyph.is_above_below_enclosure_host('囗'))
  // 衣 belongs to the other list, and the two must not overlap: a host
  // that were on both would make the order of the two tests decide the
  // answer.
  assert_true(!@hanziglyph.is_left_right_enclosure_host('衣'))
  assert_true(@hanziglyph.is_above_below_enclosure_host('衣'))
}

///|
test "an above-below host turns ⿴ into above-below" {
  // The vertical twin of the 班 rule. 衣 is `⿱亠𧘇`, so 哀 `⿴衣口`
  // writes 口 where the two halves of 衣 meet: the corpus used `⿴`
  // because IDS has no operator for "above-below with a default middle".
  // Both classifiers used to call these 全包围结构 — 25 characters whose
  // only fault was that ⿴ is the wrong operator for their shape.
  let index = @hanziglyph.load_builtin()
  let cases : Array[(Char, String)] = [
    ('哀', "上下结构"),
    ('衰', "上下结构"),
    ('衷', "上下结构"),
    ('亵', "上下结构"),
    ('衮', "上下结构"),
    ('裏', "上下结构"),
    ('褒', "上下结构"),
    ('袌', "上下结构"),
    ('袤', "上下结构"),
    ('裵', "上下结构"),
    ('褢', "上下结构"),
    ('褭', "上下结构"),
    ('褱', "上下结构"),
    ('襃', "上下结构"),
  ]
  for pair in cases {
    let rec = index.get(pair.0).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), pair.1)
    // The geometric reading has to agree, same as for the 左中右 case:
    // `geometric_structure` skips the 独体字 correction but still has to
    // know that this ⿴ is not an enclosure.
    assert_eq(Show::to_string(rec.geometric_structure().unwrap()), pair.1)
  }
}

///|
test "a stroke fill keeps an above-below host out of it" {
  // The condition that separates 哀 from 酉. 西 is `⿱一𠁤` and is listed
  // as an above-below host, but 酉 `⿴西一` fills it with a stroke, which
  // is the same shape as 丑 `⿼ユ十`: 西 cut by a line, not 西 split
  // around a component. So the host's own split means nothing here and
  // the character stays 独体字.
  let index = @hanziglyph.load_builtin()
  assert_true(@hanziglyph.is_above_below_enclosure_host('西'))
  for c in ['酉', '甘', '丼', '叉'] {
    let rec = index.get(c).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), "独体字")
  }
  // And the geometric answer for 酉 has to match, or `geometric_structure`
  // would claim a shape that `structure` then contradicts.
  assert_eq(
    Show::to_string(index.get('酉').unwrap().geometric_structure().unwrap()),
    "全包围结构",
  )
}

///|
test "interlocking under a borrowed operator stays a known limitation" {
  // This test documents behaviour that is wrong by the dictionary and
  // deliberately unfixed. 必 我 州 interlock the same way 也 东 中 do, but
  // the corpus wrote them with `⿲` and `⿱` instead of `⿻`, so the
  // outermost-operator test never sees them.
  //
  // It is pinned rather than fixed because no property of the leaves
  // separates these from real compounds. 𠤎 is a stroke here and a real 匕
  // in 化 叱 芲 齔; five candidate rules were tried against the whole table
  // and every one of them misfiled hundreds of ordinary compounds. See
  // Known limitations in CHANGELOG.md for the list. If a future upstream
  // corpus fixes these rows, this test fails and should be deleted.
  let index = @hanziglyph.load_builtin()
  let cases : Array[(Char, String)] = [
    ('必', "左中右结构"),
    ('我', "上下结构"),
    ('州', "左中右结构"),
  ]
  for pair in cases {
    let rec = index.get(pair.0).unwrap()
    assert_eq(Show::to_string(rec.structure().unwrap()), pair.1)
  }
  // 求 is the counterexample that shows the test is about the operator and
  // not about the characters being hard: it interlock the same way, but
  // `⿺` at the top sends it through the fill test, which gets it right.
  assert_eq(
    Show::to_string(index.get('求').unwrap().structure().unwrap()),
    "独体字",
  )
  // And the characters the ⿻ rule already covers must keep working, or
  // the limitation would have swallowed the fix it sits next to.
  for c in ['也', '东', '中', '木', '七'] {
    assert_eq(
      Show::to_string(index.get(c).unwrap().structure().unwrap()),
      "独体字",
    )
  }
}
