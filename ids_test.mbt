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
