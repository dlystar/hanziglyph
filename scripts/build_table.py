#!/usr/bin/env python3
"""Build the compiled-in hanzi table for HanziGlyph.

Three upstream sources are merged here, and only here:

  Unihan_IRGSources.txt   Unicode Han Database (UCD)     -> total strokes,
                                                            radical position
  ids_lv2.txt             yi-bai/ids (MIT)               -> IDS decomposition

Both are fetched by `fetch_data.py` into `data/upstream/`. This script
reads them and emits `src/data_table.mbt`, a MoonBit source file holding
one packed string per character.

Why a generated source file instead of a checked-in binary blob:

  * `moon publish` ships source, so the data has to be source anyway;
  * a text table diffs readably in review, which matters when the upstream
    data changes;
  * the parsing cost at startup is one pass over ~21k short strings, which
    is well under a millisecond on wasm.

Packing format, one line per character in the generated array:

    <char> <total_strokes> <radical>.<residual> <ids>

Fields are separated by a single tab. A field that is unknown is the
single character `-`. The IDS field is the IDS string itself (`⿰女子`), or
`-` when the character has no decomposition. This keeps the table human
readable and keeps the MoonBit-side parser to a single `split` call.

Usage:
    python3 scripts/build_table.py data/upstream src/data_table.mbt
"""

import io
import os
import re
import sys


#: Characters outside this range are still loadable at runtime through
#: `HanziIndex::upsert`, they just are not baked into the shipped table.
#: The block is CJK Unified Ideographs proper, the 20,992 characters that
#: cover essentially all running text.
BASE_FIRST = 0x4E00
BASE_LAST = 0x9FFF


def parse_unihan(path):
    """Return {codepoint: (total_strokes, 'radical.residual')}."""
    strokes = {}
    positions = {}
    with io.open(path, encoding="utf-8") as handle:
        for line in handle:
            if not line.startswith("U+"):
                continue
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3:
                continue
            codepoint = int(parts[0][2:], 16)
            field, value = parts[1], parts[2]
            if field == "kTotalStrokes":
                # A handful of characters list several counts, comma
                # separated: mainland convention first, then Taiwan's.
                # The first is the one mainland dictionaries print.
                strokes[codepoint] = value.split(",")[0].strip()
            elif field == "kRSUnicode":
                positions[codepoint] = value.split()[0].strip()
    return strokes, positions


def strip_modifiers(sequence):
    """Remove yi-bai's positional modifiers from an IDS sequence.

    The source annotates an operand with `[...]` when the decomposition
    wants to pin down *which* stroke of the component is used, or from
    which direction it is joined:

        ⿻[1:]亅⿱⿻𠃊一八    东   — take 亅 starting at stroke 1
        ⿻[:-1]丨⿴⿻冂一一    冉   — take 丨 except the last stroke
        ⿻[.,]丿⿻𡿨一        女   — direction flags, not positions
        ⿻[.x]冂丿二一        (inside 身)
        ⿻[2:]丨日            曱

    None of this changes the *structural* relation, which is all this
    library models: 东 is `⿻亅⿱⿻𠃊一八` whether or not you know the
    vertical stroke is indexed from the first one. Dropping the bracket
    keeps the tree and loses only provenance we have no field for.

    This is not a licence to drop anything awkward. The brackets are a
    closed, well-formed part of the syntax; the piece-only glyphs that
    `sanitize` still rejects (〢, コ, ㇈) are a different problem and are
    handled separately, because those appear as *operands* and cannot be
    removed without changing the tree.
    """
    return re.sub(r"\[[^\]]*\]", "", sequence)


def parse_ids(path):
    """Return {codepoint: ids_string}.

    The source format is `<char>\\t<primary>;<alternative>\\t...`, where each
    sequence may carry a trailing parenthesised list of variant flags such
    as `(.,T)`. We take the primary sequence and drop the flags.
    """
    out = {}
    with io.open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if not line or "\t" not in line:
                continue
            parts = line.split("\t")
            head = parts[0]
            if len(head) != 1:
                continue
            primary = parts[1].split(";")[0].strip()
            primary = re.sub(r"\([^)]*\)$", "", primary).strip()
            primary = strip_modifiers(primary).strip()
            if not primary:
                continue
            # `#(H)(.);{一}#(T)(t)` is the source's way of saying "the
            # structure of 一 is just 一, region-dependent". Anything
            # containing `{` or `#` is a placeholder or a bare stroke
            # run rather than a real decomposition, and is better
            # reported as "unknown".
            if "{" in primary or "#" in primary:
                continue
            out[ord(head)] = primary
    return out


