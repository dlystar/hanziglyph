# HanziGlyph

**A Hanzi morphology engine for MoonBit.** Strokes, radicals, IDS decomposition,
structural classification and component lookup — over the full 20,992-character
CJK Unified Ideographs block, compiled into the binary, no network at runtime.

```moonbit nocheck
let index = @hg.load_builtin()
let rec = index.get('好').unwrap()
println(rec.stroke_total().unwrap())   // 6
println(rec.structure().unwrap())      // LeftRight
println(rec.ids.unwrap().to_ids())     // ⿰女子
```

```
$ moon run cmd/main -- info 好
好  U+597D
strokes     : 6画
radical     : 第38部 女 (3 residual strokes)
structure   : 左右结构
decomposes  : ⿰女子
components  : 女, 子
```

---

## The problem

Hanzi are not opaque pictures. They are built from a small set of strokes, arranged
into components, arranged into characters, in one of a handful of ways. Every serious
Chinese-language tool depends on that structure being available as data:

- a dictionary that groups characters by radical and stroke count;
- a handwriting trainer that drills components instead of whole glyphs;
- a font tool that checks whether a new glyph respects its character's composition;
- a search box that answers "show me every character with 口 on the left";
- a teaching app that explains *why* 想 is 相 above 心.

None of that needs a font, a renderer, or an image. It needs four numbers and a tree
per character. That data exists — Unicode's Unihan database and the IDS decomposition
corpus — but it exists as tab-separated text files meant for Unicode's own tooling, not
as a library. Every project that wants morphology re-implements the parsing,
re-discovers the edge cases, and re-derives the radical-to-stroke-count table.

HanziGlyph is that library, for MoonBit. It ships the parsing, the 214-radical table,
a strict IDS parser, a structural classifier and four indexes — and the data,
compiled in.

### Why MoonBit

MoonBit compiles to wasm, js and native from one source, has predictable performance,
and its package registry is young enough that core data libraries are still missing.
Hanzi morphology is a good fit for the language: the work is tree walking and table
lookup, the data is a few hundred kilobytes, and the natural deployment target is a
browser — which is where Chinese language tools increasingly live.

---

## What it does

| Capability | API |
| --- | --- |
| Character validation (incl. extensions A–I) | `is_ideograph(Char)` |
| Total strokes | `HanziRecord::stroke_total()` |
| Radical number, glyph, residual strokes | `HanziRecord::radical()`, `Radical::number/char` |
| The 214 Kangxi radicals as a table | `all_radicals()`, `radical_char(n)` |
| IDS parse, re-serialise, depth, leaves | `parse_ids(String)`, `IdsNode::to_ids/depth/leaves` |
| Structural classification (8 classes) | `HanziRecord::structure()`, `classify(IdsNode)` |
| Index by radical / strokes / component / structure | `HanziIndex::by_radical/by_stroke_count/containing/by_structure` |

### Structural classification

The classifier answers "how is this character laid out?". The interesting half of the
work is *distinguishing single-unit characters from composed ones* — the geometric IDS
tree alone gets it wrong, because the decomposition corpus happily splits a single-unit
character into stroke-like fragments (`木` → `⿻十人`).

The library resolves this the way a lexicographer does: a character whose residual
stroke count is zero is single-unit, regardless of what its IDS says. That signal lives
in `RadicalPosition`, and it is why `木`, `日`, `火`, `心` and `土` classify correctly
while `相`, `花`, `们` and `照` do not get mistaken for single units. Characters whose
leaves are all bare strokes (`也`, `山`) are caught by a separate rule.

Distribution over the shipped table:

```
独体字            469      半包围结构       1450
左右结构        14399      重叠结构          74
左中右结构         14      上中下结构        114
上下结构         4131      全包围结构        117
```

---

## Install

Requires the MoonBit toolchain (`moon version` should print 0.1.20261126 or newer).

```sh
moon add edseldeng/hanziglyph
```

Then declare the import in your package's `moon.pkg`:

```
import { "edseldeng/hanziglyph" @hg }
```

