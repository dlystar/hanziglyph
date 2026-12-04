// Example: build an inverted index from components to characters.
//
// This is the query a study tool needs: "I know this character has 口 on
// the left, show me everything else with 口 in it". Doing it by hand means
// walking 20,992 decompositions, which is exactly the work the library's
// component index exists to avoid.
//
//     moon run examples/component-search --target native -- 水
//
// With no argument it prints a small report over a handful of components so
// the example is runnable unattended.

///|
/// Characters whose decomposition contains `component`, grouped by how
/// often the component appears inside them.
///
/// Collapsing the groups by occurrence count rather than printing a flat
/// list makes the structure visible: 品 contains 口 three times, and that
/// is a different fact from 和 containing it once.
fn report(index : @hg.HanziIndex, component : Char) -> Unit {
  let hits = index.containing(component)
  let single = []
  let doubled = []
  for h in hits {
    match index.get(h.to_char()) {
      None => ()
      Some(rec) =>
        match rec.ids {
          None => ()
          Some(tree) => {
            let n = tree.leaf_occurrences(component)
            if n >= 2 {
              doubled.push(h.to_char())
            } else {
              single.push(h.to_char())
            }
          }
        }
    }
  }
  let total = hits.length().to_string()
  let repeated = doubled.length().to_string()
  println(
    "组件 " +
    component.to_string() +
    "：共 " +
    total +
    " 字，其中 " +
    repeated +
    " 字含两个及以上",
  )
  if doubled.length() > 0 {
    println("  重复出现：" + chars_to_string(doubled))
  }
  // Show a bounded sample: the point of the example is the query, not
  // scrolling a 700-line terminal.
  let sample = []
  let limit = if single.length() < 24 { single.length() } else { 24 }
  for i in 0..<limit {
    sample.push(single[i])
  }
  println(
    "  单次出现：" +
    chars_to_string(sample) +
    (if single.length() > limit {
      " …（共 " + single.length().to_string() + " 字）"
    } else {
      ""
    }),
  )
  println("")
}

///|
fn chars_to_string(chars : Array[Char]) -> String {
  let buf = StringBuilder()
  for c in chars {
    buf.write_char(c)
  }
  buf.to_string()
}

///|
fn main {
  let index = @hg.load_builtin()
  let args = @env.args()
  if args.length() >= 2 {
    for c in args[1] {
      if @hg.is_ideograph(c) {
        report(index, c)
      }
    }
  } else {
    // A few components chosen to show the range: 口 is the most productive,
    // 木 and 氵 are common but more evenly spread, and 龍 appears in only a
    // handful of characters.
    let sample : Array[Char] = ['口', '木', '氵', '龍']
    println("汉字部件反查（含该部件的字）\n")
    for c in sample {
      report(index, c)
    }
    println("提示：传入字符可查询任意部件，例如")
    println("  moon run examples/component-search --target native -- 心")
  }
}
