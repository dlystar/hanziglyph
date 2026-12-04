# Changelog

All notable changes to this project are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- `HanziRecord::structure()` now answers for the 80 base-block characters that
  have no IDS line but a zero `kRSUnicode` residual. Those characters *are*
  their radical, so the answer was never missing — only hidden behind a check
  that required a decomposition first. The affected set is the highest-frequency
  single-unit characters in the language (一 人 口 女 又 水 飞 鬼 鹿 身) plus
  radical variants (扌 讠 辶 阝), where returning `None` hid the library's answer
  for exactly the input a caller tries first. Structural coverage rises from
  20,768 to 20,848 characters (99.3%). The 106 characters with a positive
  residual and no decomposition still return `None` — there the radical says
  a component exists and the decomposition truly is absent, so guessing
  `Single` would be wrong.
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
