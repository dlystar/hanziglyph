// The `hanzi` command-line tool.
//
// Deliberately thin: every subcommand is a handful of lines calling into the
// library. If a feature needs more than argument parsing here, it belongs in
// the library where it can be tested.

///|
/// Print usage text.
fn usage() -> Unit {
  let lines = [
    "hanzi - a Hanzi morphology tool", "", "usage:", "  hanzi info <char>          strokes, radical, structure, decomposition",
    "  hanzi decompose <char>     the IDS decomposition tree", "  hanzi radical <n>          every character under Kangxi radical n",
    "  hanzi contains <char>      characters that use <char> as a component", "  hanzi strokes <n>          every character with n strokes",
    "  hanzi structure <class>    every character of a structural class", "  hanzi radicals             the 214 radicals",
    "  hanzi stats                dataset summary",
  ]
  for line in lines {
    println(line)
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    usage()
    return
  }
  let command = args[1]
  match command {
    "info" => if args.length() < 3 { usage() } else { cmd_info(args[2]) }
    "decompose" =>
      if args.length() < 3 {
        usage()
      } else {
        cmd_decompose(args[2])
      }
    "radical" => if args.length() < 3 { usage() } else { cmd_radical(args[2]) }
    "contains" =>
      if args.length() < 3 {
        usage()
      } else {
        cmd_contains(args[2])
      }
    "strokes" => if args.length() < 3 { usage() } else { cmd_strokes(args[2]) }
    "structure" =>
      if args.length() < 3 {
        usage()
      } else {
        cmd_structure(args[2])
      }
    "radicals" => cmd_radicals()
    "stats" => cmd_stats()
    _ => {
      println("unknown command: " + command + "\n")
      usage()
    }
  }
}

///|
/// First character of a string, or `None` after reporting the problem.
fn first_char(s : String) -> Char? {
  if s.length() == 0 {
    println("expected a single character, got an empty string")
    return None
  }
  let mut out = None
  for c in s {
    out = Some(c)
    break
  }
  out
}

///|
/// Help text for the structure subcommand, kept as a constant so the error
/// path and the docs cannot drift apart.
const STRUCTURE_HELP : String = "unknown class; expected one of: single, left-right, left-middle-right, above-below, above-middle-below, full-surround, semi-enclosing, overlay"

///|
/// Parse a positive decimal integer from a command-line argument.
fn positive_int(arg : String) -> Int32? {
  if arg.length() == 0 {
    return None
  }
  let mut n = 0
  for c in arg {
    let d = c.to_int() - '0'.to_int()
    if d < 0 || d > 9 {
      return None
    }
    n = n * 10 + d
  }
  Some(n)
}

///|
fn cmd_info(arg : String) -> Unit {
  let index = @hg.load_builtin()
  match first_char(arg) {
    None => ()
    Some(c) =>
      match index.get(c) {
        None => println("no data for " + @hg.code_point_label(c))
        Some(rec) => {
          println(rec.han.to_char().to_string() + "  " + rec.han.code_label())
          match rec.strokes {
            Some(s) => println("strokes     : " + Show::to_string(s))
            None => println("strokes     : unknown")
          }
          match rec.radical_pos {
            Some(p) => {
              let label = Show::to_string(p.radical())
              let extra = p.residual().to_string()
              println(
                "radical     : " + label + " (" + extra + " residual strokes)",
              )
            }
            None => println("radical     : unknown")
          }
          match rec.structure() {
            Some(s) => println("structure   : " + Show::to_string(s))
            None => println("structure   : unknown")
          }
          match rec.ids {
            Some(t) => {
              println("decomposes  : " + t.to_ids())
              let names = StringBuilder()
              for leaf in t.leaves() {
                if names.to_string().length() > 0 {
                  names.write_string(", ")
                }
                names.write_char(leaf)
              }
              println("components  : " + names.to_string())
            }
            None => println("decomposes  : unknown")
          }
        }
      }
  }
}

///|
fn cmd_decompose(arg : String) -> Unit {
  let index = @hg.load_builtin()
  match first_char(arg) {
    None => ()
    Some(c) =>
      match index.get(c) {
        None => println("no data for " + @hg.code_point_label(c))
        Some(rec) =>
          match rec.ids {
            None => println("no decomposition recorded for " + c.to_string())
            Some(tree) => {
              println(tree.to_ids() + "\n")
              print_tree(tree, 0)
            }
          }
      }
  }
}

