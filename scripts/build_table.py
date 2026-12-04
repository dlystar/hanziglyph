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

    print("rows written        : {}".format(len(rows)))
    print("with IDS            : {}".format(with_decomposition))
    print("skipped, no strokes : {}".format(skipped_no_strokes))
    print("skipped, no radical : {}".format(skipped_no_radical))
    print("skipped, odd IDS    : {}".format(skipped_ids))
    print("output              : {}".format(out_path))


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    build(sys.argv[1], sys.argv[2])
    return 0


if __name__ == "__main__":
    sys.exit(main())
