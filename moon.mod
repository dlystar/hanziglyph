// HanziGlyph — a Hanzi (CJK ideograph) morphology engine for MoonBit.
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html

name = "dlystar/hanziglyph"

version = "0.5.3"

readme = "README.mbt.md"

repository = "https://github.com/dlystar/hanziglyph"

license = "Apache-2.0"

keywords = [
  "hanzi",
  "cjk",
  "chinese",
  "ideograph",
  "stroke",
  "radical",
  "component",
  "ids",
  "unihan",
  "glyph",
  "typography",
]

preferred_target = "wasm"

description = "A Hanzi morphology engine for MoonBit: strokes, radicals, IDS decomposition, structure classification and component lookup."

supported_targets = "+wasm+js+native"

import {
  "moonbitlang/x@0.5.10",
}
