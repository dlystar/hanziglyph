# Changelog

All notable changes to this project are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.3] - 2026-12-05

### Fixed

- **The IDS acceptance table pointed at fonts that cannot render it.**
  The character column is decorative next to the code point, but a column
  of empty boxes reads as a broken table rather than a reference. On a
  stock macOS only Hiragino Sans GB covers all sixteen code points;
  Songti SC, Arial Unicode MS and the system UI fonts cover none. The note
  above the table now names the font and states what each covers. The four
  characters added in Unicode 4.1 (U+2FFC–U+2FFF) render as a box with a
  diagonal — Hiragino's design for a character it has, not a fallback for
  one it lacks, which is what they had been mistaken for.

## [0.5.2] - 2026-12-05

### Fixed

- **Three example counts in the README were wrong.** `contains 口` prints
  753 and `contains 女` prints 482, not 746 and 480. These are outputs
  quoted verbatim next to the command that produces them, so anyone who
  runs the command gets a different number than the doc promises. Same
  class of defect as the stale "38 tests" fixed in 0.5.1: a figure that
  looks authoritative and is not.

## [0.5.1] - 2026-12-05

### Added

- **The IDS acceptance domain is now stated, not implied.** The README
  previously said "14 operators (U+2FF0–U+2FFD) are supported" and left
  the exclusion of U+2FFE ⿾ (HORIZONTAL REFLECTION) and U+2FFF ⿿
  (ROTATION) to a parenthetical. That is not a specification: a reader
  cannot tell whether the two characters are unimplemented, broken, or
  deliberately out of scope. There is now a table listing every code point
  in the block with its Unicode name and this project's verdict, followed
  by the reason and the migration path if the two ever need to be covered.

  The verdict is unchanged — U+2FF0–U+2FFD are accepted, U+2FFE and U+2FFF
  are rejected — but the *failure mode* is now part of the contract:
  rejecting means raising `MalformedIds("unexpected character U+2FFE")`,
  not silently skipping. Silent skipping is the bug that dropped 39 rows
  in 0.2.0 when ⿽ was unknown, so "excluded" has to mean "loud".

- **A legal-input / expected-output table**, backed by tests rather than
  written by hand: 16 accepted forms (one per operator plus nested cases)
  and 6 rejected forms. `ids_test.mbt` holds the accepted list and
  `ids_wbtest.mbt` the rejected one, so the README table cannot drift from
  what the parser actually does.

### Fixed

- **The project's own metrics.** The submission document still reported
  38 tests, 469 独体字, 12 IDS operators and a 571 KB table. The real
  values are 58 tests, 527 独体字, 14 operators and 586 KB. Numbers that
  lag the code by four releases are what invites "the claim is not
  supported by the repository".

## [0.5.0] - 2026-12-05

### Fixed

- **A `⿴` whose host is a compound is not an enclosure.** `⿴` normally
  means "wraps the fill on all four sides" (国 `⿴囗玉`, 回 `⿴囗口`). The
  corpus also borrows it whenever the host is itself a compound with a
  small piece tucked into it, because IDS has no operator for either of
  those shapes:

      班 `⿴玨𬼀`   玨 is `⿰王王`   -> 左中右
      衔 `⿴行钅`   行 is `⿰彳亍`   -> 左中右
      辨 `⿴辡𬼀`   辡 is `⿰辛辛`   -> 左中右
      弻 `⿴弜㐁`   弜 is `⿰弓弓`   -> 左中右
      哀 `⿴衣口`   衣 is `⿱亠𧘇`   -> 上下

  Both classifiers read the operator and got this wrong in opposite
  directions. `is_single_unit_lexicographic` saw a stroke in the middle
  (𬼀 钅 讠 纟) and called the character 独体字 — correct for an enclosure,
  but these are not enclosures. `classify` reported the geometry as
  全包围结构. 班 衔 辨 辩 辫 were filed as 独体字; 瓣 辦 辧 辬, the 行
  group (術 衖 衒 衠 銜 鵆 衞 衟 …) and the 衣 group (哀 衰 衷 裏 襃 …)
  as 全包围结构.

  The host settles it, and the fill decides only whether the host's own
  split is meant. A host that is left-right has no space left to wrap
  anything, so whatever is inside sits between its two halves — that
  reading holds even when the fill is a stroke, which is why 辨 辫 are
  左中右结构. A host that is above-below works the same way *provided*
  the fill is a real component; 衣's halves genuinely separate around 口
  in 哀, but 西's do not separate around 一 in 酉, which stays 独体字
  just like 丑 `⿼ユ十`.

  The hosts come from the data rather than from a table of exceptions:
  `scripts/build_table.py` now emits `enclosing_hosts.mbt` by collecting
  every `⿴` outer operand whose own decomposition starts with `⿰` or
  `⿱` — four of the former (行 辡 玨 弜), two of the latter (衣 西). A
  future upstream change that writes another host shows up as a diff in
  the generated file.

  囗 has no decomposition at all, so it is on neither list and 国 园 回
  固 囚 困 围 keep the enclosure reading — the case that would break if
  the rule read the operator instead of the host.

  Consequence: 左中右结构 rises from 18 to 39, 上下结构 from 4221 to
  4245, 全包围结构 falls from 106 to 66, 独体字 falls from 532 to 527.
  45 characters change class; the 40 that leave 全包围结构 were already
  compounds, only the label was

  wrong.

