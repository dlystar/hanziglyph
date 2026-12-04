// Loading the compiled-in table into a queryable index.
//
// `data_table.mbt` is generated (see `scripts/build_table.py`) and holds one
// tab-separated line per character. This module turns those lines into
// `HanziRecord`s. It is the only place that knows the wire format, so the
// format can change without touching anything else.

///|
/// Split a line on tabs without allocating for the common case.
///
/// `String::split` on MoonBit returns an iterator; materialising it into an
/// array once here is cheaper than calling `.next()` repeatedly and lets the
/// record parser index by field name rather than by count.
fn split_tabs(line : String) -> Array[String] {
  let out = []
  let buf = StringBuilder()
  for c in line {
    if c == '\t' {
      out.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c)
    }
  }
  out.push(buf.to_string())
  out
}

///|
/// Parse one table row into a record.
///
/// Rows are trusted to come from the generator, so a malformed row yields
/// `None` rather than a detailed error: the alternative is threading a
/// position through a parser for input that is never hand-written.
fn record_of_row(line : String) -> HanziRecord? {
  let fields = split_tabs(line)
  if fields.length() < 3 {
    return None
  }
  let char_field = fields[0]
  let mut cp : Char? = None
  for c in char_field {
    cp = Some(c)
    break
  }
  let han = match cp {
    None => return None
    Some(c) => if !is_ideograph(c) { return None } else { { cp: c, } }
  }

  let strokes = match int_of_field(fields[1]) {
    Some(n) => if n > 0 { Some({ total: n, }) } else { None }
    None => None
  }

  let radical_pos = if fields.length() > 2 {
    parse_radical_position(fields[2])
  } else {
    None
  }

  let ids = if fields.length() > 3 && fields[3] != "-" {
    // A malformed decomposition in shipped data means that character is
    // simply missing its IDS, not that the whole table fails to load.
    Some(parse_ids(fields[3])) catch {
      _ => None
    }
  } else {
    None
  }

  Some({ han, strokes, radical_pos, ids, })
}

///|
/// Parse `"radical.residual"`, e.g. `"38.3"`.
///
/// A trailing apostrophe on the radical number marks a simplified radical
/// variant (`120'` for 糸); algebraically it is the same radical, so the
/// apostrophe is dropped rather than modelled.
///
/// The residual count may legitimately be *negative*. A character that is
/// itself a radical (王, 耂, 肀) is filed under its own radical with a
/// residual that compensates for strokes counted inside the radical glyph:
/// U+738B is `96.-1`, i.e. radical 玉 (5 strokes) minus 1 equals the
/// character's 4 strokes. Rejecting negatives silently dropped exactly
/// those characters, so the parser accepts them and lets
/// `implied_total` do the arithmetic.
fn parse_radical_position(field : String) -> RadicalPosition? {
  let cleaned = StringBuilder()
  for c in field {
    if c != '\'' {
      cleaned.write_char(c)
    }
  }
  let parts = split_char(cleaned.to_string(), '.')
  if parts.length() < 2 {
    return None
  }
  let radical = match int_of_field(parts[0]) {
    Some(n) => if n >= 1 && n <= 214 { Some({ number: n, }) } else { None }
    None => None
  }
  let residual = int_of_signed_field(parts[1])
  match (radical, residual) {
    (Some(r), Some(s)) => Some({ radical: r, residual: s, })
    _ => None
  }
}

///|
/// Split on a single character, discarding empty trailing pieces.
fn split_char(s : String, sep : Char) -> Array[String] {
  let out = []
  let buf = StringBuilder()
  for c in s {
    if c == sep {
      out.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c)
    }
  }
  out.push(buf.to_string())
  out
}

///|
/// Parse a decimal integer that may carry a leading `-`.
///
/// Only the residual-stroke field needs this; see `parse_radical_position`
/// for why negatives are legal there.
fn int_of_signed_field(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let negative = s[0] == '-'
  let body = if negative { s[1:].to_owned() } else { s }
  match int_of_field(body) {
    Some(n) => Some(if negative { -n } else { n })
    None => None
  }
}

///|
/// Parse a non-negative decimal integer, returning `None` on anything else.
fn int_of_field(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for c in s {
    let d = c.to_int() - '0'.to_int()
    if d < 0 || d > 9 {
      return None
    }
    acc = acc * 10 + d
  }
  Some(acc)
}

///|
/// Build an index from the compiled-in table.
///
/// This is the call a first-time user makes:
///
/// ```mbt nocheck
/// let index = @hanziglyph.load_builtin()
/// assert_eq(index.len(), 20992)
/// ```
///
/// Parsing ~21k rows takes a few milliseconds; on wasm it is dominated by
/// string allocation, which is why the table format uses tabs rather than
/// JSON.
pub fn load_builtin() -> HanziIndex {
  load_rows(raw_rows)
}

///|
/// Build an index from rows already in memory, in the generated format.
///
/// Exposed so that a caller who has their own data (a subset, an
/// extended set, a test fixture) can use the same code path as the builtin
/// loader instead of reaching for `upsert` in a loop.
pub fn load_rows(rows : Array[String]) -> HanziIndex {
  let index = HanziIndex::new()
  for row in rows {
    match record_of_row(row) {
      Some(rec) => index.upsert(rec)
      None => ()
    }
  }
  index
}

///|
/// Number of rows in the compiled-in table.
///
/// Cheaper than `load_builtin().len()` when all you want is a dataset size
/// to print, because it does not build the side indexes.
pub fn builtin_row_count() -> Int32 {
  raw_rows.length()
}