#: The CJK Unified Ideographs blocks, mirroring `is_ideograph` in `han.mbt`.
#: Kept as an explicit list rather than one coarse `0x20000..0x3FFFF` range
#: because the generator and the parser must agree exactly: a character the
#: generator emits but the parser rejects disappears silently (see
#: `record_of_row`), which is how 39 characters turned into phantom "no
#: decomposition" rows during development.
IDEOGRAPH_RANGES = (
    (0x4E00, 0x9FFF),  # base block
    (0x3400, 0x4DBF),  # Extension A
    (0x20000, 0x2A6DF),  # Extension B
    (0x2A700, 0x2B739),  # Extension C
    (0x2B740, 0x2B81D),  # Extension D
    (0x2B820, 0x2CEA1),  # Extension E
    (0x2CEB0, 0x2EBE0),  # Extension F
    (0x2EBF0, 0x2EE5D),  # Extension I
    (0x30000, 0x3134A),  # Extension G
    (0x31350, 0x323AF),  # Extension H
    (0xF900, 0xFAFF),  # compatibility ideographs
)


# Glyphs the corpus borrows to name stroke shapes it has no code point for.
# These are not hanzi: none appears as a key in the character table, so
# accepting them as leaves cannot make a caller mistake one for a searchable
# character. `ids.mbt` reports them as `Component` and `is_stroke_like`
# treats them as non-standalone pieces, so a decomposition built only from
# them stays 独体字 (川 is `⿰丿〢`, 丑 is `⿼ユ十`).
#
#   〢  U+3022  two vertical strokes
#   コ  U+30B3  a 横折 corner
#   ユ  U+30E6  a ヨ-shaped bracket
#   リ  U+30EA  two splitting strokes
#   ス  U+30B9  the last stroke of 久
SURROGATE_COMPONENTS = {
    0x3022,
    0x30B3,
    0x30E6,
    0x30EA,
    0x30B9,
}


def is_ideograph(code):
    for lo, hi in IDEOGRAPH_RANGES:
        if lo <= code <= hi:
            return True
    return False


#: IDS operators U+2FF0..U+2FFD.
IDS_OPERATORS = frozenset(chr(0x2FF0 + i) for i in range(14))


def has_structure(sequence):
    """Whether an IDS string is a real decomposition rather than a glyph note.

    yi-bai writes two very different things in the same column:

      * a decomposition — `⿱口止`, the actual composition of the glyph;
      * a glyph note — `#(HSg)`, a description of the strokes themselves.

    Only the first says "this character is built from these pieces". A
    character whose *only* entry is a glyph note is a stroke or a
    non-decomposable fragment: it has no pieces, it *is* a piece.
    """
    primary = sequence.split(";")[0]
    primary = re.sub(r"\([^)]*\)$", "", primary).strip()
    primary = strip_modifiers(primary).strip()
    return any(ch in IDS_OPERATORS for ch in primary)


def collect_stroke_glyphs(path):
    """Return the supplementary-plane characters that are strokes, not hanzi.

    Before this list existed, `is_stroke_like` treated the whole of
    U+20000..U+323AF as stroke material. That is wrong by a wide margin:
    the corpus writes 竹's top as 𥫗 (U+25AD7, 371 uses) and 足's side as
    𧾷 (U+27FB7, 232 uses), and both are ordinary components with their
    own decompositions (`⿱口止` for 𧾷). Calling them strokes made every
    character built from them look 独体, which misfiled 1,893 characters —
    临 among them, whose 𫩏 is a plain 口-shaped component.

    The signal that separates the two groups is in the source itself:
    a stroke is written `#(HSg)`, a component is written with operators.
    """
    strokes = set()
    with io.open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if not line or "\t" not in line:
                continue
            head = line.split("\t")[0]
            if len(head) != 1:
                continue
            code = ord(head)
            if not (0x20000 <= code <= 0x323AF):
                continue
            sequence = line.split("\t")[1]
            if sequence.lstrip().startswith("#") and not has_structure(sequence):
                strokes.add(code)
    return strokes