## [0.4.0] - 2026-12-04

### Fixed

- **A surrounding operator does not always mean a compound.** IDS uses
  `⿴ ⿵ ⿶ ⿷ ⿸ ⿹ ⿺` for two different things: a component wrapping another
  (旬 `⿹勹日`, 国 `⿴囗玉`), and the strokes of one unit meeting (丑
  `⿼ユ十`, 刀 `⿹𠃌丿`). The classifier reported both as enclosures, so
  丑 巨 久 已 刃 勺 勿 匀 匆 匕 么 乡 马 鸟 丹 丼 円 巴 were filed as
  半包围结构 or 全包围结构 when every dictionary calls them 独体字.

  Two questions now decide it, and a compound needs both: does the fill
  hold a real component, and is the bracket a real character rather than a
  stroke. 勺 `⿹勹丶` and 旬 `⿹勹日` share a bracket and differ only in the
  fill; 刀 `⿹𠃌丿` and 旬 share a real fill and differ only in the bracket.

  Two details were needed to make that work:

  - `辶 廴 匚 冂 凵 冖 囗` are rejected by `is_stroke_like` (none is
    written on its own) yet each surrounds when it is the outer operand —
    辶 alone covers 219 characters (边 达 巡). `is_enclosure_bracket` names
    them so position, not shape, decides the reading.
  - `十 一 二 三 厶 彡 𬼀` are real characters or plain clusters that also
    serve as strokes inside a bracket. 丑's 十 is the two strokes of 丑
    cut by ユ, not a component; 乂 by contrast *is* a component, which is
    why 凶 `⿶凵乂` stays 半包围结构.

  A zero `kRSUnicode` residual still outranks all of it: 鹿 is
  `⿸广⿱〢コ比` and does enclose a real 比, but it is filed as 鹿.0 and is
  独体字 in every dictionary.

  Consequence: 120 characters leave 半包围结构 and 全包围结构 for their
  real class. 独体字 rises from 425 to 532. 班 衔 辨 辩 辫 leave 全包围
  (they are left-middle-right; the `⿴` in their IDS is a geometry quirk
  tracked separately).

### Added

- `IdsOperator::is_surrounding` reports whether an operator belongs to the
  enclosure family, which is the only family where this ambiguity exists.

## [0.3.0] - 2026-12-04

### Fixed

