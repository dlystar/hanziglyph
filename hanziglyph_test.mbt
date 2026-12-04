// Blackbox tests run against the package's public API. Use `@hanziglyph` to import.
// Prefer high-level behaviors over implementation details.
// Run `moon test` to execute and `moon test --update` to refresh snapshots.
//
// This file holds the shared helper the other blackbox suites use. It lives
// in a `_test.mbt` file because all of them share one scope.

///|
/// Parse an IDS string, turning a malformed one into a test failure.
///
/// The parser raises rather than returning `Result`, which is right for
/// callers but noisy in tests: every known-good sequence would otherwise
/// need a `try`. Malformed-input tests use `reject_tag` (in the whitebox
/// suite) so they can still assert on *which* error fired.
fn ids(src : String) -> @hanziglyph.IdsNode {
  @hanziglyph.parse_ids(src) catch {
    _ => fail_unexpected(src)
  }
}

///|
/// Called only from the `catch` above. Split out so that the failing call
/// is not inside a `try` block, which would make the compiler demand an
/// error type on the enclosing function.
fn fail_unexpected(src : String) -> @hanziglyph.IdsNode {
  abort("unexpected malformed IDS: " + src)
}