def collect_enclosure_hosts(rows):
    """Return the `⿴` outer operands that are themselves compounds.

    `⿴` normally means "X wraps Y on all four sides" (国 `⿴囗玉`). The
    corpus also borrows it whenever the host is a compound with a piece
    tucked into it, because IDS has no operator for either of those
    shapes:

        班 `⿴玨𬼀`   玨 is `⿰王王`   -> left-middle-right
        哀 `⿴衣口`   衣 is `⿱亠𧘇`   -> above-below

    The reading is decided by the host, not the fill: a host that is
    itself left-right has already filled both horizontal slots, so what
    is inside sits *between* them; a host that is above-below has already
    filled top and bottom, so what is inside sits *between those*. Either
    way the host cannot be wrapping anything, which is exactly why `囗`
    — which has no decomposition and is therefore neither — keeps the
    enclosure reading.

    The returned mapping is host -> the host's own leading operator
    (`⿰`, `⿱`). Returning every compound host rather than the ones that
    are misclassified today keeps the rule honest: it is a property of
    the decomposition, so a future upstream change that writes a new host
    shows up as a diff here instead of as a silent misfiling.

    `rows` holds packed table lines (`char \\t strokes \\t radical \\t ids`),
    so each one is split before the IDS field can be read.
    """
    parsed = [row.split("\t") for row in rows]
    decomposition = {f[0]: f[3] for f in parsed if len(f) == 4 and f[3] != "-"}
    hosts = {}
    for fields in parsed:
        if len(fields) != 4:
            continue
        ids = fields[3]
        if not ids.startswith("⿴") or len(ids) < 2:
            continue
        host = ids[1]
        host_ids = decomposition.get(host, "")
        # Only `⿰` and `⿱` have a reading that says where the fill goes.
        # `⿻` (井 `⿻廾一`) means the pieces interlock and does not.
        if host_ids[:1] in ("⿰", "⿱"):
            hosts[ord(host)] = host_ids[0]
    return hosts


def sanitize(ids_string):
    """Reject IDS that would need characters outside the parser's alphabet.

    The cjkvi and yi-bai lists both use a few non-ideographic leaves
    (`α`, `ℓ`, `△`, `〇`, circled numerals as stand-ins for unencoded
    components). Those are legitimate in the source but the library
    cannot claim to understand them, so they are dropped rather than
    smuggled in and later rejected at parse time.

    Three ranges deserve a note because they were previously handled
    wrongly:

      * U+2FFC–U+2FFD are `⿼` (surround from right) and `⿽` (surround
        from lower right) — ordinary binary composition operators, not
        exotic ones. 为 is written `⿵⿽力丶丶` upstream, so omitting them
        cost 为 and every character that nests one of them.
      * U+31C0–U+31EF is the CJK Strokes block: the *standard* way to
        write a named stroke. `ids.mbt`'s `is_stroke_like` already treats
        the whole block as non-standalone pieces, so leaving it out here
        meant the runtime accepted data the generator refused to emit.
      * Ideographs are matched against the exact block list above rather
        than a broad `0x20000..0x3FFFF`. yi-bai uses code points in that
        broad range that Unicode has never assigned (U+2CEA2, U+324DC,
        U+327C1) to stand in for components it cannot name; they are not
        characters, and emitting them produced rows the parser dropped.
      * Five glyphs (U+3022, U+30B3, U+30E6, U+30EA, U+30B9) are borrowed
        lookalikes for stroke shapes with no code point; see
        `SURROGATE_COMPONENTS`.
    """
    for ch in ids_string:
        if ch in "\u2ff0\u2ff1\u2ff2\u2ff3\u2ff4\u2ff5\u2ff6\u2ff7\u2ff8\u2ff9\u2ffa\u2ffb\u2ffc\u2ffd":
            continue
        code = ord(ch)
        if is_ideograph(code):
            continue
        if 0x2E80 <= code <= 0x2FDF:
            continue
        if 0x31C0 <= code <= 0x31EF:
            continue
        if code in SURROGATE_COMPONENTS:
            continue
        return None
    return ids_string