///|
/// Indented rendering of the tree, one component per line.
fn print_tree(node : @hg.IdsNode, depth : Int32) -> Unit {
  let pad = "  ".repeat(depth)
  match node {
    Branch(op, kids) => {
      println(pad + Show::to_string(op) + " " + op.name_zh())
      for kid in kids {
        print_tree(kid, depth + 1)
      }
    }
    Leaf(h) => println(pad + "└ " + h.to_char().to_string())
    Component(c) => println(pad + "└ " + c.to_string() + " (component)")
  }
}

///|
fn cmd_radical(arg : String) -> Unit {
  let index = @hg.load_builtin()
  match positive_int(arg) {
    Some(n) =>
      if n < 1 || n > 214 {
        println("expected a Kangxi radical number between 1 and 214")
      } else {
        let glyph = @hg.radical_char(n)
        let hits = index.by_radical(n)
        let num = n.to_string()
        let strokes = @hg.radical_stroke_count(n).to_string()
        let count = hits.length().to_string()
        println(
          "radical \{num} \{glyph} (\{strokes} strokes) - \{count} characters",
        )
        print_wrapped(hits.map(fn(h) { h.to_char() }))
      }
    None => println("expected a Kangxi radical number between 1 and 214")
  }
}

///|
fn cmd_contains(arg : String) -> Unit {
  let index = @hg.load_builtin()
  match first_char(arg) {
    None => ()
    Some(c) => {
      let hits = index.containing(c)
      let n = hits.length().to_string()
      println("\{n} characters use \{c} as a component")
      print_wrapped(hits.map(fn(h) { h.to_char() }))
    }
  }
}

///|
fn cmd_strokes(arg : String) -> Unit {
  let index = @hg.load_builtin()
  match positive_int(arg) {
    None => println("expected a positive stroke count")
    Some(n) =>
      if n < 1 {
        println("expected a positive stroke count")
      } else {
        let hits = index.by_stroke_count(n)
        println(
          n.to_string() +
          " strokes: " +
          hits.length().to_string() +
          " characters",
        )
        print_wrapped(hits.map(fn(h) { h.to_char() }))
      }
  }
}

///|
fn cmd_structure(arg : String) -> Unit {
  let index = @hg.load_builtin()
  let parsed = parse_structure_class(arg)
  match parsed {
    None => println(STRUCTURE_HELP)
    Some(s) => {
      let hits = index.by_structure(s)
      println(
        Show::to_string(s) + ": " + hits.length().to_string() + " characters",
      )
      print_wrapped(hits.map(fn(h) { h.to_char() }))
    }
  }
}

///|
/// Map a CLI keyword to a structural class.
///
/// Split out from `cmd_structure` so the mapping is testable without going
/// through argument parsing.
pub fn parse_structure_class(arg : String) -> @hg.Structure? {
  @hg.structure_from_key(arg)
}

///|
fn cmd_radicals() -> Unit {
  for radical in @hg.all_radicals() {
    let (r, glyph, strokes) = radical
    let num = pad_left(r.number().to_string(), 3)
    println("\{num}  \{glyph}  \{strokes} strokes")
  }
}

///|
fn pad_left(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let pad = " ".repeat(width - s.length())
  pad + s
}

///|
fn pad_right(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let pad = " ".repeat(width - s.length())
  s + pad
}

///|
fn cmd_stats() -> Unit {
  let index = @hg.load_builtin()
  let mut with_ids = 0
  let mut with_radical = 0
  let mut with_structure = 0
  for rec in index.records() {
    if rec.ids is Some(_) {
      with_ids += 1
    }
    if rec.radical_pos is Some(_) {
      with_radical += 1
    }
    if rec.structure() is Some(_) {
      with_structure += 1
    }
  }
  println("characters           : \{index.len()}")
  println("with radical data    : \{with_radical}")
  println("with decomposition   : \{with_ids}")
  println("with structure       : \{with_structure}")
  println("kangxi radicals      : 214")
  println("\nstructural classes:")
  let classes = @hg.all_structures_listed()
  for c in classes {
    let label = pad_right(Show::to_string(c), 20)
    let n = index.by_structure(c).length()
    println("  \{label}\{n}")
  }
}

///|
/// Print characters in rows of 32, which keeps the output narrow enough for
/// a terminal without wrapping mid-character.
fn print_wrapped(chars : Array[Char]) -> Unit {
  let row = StringBuilder()
  let mut in_row = 0
  for c in chars {
    row.write_char(c)
    in_row += 1
    if in_row == 32 {
      println(row.to_string())
      row.reset()
      in_row = 0
    }
  }
  if in_row > 0 {
    println(row.to_string())
  }
}