No data download, no build step. The table is compiled in — see [Data](#data) for what
that costs and why.

**Supported targets:** `wasm`, `js`, `native`. The library itself has no I/O; the
bundled CLI uses `moonbitlang/x/sys` for arguments.

---

## Quick start

```moonbit nocheck
///|
fn main {
  let index = @hg.load_builtin()

  // Look a character up.
  match index.get('照') {
    Some(rec) => {
      println(rec.han.code_label()) // U+7167
      println(rec.stroke_total().unwrap()) // 13
      println(rec.structure().unwrap()) // AboveBelow
      println(rec.ids.unwrap().to_ids()) // ⿱昭灬
    }
    None => println("not in the table")
  }

  // Or the other direction: everything built from 口.
  let with_kou = index.containing('口')
  println(with_kou.length()) // 746
}
```

Parsing IDS you already have as a string:

```moonbit nocheck
match @hg.parse_ids("⿰女子") {
  Ok(tree) => {
    println(tree.depth())        // 1
    println(tree.leaves())       // [女, 子]
    println(tree.to_ids())       // ⿰女子  (round-trips)
  }
  Err(e) => println(e)           // MalformedIds("...")
}
```

Parsing is strict: it rejects empty strings, trailing operands, missing operands, and
operators with the wrong arity (`⿲` and `⿳` take three, the rest take two). A malformed
decomposition is a bug in your data, and the parser says so rather than guessing.

---

## API

### Records and the index

```moonbit nocheck
///|
pub struct HanziRecord {
  han : Han // the character
  strokes : StrokeCount? // total strokes
  radical_pos : RadicalPosition? // radical number + residual strokes
  ids : IdsNode? // decomposition tree
}
```

Four independent optional fields. A character can have strokes without a decomposition,
or a radical without strokes; the API never substitutes a placeholder, so "unknown" stays
distinguishable from "zero".

```moonbit nocheck
HanziRecord::stroke_total() -> Int?
HanziRecord::radical() -> Radical?
HanziRecord::structure() -> Structure?            // lexicographic: respects single-unit
HanziRecord::geometric_structure() -> Structure?  // pure IDS geometry, no semantics
```

Two classifiers are exposed deliberately. `structure()` is the one you want;
`geometric_structure()` exists because the difference between them *is* the single-unit
problem, and callers comparing the two can see it for themselves.

```moonbit nocheck
HanziIndex::get(Char) -> HanziRecord?
HanziIndex::find(Han) -> HanziRecord?
HanziIndex::by_radical(Int) -> Array[Han]
HanziIndex::by_stroke_count(Int) -> Array[Han]
HanziIndex::containing(Char) -> Array[Han]
HanziIndex::by_structure(Structure) -> Array[Han]
HanziIndex::records() -> Array[HanziRecord]
HanziIndex::upsert(HanziRecord) -> Unit
HanziIndex::len() -> Int
```

The four side indexes are built lazily on first query and invalidated by `upsert`, so
loading plus a single lookup never pays for indexes you do not use.

### Radicals and strokes

```moonbit nocheck
Radical::from_number(38)          // Radical, raises on out-of-range
Radical::number() -> Int
Radical::char() -> Char           // 女
radical_char(38) -> Char
radical_stroke_count(38) -> Int   // 3
radical_of_glyph('女') -> Radical?
all_radicals() -> Array[(Radical, Char, Int)]
```

`radical_stroke_count` is authoritative data, not a formula. The 214-radical table has
genuine irregularities — 禸 (114) is 4 strokes, 龠 (214) is 17 — so deriving them would
be wrong.

`RadicalPosition::implied_total()` returns residual + radical strokes, a useful
cross-check against `kTotalStrokes` and sometimes the only stroke count available.

### Decomposition trees

```moonbit nocheck
pub enum IdsNode {
  Leaf(Han)                        // a character used as a component
  Component(Char)                  // a non-character component (radical form, stroke)
  Branch(IdsOperator, Array[IdsNode])
}

IdsNode::leaves() -> Array[Char]          // deduplicated, first-seen order
IdsNode::leaf_occurrences(Char) -> Int    // counts repeats: 品 has 3 × 口
IdsNode::depth() -> Int
IdsNode::to_ids() -> String
IdsNode::children() -> Array[IdsNode]
IdsNode::operator() -> IdsOperator?
```

`Leaf` and `Component` are separate constructors because they mean different things to a
consumer: a `Leaf` is a character you can recurse into, a `Component` is a shape (氵, 亻,
丿) you cannot.

All twelve IDS operators (U+2FF0–U+2FFB) are represented, with `arity()` and a Chinese
`name_zh()` (左右, 上下, 包围…).

### Loading

```moonbit nocheck
load_builtin() -> HanziIndex              // the 20,992-character table
load_rows(Array[String]) -> HanziIndex    // parse your own rows
builtin_row_count() -> Int
```

`load_rows` takes the same tab-separated format the generator emits, so you can extend
the table with characters from the extension blocks without forking the library.

### Errors

```moonbit nocheck
///|
pub suberror HanziError {
  NotAnIdeograph(Char)
  MissingStrokeCount(Char)
  MissingRadical(Char)
  MalformedIds(String)
  InvalidRadicalNumber(Int32)
}
```

Constructors carry the offending value; every variant has a `Show` impl that formats a
sentence a user can read.

---

## Examples

Two runnable examples, both exercised by CI:

```sh
# Everything a dictionary entry would print, per character.
moon run examples/dict-card --target native -- 照 好 木

# Component → characters, grouped by how often the component repeats.
moon run examples/component-search --target native -- 口
```

The CLI is the same library with a command surface:

```sh
moon run cmd/main -- info 好          # one character, all fields
moon run cmd/main -- decompose 想     # tree view with structure name
moon run cmd/main -- radical 38       # the 476 characters under radical 女
moon run cmd/main -- contains 女      # 480 characters using 女 as a component
moon run cmd/main -- strokes 4        # the 203 four-stroke characters
moon run cmd/main -- structure left-right
moon run cmd/main -- radicals         # the 214-radical table
moon run cmd/main -- stats            # coverage and class distribution
```

`decompose` prints the tree:

```
$ moon run cmd/main -- decompose 想
⿱相心

⿱ 上下结构
  └ 相
  └ 心
```

Note that 相 is not expanded. The IDS corpus stores one level of decomposition per
character, not a full recursive one; `depth()` reports what is actually in the data
rather than pretending otherwise.

---

## Data

Two sources, merged by `scripts/build_table.py`:

| Source | License | Provides |
| --- | --- | --- |
| [Unicode Han Database](https://www.unicode.org/Public/UCD/latest/ucd/Unihan.zip) (`Unihan_IRGSources.txt`) | Unicode License | `kTotalStrokes`, `kRSUnicode` |
| [yi-bai/ids](https://github.com/yi-bai/ids) `ids_lv2.txt` | MIT | IDS decomposition |

The generated file is `data_table.mbt` — 571 KB of MoonBit source, one tab-separated row
per character, committed to the repository:

```
好	6	38.3	⿰女子
木	4	75.0	⿻十人
国	8	31.5	⿴囗玉
```

**Why a generated source file, not a binary blob or a download.** `moon publish` ships
source, so the data has to be source anyway; a text table reviews and diffs readably,
which matters when upstream data changes; and startup parsing is one pass over ~21k short
strings, comfortably under a millisecond on wasm. The trade-off is a 571 KB source file in
the published package — visible, and worth it for a fresh clone that builds with no
network access.

**Coverage of the shipped table:** 20,992 characters, all of U+4E00–U+9FFF. 20,807 have a
decomposition (99.1%); 20,768 (98.9%) additionally pass a sanity check that the
decomposition's leaves do not contradict the character's own radical. Beyond this block,
`is_ideograph` recognises extension blocks A–I and compatibility ideographs, and
`load_rows` will accept records for them — they are simply not baked in, because they
cover a vanishing fraction of running text and would roughly triple the table size.

**Licensing.** Apache-2.0 for the code, which requires data that can be redistributed
under a permissive license. `cjkvi-ids`, the most commonly cited IDS corpus, is GPLv2 and
therefore not usable here; `yi-bai/ids` is MIT, and is what this project uses.
Regenerating is two commands:

```sh
python3 scripts/fetch_data.py data/upstream      # ~22 MB, into a gitignored dir
python3 scripts/build_table.py data/upstream .   # rewrites data_table.mbt
```

CI verifies that the committed `data_table.mbt` is reproducible from upstream, so the
table cannot silently drift.

---

## Known limitations

Documented rather than hidden:

- **One level of decomposition.** The IDS corpus is flat — `depth()` is 1 for almost
  every character. Recursive decomposition would need a different corpus.
- **A few single-unit misclassifications.** The residual-strokes signal is right for 469
  characters and wrong for a handful whose decomposition contains a real character: `巴`
  (radical 49.1, decomposes with 巳) and `王` (radical 96.-1) are reported as composed.
  The exceptions are noted in `structure.mbt`'s doc comments.
- **No stroke order.** Stroke count and radical are here; the stroke-by-stroke path data
  is not. That is a graphics-data problem, not a morphology one.
- **No font or glyph geometry.** This library answers questions about characters as
  linguistic units, not as rendered shapes.

---

## Development

```sh
moon check -d          # type-check, warnings surfaced
moon test              # 38 tests
moon fmt               # format
moon info              # regenerate pkg.generated.mbti
```

CI (`.github/workflows/stable_check.yml`) runs the above on Linux, macOS and Windows,
plus CLI and example smoke runs, plus the data-table freshness check.

---

## License

Apache-2.0. See [LICENSE](LICENSE). Bundled data derives from the Unicode
Character Database (Unicode License v3) and `yi-bai/ids` (MIT); the required
attributions are in [NOTICE](NOTICE), and [docs/data-sources.md](docs/data-sources.md)
records exactly what was taken from where.

## Documentation

- [docs/design.md](docs/design.md) — why the API looks like this, including the
  single-unit classification problem and the six approaches that failed at it.
- [docs/data-sources.md](docs/data-sources.md) — provenance, transformation
  rules, coverage, licensing.
- [CHANGELOG.md](CHANGELOG.md)