def write_stroke_glyphs(codes, out_path):
    """Emit the stroke-glyph list as a MoonBit source file.

    The list is data, not code: it changes when the upstream corpus changes.
    Keeping it in a generated file means `is_stroke_like` never has to carry
    a hand-maintained range, and a new upstream stroke shows up as a diff
    rather than as a silent misclassification.
    """
    items = "".join("  '\\u{{{:X}}}',\n".format(code) for code in sorted(codes))
    content = (
        "// GENERATED FILE - do not edit by hand.\n"
        "//\n"
        "// Produced by `scripts/build_table.py` from ids_lv2.txt.\n"
        "//\n"
        "// Supplement-plane characters the corpus writes as a bare glyph note\n"
        "// (`#(HSg)`), meaning they are strokes rather than decomposable hanzi.\n"
        "// A character with a real decomposition is a component even when it\n"
        "// lives in the same plane: 𧾷 is `⿱口止`, so 跛 is a compound.\n"
        "\n"
        "///|\n"
        "/// Stroke glyphs in the supplementary planes, keyed by code point.\n"
        "let stroke_glyphs : Array[Char] = [\n" + items + "]\n"
        "\n"
        "///|\n"
        "/// Whether `c` is one of those strokes.\n"
        "///\n"
        "/// Used by `is_stroke_like` to decide leaves in U+20000..U+323AF. The\n"
        "/// block is far too wide to treat wholesale: it holds 𥫗 and 𧾷, which\n"
        "/// are components, beside 𠃌 and 𠃊, which are strokes.\n"
        "pub fn is_supplementary_stroke(c : Char) -> Bool {\n"
        "  let n = c.to_int()\n"
        "  if n < 0x20000 || n > 0x323AF {\n"
        "    return false\n"
        "  }\n"
        "  stroke_glyphs.contains(c)\n"
        "}\n"
    )
    with io.open(out_path, "w", encoding="utf-8") as handle:
        handle.write(content)


def write_enclosure_hosts(hosts, out_path):
    """Emit the compound `⿴` hosts as a MoonBit source file.

    Same reasoning as `write_stroke_glyphs`: this is data about how the
    corpus spells things, so it belongs in a generated file that moves
    with the corpus rather than in a hand-written match arm.
    """
    left_right = sorted(code for code, op in hosts.items() if op == "⿰")
    above_below = sorted(code for code, op in hosts.items() if op == "⿱")

    def block(codes):
        return "".join("  '\\u{{{:X}}}',\n".format(code) for code in codes)

    content = (
        "// GENERATED FILE - do not edit by hand.\n"
        "//\n"
        "// Produced by `scripts/build_table.py` from ids_lv2.txt.\n"
        "//\n"
        "// Outer operands of `⿴` that are themselves compounds. The corpus\n"
        "// uses `⿴` for three different shapes and only one of them is an\n"
        "// enclosure, which is why the operator alone cannot decide the\n"
        "// class.\n"
        "\n"
        "///|\n"
        "/// Left-right characters the corpus uses as a `⿴` outer operand.\n"
        "///\n"
        "/// 行 `⿰彳亍`, 辡 `⿰辛辛`, 玨 `⿰王王`, 弜 `⿰弓弓`. A host that\n"
        "/// already fills both horizontal slots cannot be wrapping anything,\n"
        "/// so the fill sits between them: 班 `⿴玨𬼀` is 左中右结构.\n"
        "let left_right_enclosure_hosts : Array[Char] = [\n" + block(left_right) + "]\n"
        "\n"
        "///|\n"
        "/// Above-below characters the corpus uses as a `⿴` outer operand.\n"
        "///\n"
        "/// 衣 `⿱亠𧘇` and 西 `⿱一𠁤`. Being listed here says only that the\n"
        "/// two halves could enclose something, not that they do: 哀 `⿴衣口`\n"
        "/// puts a real 口 between them and is 上下结构, while 酉 `⿴西一`\n"
        "/// puts a stroke there and stays 独体字. `enclosure_class` asks\n"
        "/// `fill_is_real` before trusting this list.\n"
        "let above_below_enclosure_hosts : Array[Char] = [\n" + block(above_below) + "]\n"
        "\n"
        "///|\n"
        "/// Whether `c` fills both horizontal slots on its own.\n"
        "///\n"
        "/// Used by `classify` and `is_single_unit_lexicographic` to read an\n"
        "/// ambiguous `⿴`: a host that is left-right cannot wrap anything,\n"
        "/// so whatever is written inside it is a middle component.\n"
        "pub fn is_left_right_enclosure_host(c : Char) -> Bool {\n"
        "  left_right_enclosure_hosts.contains(c)\n"
        "}\n"
        "\n"
        "///|\n"
        "/// Whether `c` fills top and bottom on its own.\n"
        "///\n"
        "/// The vertical counterpart of `is_left_right_enclosure_host`: such\n"
        "/// a host cannot wrap anything either, so the fill sits between its\n"
        "/// two halves rather than inside a box.\n"
        "pub fn is_above_below_enclosure_host(c : Char) -> Bool {\n"
        "  above_below_enclosure_hosts.contains(c)\n"
        "}\n"
    )
    with io.open(out_path, "w", encoding="utf-8") as handle:
        handle.write(content)


