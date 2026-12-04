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
