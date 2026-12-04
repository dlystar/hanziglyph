# Changelog

All notable changes to this project are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- `load_builtin()` now recovers 73 characters that had been losing their
  decomposition without anyone noticing. The rows were in the upstream corpus
  all along; `scripts/build_table.py` discarded them for three different
  reasons, each of which was a bug rather than a policy:

  - **`[...]` positional modifiers were treated as poison.** `东` is
    `⿻[1:]亅⿱⿻𠃊一八`, where `[1:]` says "start at the first stroke of 亅".
    That is provenance about which part of a component is used, not structure,
    so it is now stripped (`strip_modifiers`) and the tree kept. 25 characters.
  - **Two standard operators were missing.** `⿼` (U+2FFC, surround from right)
    and `⿽` (U+2FFD, surround from lower right) are ordinary binary
    composition. `为` is `⿵⿽力丶丶` upstream, so without them both 为 and 為
    were dropped. `IdsOperator` gains `SurroundFromRight` and
    `SurroundFromLowerRight`; both classify as 半包围结构.
  - **The CJK Strokes block was rejected by the generator but accepted by the
    parser.** `九` is `⿻丿㇈` and `飞` is `⿺㇈ⱳ丿丶`, using characters from
    U+31C0–U+31EF. `is_stroke_like` already treated that block as non-
    standalone pieces, and `is_radical_or_component` now does too.

  IDS coverage rises from 20,768 to 20,841 characters (99.3%).

- **A silent drop between the generator and the parser.** `sanitize` accepted
  any code point in `0x20000..0x3FFFF` as an ideograph while `is_ideograph`
  only accepts the real block ranges. yi-bai uses code points in that gap that
  Unicode has never assigned (U+2CEA2, U+324DC, U+327C1) for components it
  cannot name, so 39 rows were emitted and then rejected on load — and because
  `record_of_row` maps a parse failure to a missing decomposition, the
  characters looked like they had no data. Both sides now share one block
  table, and the generator's count and the runtime's count agree exactly.

- `is_radical_or_component` accepts U+31C0–U+31EF (CJK Strokes), matching
  `is_stroke_like`.

### Changed

- `HanziRecord::structure()` treats a leading `⿻` as 独体字. In this corpus
  `⿻` means "these strokes interlock and do not reduce to independently
  meaningful pieces", not "one character stacked on another": all 136
  characters whose decomposition starts with `⿻` are 独体字 in every
  dictionary (七 丈 世 东 中 丰 串 九 也 争 事 井 伞 内 冉 包 半 及 史 夫),
  and the characters dictionaries call 重叠结构 (坐 品 吕 圭 炎 器) are
  written with `⿱` upstream. The geometric reading is unchanged: 木 still
  reports `Overlay` from `geometric_structure()`.

  Consequence: 独体字 rises from 469 to 645, and `by_structure(Overlay)`
  now returns nothing, because that class never comes from this data. The
  enum value stays — it is what `geometric_structure()` reports, and the gap
  between the two readings is the point of having both.

- `HanziRecord::structure()` now answers for characters with no decomposition
  but a zero `kRSUnicode` residual. Those characters *are* their radical, so
  the answer was never missing — only hidden behind a check that required a
  decomposition first. Affects the highest-frequency single-unit characters
  (一 人 口 女 又 水 飞 鬼 鹿 身) plus radical variants (扌 讠 辶 阝). The 97
  characters with a positive residual and no decomposition still return
  `None`: there the radical says a component exists and the decomposition
  truly is absent, so guessing `Single` would be wrong. Structural coverage
  rises to 20,895 characters (99.5%).

- `cmd/main -- stats` reports `with structure` separately from
  `with decomposition`, so the two different coverage numbers cannot be
  confused.

## [0.1.0] - 2026-12-04

First release. The library covers the CJK Unified Ideographs block
(U+4E00–U+9FFF, 20,992 characters) for strokes, radical positions and IDS
decomposition, plus the 214 Kangxi radicals as a table.

### Added

**Core types**

- `Han` — a validated CJK ideograph, with `is_ideograph` covering the base
  block, extensions A–I, and the compatibility blocks.
- `StrokeCount` — total strokes, rejecting non-positive values.
- `Radical` and `RadicalPosition` — the Kangxi 214 filing system, with
  residual stroke counts. Residual counts may be negative, because a character
  that is itself a radical (王, 耂, 肀) is filed under its own radical with a
  compensating offset.
- `HanziError` — `NotAnIdeograph`, `InvalidStrokeCount`, `MalformedIds`,
  `InvalidRadicalNumber`, each carrying the offending value, each with a
  readable `Show` impl.

**IDS**

- `parse_ids` — recursive-descent parser for all twelve ideographic description
  operators (U+2FF0–U+2FFB). Strict: rejects empty input, missing operands,
  arity violations and trailing characters, so a malformed decomposition is
  reported rather than silently truncated.
- `IdsNode` — `Leaf` (a character used as a component) and `Component` (a
  non-character shape such as 氵 or 丿) are distinct constructors.
- `IdsNode::leaves`, `leaf_occurrences`, `depth`, `children`, `operator`,
  `to_ids`. `to_ids` round-trips with `parse_ids`.

**Structural classification**

- `Structure` — eight classes: single-unit, left-right, left-middle-right,
  above-below, above-middle-below, full surround, semi-enclosing, overlay.
- `classify` — pure IDS geometry, deliberately shallow (only the outermost
  operator decides, which is how dictionaries file characters).
- `is_single_unit_lexicographic` — the semantic answer, using the residual
  stroke count as the signal. An IDS tree alone cannot distinguish "composed"
  from "single-unit" because the corpus splits 木 into `⿻十人`; a character
  whose residual is zero is single-unit regardless. Characters whose
  decomposition leaves are all bare strokes (也, 山) are caught by a separate
  rule.

**Index**

- `HanziIndex` — lookup by character, plus four side indexes built lazily on
  first query and invalidated by `upsert`: by radical, by stroke count, by
  component, by structure.
- `HanziRecord` — four independent optional fields, so "unknown" stays
  distinguishable from "zero".

**Data**

- 20,992-row table compiled into the package as `data_table.mbt`. 20,807
  characters have an IDS decomposition (99.1%); 20,768 (98.9%) also pass a
  consistency check against their radical.
- Generated from the Unicode Han Database (`kTotalStrokes`, `kRSUnicode`) and
  `yi-bai/ids` (`ids_lv2.txt`, MIT). The IDS corpus is MIT rather than the more
  commonly cited GPLv2 `cjkvi-ids` precisely so the project can be
  Apache-2.0.
- `load_rows` accepts additional rows in the generator's format, so extension
  block characters can be added without forking the library.

**Tooling**

- `cmd/main` — `info`, `decompose`, `radical`, `contains`, `strokes`,
  `structure`, `radicals`, `stats`.
- Two runnable examples: `examples/dict-card` and `examples/component-search`,
  both exercised by CI.
- CI on Linux, macOS and Windows: `moon check -d`, `moon test`, `moon info`,
  CLI and example smoke runs, and a data-table freshness check that regenerates
  the table and fails if the committed copy differs.

### Known limitations

- One level of decomposition. The IDS corpus is flat, so `depth()` is 1 for
  almost every character.
- A handful of single-unit misclassifications where the decomposition contains
  a real character: 巴 (radical 49.1, decomposes with 巳) and 王 (radical
  96.-1) are reported as composed.
- No stroke order and no glyph geometry. This is morphology, not rendering.

[0.1.0]: https://github.com/dlystar/hanziglyph/releases/tag/v0.1.0
