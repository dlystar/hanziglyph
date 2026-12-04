# Data sources

HanziGlyph ships one generated file, `data_table.mbt`, built from two upstream
datasets. This document records exactly what is taken from where, what
transformations are applied, and what the licensing obligations are — so that a
reader can audit the table without re-deriving it.

## Sources

| Field in the table | Source | File | Property |
| --- | --- | --- | --- |
| total strokes | Unicode Han Database, Unicode 18.0.0 | `Unihan_IRGSources.txt` | `kTotalStrokes` |
| radical / residual | same | same | `kRSUnicode` |
| IDS decomposition | [`yi-bai/ids`](https://github.com/yi-bai/ids) | `ids_lv2.txt` | — |

### Why these two

**Unihan** is the authoritative source. `kTotalStrokes` and `kRSUnicode` are
normative: they are what Unicode publishes, they are versioned with the standard,
and they are maintained rather than scraped. The alternative — deriving stroke
counts from a font, or typing them from a dictionary — produces values that
disagree with each other and cannot be updated.

**`yi-bai/ids`** is chosen for licensing. The most commonly cited IDS corpus is
`cjkvi-ids`, which is GPLv2. This project is Apache-2.0, and shipping GPLv2 data
inside an Apache-2.0 package would either relicense the whole project or violate
the GPL. `yi-bai/ids` is MIT, which is compatible.

The tradeoff is coverage: `cjkvi-ids` covers more of the extension blocks.
Since the shipped table is the base block only, where both corpora are
essentially complete, the difference does not affect what is published.

## What the generator does

`scripts/build_table.py` performs five steps, in order.

1. **Read `kTotalStrokes` and `kRSUnicode`**, keyed by code point. Both fields
   are optional in Unihan; a character missing either is counted and skipped.

   `kRSUnicode` looks like `38.3` — radical 38 (女) plus 3 residual strokes —
   and may carry an apostrophe on the radical number (`120'` for the simplified
   form of 糸). The apostrophe is dropped: algebraically it names the same
   radical. The residual may be **negative**: U+738B 王 is `96.-1`, meaning
   radical 玉 (5 strokes) minus 1 equals the character's 4. Rejecting negatives
   silently dropped exactly the characters that are their own radical, so the
   parser accepts signed values.

2. **Read `ids_lv2.txt`**, keeping only the base block. The corpus is
   `code_point<TAB>IDS` per line.

3. **Sanity-check each decomposition.** A decomposition whose leaves contradict
   the character's own radical is rejected, because a contradictory row is worse
   than a missing one: it would produce a confident wrong answer. 110 rows fail
   this check and are stored as "no decomposition". The check is deliberately
   conservative — it catches contradictions, not stylistic disagreements.

4. **Pack one tab-separated line per character:**

   ```
   <char> TAB <total-strokes> TAB <radical>.<residual> TAB <ids>
   ```

   An unknown field is `-`. The IDS field is the sequence itself (`⿰女子`) or
   `-`.

5. **Emit `data_table.mbt`** as a single array of string literals.

### Why a generated MoonBit source file

Three reasons, in order of weight:

- `moon publish` ships source, so the data has to be source anyway. A separate
  binary asset would need a runtime download, which breaks `wasm`.
- A text table diffs readably. When Unicode 18.0.1 changes a stroke count, the
  review diff is one line.
- Startup cost is one pass over ~21k short strings. Measured under a millisecond
  on the wasm target.

The cost is a 576 KB source file in the published package, which is visible in
the repo and worth it for a fresh clone that builds with no network access.

## Coverage

| Metric | Count |
| --- | --- |
| Characters in table | 20,992 (all of U+4E00–U+9FFF) |
| With stroke count | 20,992 (100%) |
| With radical position | 20,992 (100%) |
| With IDS decomposition | 20,807 (99.1%) |
| With IDS passing the sanity check | 20,768 (98.9%) |
| With a structural class from `structure()` | 20,848 (99.3%) |

The structural count exceeds the IDS count because 80 characters have no
decomposition but are still answerable: their `kRSUnicode` residual is zero,
which means the character *is* its radical and therefore atomic. Those are the
highest-frequency single-unit characters — 一 人 口 女 又 水 飞 鬼 鹿 身 — where
the IDS corpus has no line. The remaining 144 characters with no IDS return
`None`: 106 have a positive residual (九 了 之 包 业 东), so the radical says
there is material beside it and the decomposition is genuinely missing;
the rest have no radical data at all.

Characters outside the base block are recognised by `is_ideograph` (extensions
A–I, compatibility ideographs) and accepted by `load_rows`, but are not baked
in. They cover a small fraction of running text and would roughly triple the
table size.

## Reproducing

```sh
python3 scripts/fetch_data.py data/upstream      # ~22 MB into a gitignored dir
python3 scripts/build_table.py data/upstream data_table.mbt
```

`fetch_data.py` pulls the current `Unihan.zip` from unicode.org and
`ids_lv2.txt` from GitHub, then extracts only the two fields actually used.

CI runs the same two commands and fails if the regenerated table differs from
the committed one, so the table cannot silently drift from its sources or from
the generator.

One caveat: `moon fmt` reflows `data_table.mbt` onto one line per eight records.
Formatting is therefore followed by regeneration. See `AGENTS.md`.

## Licensing

| Component | License | Obligation |
| --- | --- | --- |
| HanziGlyph code and generated table | Apache-2.0 | Include `LICENSE` and `NOTICE` |
| Unihan data | [Unicode License v3](https://www.unicode.org/license.txt) | Attribute Unicode, Inc.; do not claim endorsement |
| `ids_lv2.txt` | MIT | Include copyright notice |

`NOTICE` carries the attributions. The Unicode License permits redistribution
and modification of derived data provided the copyright notice travels with it,
which is why `NOTICE` must ship with any redistribution of this package.

`cjkvi-ids` was evaluated and rejected for the reason given above. No GPL-licensed
data is present in this repository.
