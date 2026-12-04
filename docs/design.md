# Design

Why the library is shaped the way it is. This is the document to read before
changing a public type, and the one that explains the decisions that look odd
from the outside.

## The domain in one paragraph

A Chinese character is not an image. It is a unit with four independent
properties: a total stroke count, a radical (one of 214, the filing system every
dictionary since the 18th century uses), a decomposition into components, and a
layout — how those components sit relative to each other. Those properties come
from different places, are known to different degrees of completeness, and are
useful independently. A teaching app might have decompositions for 300
characters and stroke counts for all of them; a font validator needs the layout
but not the counts.

Everything in the API follows from that: four independent optional fields, not
one rich record that is either complete or absent.

## Four optional fields, not a union

```moonbit
pub struct HanziRecord {
  han : Han
  strokes : Option[StrokeCount]
  radical_pos : Option[RadicalPosition]
  ids : Option<IdsNode>
}
```

The alternative — a single "complete record" type that you either have or do not
— was rejected because coverage genuinely differs per field (100% strokes, 99.3%
decompositions, 99.5% structural class) and because a caller building a component
index needs decompositions for characters whose stroke counts it does not care
about.

`Option` rather than sentinel values (`0` strokes, `'\0'` radical) is a
correctness decision: "we do not know the stroke count" and "the stroke count is
zero" are different, and a sentinel makes them the same. `StrokeCount::new`
rejects `<= 0` for the same reason — a zero-stroke character does not exist, so
the only way to express "unknown" is `None`.

## Two classifiers, deliberately

```moonbit
HanziRecord::structure()            // lexicographic: respects single-unit
HanziRecord::geometric_structure()  // pure IDS geometry, no semantics
```

This is the most important design decision in the project, and the one that took
the longest to get right.

**The problem.** IDS describes *layout*, not *lexicography*. The corpus satisfies
its own grammar by decomposing 木 into `⿻十人` (十 over 人, overlapping) and 山
into `⿶凵丨`. Geometrically that is correct — those really are the strokes. But
every Chinese dictionary files 木 and 山 as 独体字, single-unit characters, because
they cannot be reduced to independently meaningful components. A pure tree walk
therefore answers the wrong question: it says 木 is `Overlay`, which no dictionary
agrees with.

Six approaches were tried and five failed:

| Attempt | Rule | What broke |
| --- | --- | --- |
| 1 | Classify from the outer operator | 山 → semi-enclosing, 木 → overlay, 日 → full surround. All wrong. |
| 2 | Exclude stroke-like leaves | Fixed 山, left 木 and 日 wrong. |
| 3 | Single-unit if a leaf equals the character's radical | 木 still wrong: its leaves are 十 and 人, not 木. |
| 4 | Single-unit if at most one leaf is a real character | 照, 花, 们, 他, 你, 休 all misclassified as single-unit. |
| 5 | Radical-variant table plus a `seen` set | All composed characters correct, all single-unit characters wrong. |
| 6 | **Residual strokes** | Correct for 645 characters; wrong for a handful (巴, 王). |

**The rule that works.** A character filed under its own radical with zero
residual strokes is single-unit. This is not a heuristic about geometry, it is
the lexicographer's own criterion: 木 is filed as radical 75.0 (radical 木, zero
residual) because once you take the radical away, nothing is left. 相 is filed as
109.4 (radical 目, 4 residual) because 相 minus 目 leaves 木 — four strokes of
unexplained material.

The signal is carried in `RadicalPosition`, so it is already in the data; the
classifier just had to stop ignoring it. A second rule catches characters like
也 (5.2, but every leaf is a bare stroke) and 山.

**The `⿻` rule, and why it is not a hack.** The residual test cannot settle a
character whose decomposition starts with `⿻` but whose radical has residual
strokes: 东 is 1.4, 包 is 20.3, 九 is 5.1, 争 is 5.5. All four are 独体字. The
resolution is that `⿻` in this corpus does not mean "stacked"; it means "these
strokes interlock and the result does not reduce to independently meaningful
pieces". Two observations pin that down:

- Every one of the 136 characters whose decomposition starts with `⿻` is a
  独体字 in every dictionary: 七 丈 世 东 中 丰 串 九 也 争 事 井 伞 内 冉 包
  半 及 史 夫 央 失 夷 力 大 十 米 车 金.
- The characters dictionaries *do* call 重叠结构 — 坐 品 吕 圭 炎 器 — are
  written with `⿱` upstream, never `⿻`. So `Overlay`, the class `classify`
  assigns to `⿻`, is a class this corpus does not use for that purpose.

