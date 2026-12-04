// Example: render a dictionary-style card for a character.
//
// This is the "hello world" of the library: everything a dictionary entry
// would print, assembled from four independent fields. Run it with
//
//     moon run examples/dict-card --target native -- 照
//
// If no argument is given it prints cards for a fixed set of characters, so
// that the example is runnable in CI without needing arguments.

///|
fn card(index : @hg.HanziIndex, c : Char) -> Unit {
  match index.get(c) {
    None => {
      println("── " + c.to_string() + " ──")
      println("(no data; the shipped table covers U+4E00..U+9FFF only)")
      println("")
    }
    Some(rec) => {
      println(
        "── " + c.to_string() + " " + rec.han.code_label() + " ──",
      )
      match rec.strokes {
        Some(s) => println("  笔画    " + Show::to_string(s))
        None => println("  笔画    ?")
      }
      match rec.radical_pos {
        Some(p) => {
          let name = Show::to_string(p.radical())
          let glyph = p.radical().char()
          let total = p.implied_total()
          println(
            "  部首    " +
            name +
            " " +
            glyph.to_string() +
            "（推算总笔画 " +
            total.to_string() +
            "）",
          )
        }
        None => println("  部首    ?")
      }
      match rec.structure() {
        Some(s) => println("  结构    " + Show::to_string(s))
        None => println("  结构    ?")
      }
      match rec.ids {
        Some(tree) => {
          println(
            "  拆解    " +
            tree.to_ids() +
            "   深度 " +
            tree.depth().to_string(),
          )
          let parts = StringBuilder()
          for leaf in tree.leaves() {
            if parts.to_string().length() > 0 {
              parts.write_string(" / ")
            }
            parts.write_char(leaf)
          }
          println("  部件    " + parts.to_string())
        }
        None => println("  拆解    （无数据）")
      }
      println("")
    }
  }
}

///|
fn main {
  let index = @hg.load_builtin()
  let args = @env.args()
  if args.length() >= 2 {
    // One card per character supplied on the command line.
    for c in args[1] {
      if @hg.is_ideograph(c) {
        card(index, c)
      }
    }
  } else {
    // No arguments: a fixed sample that exercises every branch above,
    // including one character with no decomposition.
    let sample : Array[Char] = ['山', '好', '国', '照', '品', '一']
    for c in sample {
      card(index, c)
    }
  }
}