- **The supplementary planes are not all stroke material.** `is_stroke_like`
  treated every code point in `U+20000..U+323AF` as a stroke, on the theory
  that the base block already holds every ideograph in daily use, so a
  supplement-plane leaf must be a fragment. That is wrong by a wide margin:
  the corpus writes 竹's top as `𥫗` (U+25AD7, 371 uses) and 足's side as
  `𧾷` (U+27FB7, 232 uses), and both are ordinary components with
  decompositions of their own — `𧾷` is `⿱口止`. `𫩏`, the 口-shaped right
  half of `临`, is a third. Reading them as strokes made every character
  built on them look 独体字: 临 became 独体字, 竺 and 芼 were filed as
  single units, 伟 and 劳 lost their compounds. 1,893 characters were
  affected.

  The corpus already carries the distinction. A stroke is written as a
  bare glyph note (`#(HSg)`) because there is nothing to decompose; a
  component is written with operators. `scripts/build_table.py` now
  collects exactly those glyph notes into `stroke_glyphs.mbt`, and
  `is_stroke_like` consults that generated list instead of the range. The
  list has 21 entries, of which 10 occur in this dataset: `𠃍` `𠃊` `𠃌`
  `𠂆` `𠃋` `𠄌` `𡿨` `𠃑` `𠃎` `𠄎`.

  Consequence: 227 characters move from 独体字 to their real class —
  117 to 左右结构, 76 to 上下结构, 28 to 半包围结构, 3 to 左中右结构, 3 to
  上中下结构. 独体字 falls from 652 to 425. `也` `习` `书` `巨` `久` `已`,
  whose decompositions are stroke-only, stay 独体字.

### Added

- `is_supplementary_stroke` (generated) reports whether a character is one
  of those stroke glyphs, so callers can tell the two kinds apart without
  re-deriving the corpus rule.

## [0.2.0] - 2026-12-04

### Added

- **Borrowed glyphs for stroke shapes with no code point.** yi-bai writes
  several strokes with whatever character happens to look right, because
  Unicode never encoded them: `〢` (U+3022, two verticals in 川 and 非), `コ`
  (U+30B3, the 横折 of 巨 and 已), `ユ` (U+30E6, the ヨ-shaped bracket of 丑
  and 彐), `リ` (U+30EA, the doubled hook of 帅 and 师) and `ス` (U+30B9,
  the last stroke of 久). They are not hanzi and none appears as a key in
  the character table, so accepting them as leaves cannot make a caller
  mistake one for a searchable character. `is_surrogate_component` names
  them; `is_radical_or_component` accepts them as leaves and
  `is_stroke_like` treats them as non-standalone pieces, so a
  decomposition built only from them stays 独体字.

  Covers three places that had to agree: the generator's `sanitize`, the
  parser's leaf acceptance, and the structure test. IDS coverage rises
  from 20,841 to 20,877 characters.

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
- 必 我 州 are reported as compounds (左中右, 上下, 左中右) although every
  dictionary calls them 独体字. The corpus splits them across an operator
  that does not describe their shape — 必 `⿲丶⿱丶𠤎丶` and 州 `⿲𬼀忄丨`
  borrow `⿲`, 我 `⿱丿⿻亅𭟮` borrows `⿱` — and no local signal separates
  them from real compounds. Five tests were tried against the whole table
  and all failed:
  - "every leaf is a stroke" — 必 我 州 contain 𠤎 𭟮 忄, none of which
    `is_stroke_like` accepts; and relaxing that to "every leaf is a stroke
    or a fragment" misfiles 木 王 土.
  - "the leaves recursively decompose into strokes only" — true of 人 口
    十 巴 力 刀 大 子 山 火 手 心 as well, which would make every character
    built on them 独体字.
  - "the leaf is outside the base block and decomposes into strokes" —
    also true of 𥫗 and 𧾷, the two components whose recovery was the point
    of 0.3.0.
  - "every direct child is stroke material" — 93 candidates, including
    第 算 箍 簋 蹒 韓.
  - "the radical does not appear in the decomposition" — 8,474 characters,
    of which only 132 are single-unit; the rest are ordinary radical
    variants (亻 for 人, 氵 for 水) that the string test cannot see.

  𠤎 shows why: it is a real 匕 in 化 叱 芲 齔 and a stroke in 必. The
  distinction is not in the data, so it stays unfixed rather than being
  special-cased. 求 `⿺⿻𬺰⿰冫⿱丿丶丶` is already correct — it happens to use
  a surrounding operator, which the fill test resolves.
- No stroke order and no glyph geometry. This is morphology, not rendering.

[0.1.0]: https://github.com/dlystar/hanziglyph/releases/tag/v0.1.0
