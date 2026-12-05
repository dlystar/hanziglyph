// Blackbox tests for the IDS parser.

///|
test "parse flat left-right decomposition" {
  let t = ids("⿰女子")
  let kids = t.children()
  assert_eq(kids.length(), 2)
  assert_eq(Show::to_string(kids[0]), "女")
  assert_eq(Show::to_string(kids[1]), "子")
  assert_eq(t.depth(), 1)
}

///|
test "parse nested decomposition" {
  // 昭 = ⿰日召, 照 = ⿱昭灬
  let t = ids("⿱⿰日召灬")
  assert_eq(t.depth(), 2)
  let leaves = t.leaves()
  assert_eq(leaves.length(), 3)
}

///|
test "three-operand operator" {
  let t = ids("⿲木木木")
  assert_eq(t.children().length(), 3)
  assert_eq(t.operator().unwrap().name_zh(), "左中右结构")
}

///|
test "round trip preserves the string" {
  let src = "⿱⿰日召灬"
  assert_eq(ids(src).to_ids(), src)
}

///|
test "ids conformance: accepted forms" {
  // The acceptance domain is U+2FF0..U+2FFD, all fourteen composition
  // operators. Each row here is one of them, plus the nested forms that
  // prove the grammar recurses. The README's "legal input and expected
  // output" table mirrors this list, so the two cannot drift.
  let cases : Array[(String, Int32)] = [
    ("⿰女子", 1),
    ("⿱亠𧘇", 1),
    ("⿲丿丨丶", 1),
    ("⿳亠口冖", 1),
    ("⿴囗玉", 1),
    ("⿵冂人", 1),
    ("⿶凵乂", 1),
    ("⿷匚口", 1),
    ("⿸广木", 1),
    ("⿹戈丿", 1),
    ("⿺辶首", 1),
    ("⿻十人", 1),
    ("⿼ユ十", 1),
    ("⿽丿丶", 1),
    ("⿰女⿱山豆", 2),
    ("⿱⿰日召灬", 2),
  ]
  for pair in cases {
    let (src, depth) = pair
    let t = ids(src)
    assert_eq(t.to_ids(), src)
    assert_eq(t.depth(), depth)
  }
}
