// Whitebox tests for the IDS parser's rejection behavior.
//
// These live in whitebox scope for one mechanical reason: `try ... catch`
// binds the raised value as `Error`, and matching a `suberror` variant out
// of an `Error` is only possible inside the package. Asserting on which
// error fired -- rather than on a formatted message -- is worth the extra
// file, because "rejected for the right reason" and "rejected by accident"
// are different facts.

///|
/// The tag of the error `parse_ids` raises for `src`, or `"accepted"`.
fn reject_tag(src : String) -> String {
  try {
    let _ = parse_ids(src)
    "accepted"
  } catch {
    MalformedIds(_) => "malformed_ids"
    NotAnIdeograph(_) => "not_an_ideograph"
    InvalidStrokeCount(_) => "invalid_stroke_count"
    InvalidRadicalNumber(_) => "invalid_radical_number"
  }
}

///|
test "empty sequence is rejected" {
  assert_eq(reject_tag(""), "malformed_ids")
}

///|
test "trailing characters are rejected" {
  // ⿰ consumes exactly two operands; the third character is garbage.
  assert_eq(reject_tag("⿰女子女"), "malformed_ids")
}

///|
test "missing operand is rejected" {
  assert_eq(reject_tag("⿰女"), "malformed_ids")
}

///|
test "a non-IDS character is rejected" {
  assert_eq(reject_tag("⿰女A"), "malformed_ids")
}

///|
test "a bare operator is rejected" {
  assert_eq(reject_tag("⿰"), "malformed_ids")
}

///|
test "unary transform characters are rejected, not dropped" {
  // U+2FFE (HORIZONTAL REFLECTION) and U+2FFF (ROTATION) are unary
  // transforms, so they are outside the acceptance domain on purpose.
  // What matters is *how* they fail: silently skipping them would let a
  // caller believe `⿾好` parsed into something, which is the failure mode
  // that cost real rows in 0.2.0 when ⿽ was unknown.
  assert_eq(reject_tag("⿾好"), "malformed_ids")
  assert_eq(reject_tag("⿿好"), "malformed_ids")
  // The same holds when one appears where an inner operand is expected.
  assert_eq(reject_tag("⿰女⿾"), "malformed_ids")
}

///|
test "every accepted operator round-trips" {
  // One representative per operator in the acceptance domain, so that a
  // future edit to `ids_operator_of` cannot quietly drop one of them.
  let pairs : Array[(Char, String)] = [
    ('⿰', "左右结构"),
    ('⿱', "上下结构"),
    ('⿲', "左中右结构"),
    ('⿳', "上中下结构"),
    ('⿴', "全包围结构"),
    ('⿵', "上包围结构"),
    ('⿶', "下包围结构"),
    ('⿷', "左包围结构"),
    ('⿸', "左上包围结构"),
    ('⿹', "右上包围结构"),
    ('⿺', "左下包围结构"),
    ('⿻', "重叠结构"),
    ('⿼', "右包围结构"),
    ('⿽', "右下包围结构"),
  ]
  for pair in pairs {
    let (op, name) = pair
    let found = ids_operator_of(op).unwrap()
    assert_eq(found.name_zh(), name)
  }
}