def build(upstream_dir, out_path):
    strokes, positions = parse_unihan(
        os.path.join(upstream_dir, "Unihan_IRGSources.txt")
    )
    decompositions = parse_ids(os.path.join(upstream_dir, "ids_lv2.txt"))

    rows = []
    skipped_no_strokes = 0
    skipped_no_radical = 0
    skipped_ids = 0

    for codepoint in range(BASE_FIRST, BASE_LAST + 1):
        char = chr(codepoint)
        if codepoint not in strokes:
            skipped_no_strokes += 1
            continue
        if codepoint not in positions:
            skipped_no_radical += 1
            continue

        ids = decompositions.get(codepoint)
        if ids is not None:
            cleaned = sanitize(ids)
            if cleaned is None:
                skipped_ids += 1
                ids = None
            else:
                ids = cleaned

        # Escaping: the table is a MoonBit string literal, so `"` and `\`
        # in an IDS would break it. No IDS uses either, but escaping is
        # cheaper than discovering that in a year.
        ids_field = ids.replace("\\", "\\\\").replace('"', '\\"') if ids else "-"
        rows.append(
            "{}\t{}\t{}\t{}".format(char, strokes[codepoint], positions[codepoint], ids_field)
        )

    with_decomposition = sum(1 for row in rows if not row.endswith("\t-"))

    header = """// GENERATED FILE - do not edit by hand.
//
// Produced by `scripts/build_table.py` from:
//   * Unihan_IRGSources.txt - Unicode Han Database (UCD), Unicode 18.0.0
//   * ids_lv2.txt - yi-bai/ids, MIT licensed
//
// {rows} characters, {with_ids} of them with an IDS decomposition.
// Field layout: char \\t total-strokes \\t radical.residual \\t ids

///|
/// The compiled-in hanzi table. One row per character, tab separated.
///
/// Kept as a flat array of strings rather than a nested structure so that
/// `moon`'s code generator emits it as static data instead of a long
/// sequence of constructor calls. That also makes the generated file
/// diffable: a changed upstream row shows up as a one-line change.
///
/// One literal means one top-level segment of 21,000 lines, which trips
/// the `text_segment_excceed` warning; `moon.pkg` turns that warning off
/// for this package and explains why.
let raw_rows : Array[String] = [
""".format(rows=len(rows), with_ids=with_decomposition)

    body = []
    for row in rows:
        body.append('  "{}",'.format(row))

    footer = """
]
"""

    content = header + "\n".join(body) + footer
    with io.open(out_path, "w", encoding="utf-8") as handle:
        handle.write(content)

    stroke_glyphs = collect_stroke_glyphs(
        os.path.join(upstream_dir, "ids_lv2.txt")
    )
    write_stroke_glyphs(stroke_glyphs, os.path.join(os.path.dirname(out_path), "stroke_glyphs.mbt"))

    enclosure_hosts = collect_enclosure_hosts(rows)
    write_enclosure_hosts(
        enclosure_hosts, os.path.join(os.path.dirname(out_path), "enclosing_hosts.mbt")
    )

    print("rows written        : {}".format(len(rows)))
    print("with IDS            : {}".format(with_decomposition))
    print("skipped, no strokes : {}".format(skipped_no_strokes))
    print("skipped, no radical : {}".format(skipped_no_radical))
    print("skipped, odd IDS    : {}".format(skipped_ids))
    print("stroke glyphs       : {}".format(len(stroke_glyphs)))
    print("enclosure hosts     : {}".format(len(enclosure_hosts)))
    print("output              : {}".format(out_path))


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    build(sys.argv[1], sys.argv[2])
    return 0


if __name__ == "__main__":
    sys.exit(main())