Treating a leading `⿻` as atomic therefore reads the source correctly. It does
not override the data; it declines to reinterpret a geometric notation as a
lexicographic claim. The consequence is that `by_structure(Overlay)` now
returns nothing, which is honest: `geometric_structure()` still reports
`Overlay` for 木, because geometrically 十 and 人 really do interlock.

**Why expose both.** `geometric_structure()` is public because the gap between
the two functions *is* the single-unit problem, and a caller comparing them sees
the problem for itself instead of trusting a doc comment. It is also genuinely
useful: a font tool that wants to know whether two components overlap wants the
geometry, not the dictionary's opinion.

**Known failures.** The residual rule is right about 645 characters and wrong
about a handful where the decomposition happens to contain a real character: 巴
(49.1, decomposes with 巳) and 王 (96.-1) come out as composed. There is no
purely structural signal that separates these; distinguishing them needs a
curated list. The alternative — curating a list of 645 single-unit characters and
hard-coding it — would be more accurate and far less honest about where the
answer comes from. The library documents the limitation instead.

## The IDS parser raises

```moonbit
pub fn parse_ids(s : String) -> IdsNode raise HanziError
```

MoonBit would prefer `Result` for data-shaped failures and `raise` for failures
that abort a computation. Parsing an IDS string is the second kind: there is no
meaningful "recovered" parse to continue with, and every caller immediately
either propagates the error or turns it into a missing decomposition.

The parser is strict on purpose. It rejects empty input, missing operands, arity
violations (`⿲` and `⿳` take three, the rest two), and trailing characters. A
lenient parser that stops at the first problem would produce truncated trees that
look valid, which is the worst possible outcome for a data library — the caller
gets a wrong answer with no signal that anything was wrong.

`to_ids()` round-trips with `parse_ids` for every sequence in the shipped table.
That is asserted by a test, and it is what makes the tree safe to use as an
intermediate representation.

## `Leaf` and `Component` are different constructors

```moonbit
pub enum IdsNode {
  Leaf(Han)          // a character usable as a component
  Component(Char)    // a shape that is not a character
  Branch(IdsOperator, Array[IdsNode])
}
```

氵 and 亻 are not characters; they are shapes that only exist inside other
characters. A consumer recursing into a decomposition can look up a `Leaf` and
cannot look up a `Component`. Collapsing both into `Char` would push that
distinction onto every caller as a runtime check.

The cost is that the type carries `Han` (a validated ideograph) rather than
`Char`, which is why `Leaf` construction is restricted to the parser and to
`load_rows`.

## The index builds side indexes lazily

```moonbit
HanziIndex::by_radical(38)      // builds the radical index on first call
HanziIndex::upsert(record)      // marks it stale
```

Loading 20,992 records and then doing one `get` should not pay for four
hash maps nobody asked for. The `dirty` flag is set by `upsert`, and each query
path calls `ensure_fresh` before using an index. The bookkeeping is three lines;
the alternative (eager indexes) costs startup time on the target where startup
matters most, which is wasm in a browser.

The mutation-through-`upsert` design also keeps `HanziIndex` usable where there
is no filesystem: records come from the compiled table, from `load_rows`, or from
an application's own storage, and the type does not care which.

## Why the data is compiled in

Three options were considered for shipping 576 KB of table:

1. **Compiled-in source** (chosen). `moon publish` ships source anyway, the table
   diffs readably, and a fresh clone builds offline. Cost: a large source file.
2. **A binary asset fetched at runtime.** Rejected: the primary target is wasm in
   a browser, where a runtime fetch is a visible delay, an extra failure mode and
   a CORS problem.
3. **A separate package with the data.** Rejected as premature. It splits the
   project into two things to version for no benefit at 576 KB.

The startup cost of parsing 21k short tab-separated strings is under a
millisecond on wasm, which is less than the cost of the HTTP request in option 2.

## What is deliberately absent

- **Stroke order.** Stroke count and radical are here; the stroke-by-stroke path
  data is not. That data is fundamentally graphical (it needs coordinates), and
  consuming it means rendering, not querying.
- **Glyph geometry.** Same reason. This library answers questions about
  characters as linguistic units.
- **Recursive decomposition.** The IDS corpus stores one level per character.
  `depth()` reports what is in the data rather than expanding trees the source
  does not contain.
- **Pinyin, meanings, frequency.** Different data, different sources, different
  licensing. A morphology library that also tried to be a dictionary would be
  worse at both.
