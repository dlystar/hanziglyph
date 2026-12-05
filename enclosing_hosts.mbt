// GENERATED FILE - do not edit by hand.
//
// Produced by `scripts/build_table.py` from ids_lv2.txt.
//
// Outer operands of `⿴` that are themselves left-right characters.
// The corpus uses `⿴` for three different shapes and only one of
// them is an enclosure, which is why the operator alone cannot
// decide the class.

///|
/// Left-right characters the corpus uses as a `⿴` outer operand.
///
/// 行 `⿰彳亍`, 辡 `⿰辛辛`, 玨 `⿰王王`, 弜 `⿰弓弓`. Nothing else
/// in the corpus is both: 衣 is `⿱亠𧘇` and 囗 has no decomposition
/// at all, so neither is listed.
let left_right_enclosure_hosts : Array[Char] = [
  '\u{5F1C}',
  '\u{73A8}',
  '\u{884C}',
  '\u{8FA1}',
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
