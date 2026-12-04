// HanziGlyph — core types for Hanzi (CJK ideograph) morphology.
//
// The library models four independent facts about an ideograph:
//
//  1. how many strokes it takes to write it          (`StrokeCount`)
//  2. which radical it is filed under                (`Radical`)
//  3. how it decomposes into nested components        (`Ids`)
//  4. what the outer shape of that decomposition is   (`Structure`)
//
// Each fact is stored separately because they are sourced from different
// parts of the Unicode Han Database (Unihan) and they disagree at the edges:
// a character can have two stroke counts (mainland vs. Taiwan conventions)
// while still being filed under exactly one radical.

///|
/// A single Han ideograph.
///
/// Wrapping the code point in a struct rather than passing bare `Char`
/// keeps call sites readable and gives us one place to validate that the
/// input really is an ideograph and not, say, a bopomofo letter.
///
/// ```mbt nocheck
/// let han = @hanziglyph.Han::from_char('山').unwrap()
/// inspect(han.to_char(), content="山")
/// ```
#derive(Eq, Debug)
pub struct Han {
  priv cp : Char
}

///|
/// Construct a `Han` from any `Char`, rejecting anything outside the CJK
/// Unified Ideographs and its extension blocks.
pub fn Han::from_char(c : Char) -> Han raise HanziError {
  if is_ideograph(c) {
    { cp: c, }
  } else {
    raise HanziError::NotAnIdeograph(c)
  }
}

///|
/// The code point backing this hanzi.
pub fn Han::to_char(self : Han) -> Char {
  self.cp
}

///|
/// The uppercase `U+XXXX` form of this hanzi, the form Unihan uses as its
/// primary key.
pub fn Han::code_label(self : Han) -> String {
  let n = self.cp.to_int()
  let hex = n.to_string(radix=16)
  let padded = if hex.length() < 4 {
    "0".repeat(4 - hex.length()) + hex
  } else {
    hex
  }
  "U+" + padded.to_upper()
}

///|
/// Whether `c` lies in one of the CJK Unified Ideographs blocks.
///
/// Coverage is intentionally the Unicode block ranges, not a curated
/// whitelist: the library wants to answer questions about rare ideographs
/// (the extension blocks) rather than only about the common ones.
pub fn is_ideograph(c : Char) -> Bool {
  let n = c.to_int()
  if n >= 0x4E00 && n <= 0x9FFF {
    return true
  }
  // Extension A
  if n >= 0x3400 && n <= 0x4DBF {
    return true
  }
  // Extension B
  if n >= 0x20000 && n <= 0x2A6DF {
    return true
  }
  // Extension C
  if n >= 0x2A700 && n <= 0x2B739 {
    return true
  }
  // Extension D
  if n >= 0x2B740 && n <= 0x2B81D {
    return true
  }
  // Extension E
  if n >= 0x2B820 && n <= 0x2CEA1 {
    return true
  }
  // Extension F
  if n >= 0x2CEB0 && n <= 0x2EBE0 {
    return true
  }
  // Extension I
  if n >= 0x2EBF0 && n <= 0x2EE5D {
    return true
  }
  // Compatibility ideographs
  if n >= 0xF900 && n <= 0xFAFF {
    return true
  }
  // Extension G
  if n >= 0x30000 && n <= 0x3134A {
    return true
  }
  // Extension H
  if n >= 0x31350 && n <= 0x323AF {
    return true
  }
  false
}

///|
/// Errors produced by the library.
///
/// Errors are values, not panics: the library is meant to be driven by
/// data files, and a malformed line in a data file should be reportable
/// without taking the process down.
pub suberror HanziError {
  NotAnIdeograph(Char)
  /// A stroke count of zero or less was supplied.
  InvalidStrokeCount(Int32)
  MalformedIds(String)
  InvalidRadicalNumber(Int32)
}

///|
pub impl Show for HanziError with fn to_string(self : HanziError) -> String {
  match self {
    NotAnIdeograph(c) => "not an ideograph: " + code_point_label(c)
    InvalidStrokeCount(n) =>
      "stroke count must be positive, got " + n.to_string()
    MalformedIds(s) => "malformed ideographic description sequence: " + s
    InvalidRadicalNumber(n) =>
      n.to_string() + " is not a valid Kangxi radical number (1-214)"
  }
}

///|
/// A stable, machine-readable tag for an error variant.
///
/// `try ... catch` binds the raised value as `Error`, so a caller that
/// wants to branch on *which* failure occurred cannot pattern-match on
/// `HanziError` directly in a blackbox context. This tag gives it
/// something to compare against without parsing `to_string()` output.
pub fn HanziError::tag(self : HanziError) -> String {
  match self {
    NotAnIdeograph(_) => "not_an_ideograph"
    InvalidStrokeCount(_) => "invalid_stroke_count"
    MalformedIds(_) => "malformed_ids"
    InvalidRadicalNumber(_) => "invalid_radical_number"
  }
}

///|
/// Render a char as `U+XXXX`, the key format Unihan uses.
pub fn code_point_label(c : Char) -> String {
  let hex = c.to_int().to_string(radix=16)
  let pad = 4 - hex.length()
  let buf = StringBuilder()
  for _ in 0..<pad {
    buf.write_char('0')
  }
  buf.write_string(hex)
  "U+" + buf.to_string().to_upper()
}

///|
pub impl Show for Han with fn to_string(self : Han) -> String {
  self.to_char().to_string()
}
