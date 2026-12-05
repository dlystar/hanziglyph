// GENERATED FILE - do not edit by hand.
//
// Produced by `scripts/build_table.py` from ids_lv2.txt.
//
// Outer operands of `⿴` that are themselves compounds. The corpus
// uses `⿴` for three different shapes and only one of them is an
// enclosure, which is why the operator alone cannot decide the
// class.

///|
/// Left-right characters the corpus uses as a `⿴` outer operand.
///
/// 行 `⿰彳亍`, 辡 `⿰辛辛`, 玨 `⿰王王`, 弜 `⿰弓弓`. A host that
/// already fills both horizontal slots cannot be wrapping anything,
/// so the fill sits between them: 班 `⿴玨𬼀` is 左中右结构.
let left_right_enclosure_hosts : Array[Char] = [
  '\u{5F1C}',
  '\u{73A8}',
  '\u{884C}',
  '\u{8FA1}',
]

///|
/// Above-below characters the corpus uses as a `⿴` outer operand.
///
/// 衣 `⿱亠𧘇` and 西 `⿱一𠁤`. Being listed here says only that the
/// two halves could enclose something, not that they do: 哀 `⿴衣口`
/// puts a real 口 between them and is 上下结构, while 酉 `⿴西一`
/// puts a stroke there and stays 独体字. `enclosure_class` asks
/// `fill_is_real` before trusting this list.
let above_below_enclosure_hosts : Array[Char] = [
  '\u{8863}',
  '\u{897F}',
]

///|
/// Whether `c` fills both horizontal slots on its own.
///
/// Used by `classify` and `is_single_unit_lexicographic` to read an
/// ambiguous `⿴`: a host that is left-right cannot wrap anything,
/// so whatever is written inside it is a middle component.
pub fn is_left_right_enclosure_host(c : Char) -> Bool {
  left_right_enclosure_hosts.contains(c)
}

///|
/// Whether `c` fills top and bottom on its own.
///
/// The vertical counterpart of `is_left_right_enclosure_host`: such
/// a host cannot wrap anything either, so the fill sits between its
/// two halves rather than inside a box.
pub fn is_above_below_enclosure_host(c : Char) -> Bool {
  above_below_enclosure_hosts.contains(c)
}
