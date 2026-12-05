# HanziGlyph

**面向 MoonBit 的汉字字形引擎。** 笔画、部首、IDS 部件拆分、结构分类、部件检索 ——
覆盖 CJK 统一表意文字基本区全部 20,992 个字符，数据编译进产物，运行时不联网。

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

## 要解决的问题

汉字不是不可拆的图画。它由少量笔画构成部件，部件再按有限的几种方式组合成字。
凡是认真做中文的工具，都依赖这套结构能作为**数据**被取用：

- 按部首和笔画数归类的字典；
- 分词、检索里判断两个字是否共享部件；
- 练字 App，按部件反复练，而不是整字死记；
- 字体工具，检查新字形是否遵守该字的构形；
- 搜索框："给我所有左边是 口 的字"；
- 教学应用，解释 想 为什么是"相上心下"。

这些都不需要字体、不需要渲染器、不需要图片。每个字只需要四个数字和一棵树。
这些数据其实存在 —— Unicode 的 Unihan 数据库和 IDS 拆分语料 —— 但它以制表符分隔的
文本文件形式存在，面向的是 Unicode 自己的工具链，不是给应用当库用的。于是每个想做
汉字结构的项目都要重新实现解析、重新踩一遍边界情况、重新推导部首笔画数表。

HanziGlyph 就是这个库，用于 MoonBit。它把解析器、214 部首表、严格的 IDS 解析、
结构分类器和四个索引都做好，数据也编译在内。

### 为什么选 MoonBit

MoonBit 一份源码可编译到 wasm、js 和 native，性能可预期，而它的包注册表还年轻，
核心数据类库仍在空缺。汉字字形很适合这个语言：主要工作是走树和查表，数据量只有几百
KB，而天然的部署目标是浏览器 —— 中文语言工具越来越多地长在那里。

---

## 能力一览

| 能力 | API |
| --- | --- |
| 字符校验（含扩展区 A–I） | `is_ideograph(Char)` |
| 总笔画数 | `HanziRecord::stroke_total()` |
| 部首序号、字形、剩余笔画 | `HanziRecord::radical()`、`Radical::number/char` |
| 214 康熙部首表 | `all_radicals()`、`radical_char(n)` |
| IDS 解析、回写、深度、叶节点 | `parse_ids(String)`、`IdsNode::to_ids/depth/leaves` |
| 结构分类（8 类） | `HanziRecord::structure()`、`classify(IdsNode)` |
| 按部首 / 笔画 / 部件 / 结构建索引 | `HanziIndex::by_radical/by_stroke_count/containing/by_structure` |

### 结构分类

分类器回答"这个字是怎么摆的"。真正难的一半是**区分独体字和合体字** —— 只看 IDS 的几何
树会判错，因为拆分语料很乐意把一个独体字切成笔画状的碎片（`木` → `⿻十人`）。

本库用和字典编纂者一样的方式解决：剩余笔画数为零的字就是独体字，不管它的 IDS 写了什么。
这个信号存在 `RadicalPosition` 里，也正是它让 `木`、`日`、`火`、`心`、`土` 能被正确分类，
而 `相`、`花`、`们`、`照` 不会被误当成独体。叶子全是孤立笔画的字（`也`、`山`）由另一条
规则兜住。

还有一条规则同样重要：**外层是 `⿻` 的字一律是独体字。**

`⿻` 看起来像"一个东西压在另一个上面"，枚举里也因此叫 `Overlay`，但在这套语料里它的
含义是"这些笔画互相穿插，结果拆不成各自独立的部件"。以 `⿻` 开头的 136 个字在各个字典里
全是独体字 ——

```
七 丈 世 东 中 丰 串 九 也 争 事 井 伞 内 冉 包 半 及 史 夫 央 失 夷
```

—— 而字典真正称作"重叠结构"的字（`坐`、`品`、`吕`、`圭`、`炎`、`器`）上游用的是
`⿱`，不是 `⿻`。所以这条规则不是覆盖数据，是在正确地读它。它必须排在残留笔画之前，
因为 `东` 是 `1.4`、`包` 是 `20.3`：残留笔画看到部首旁边有东西就判合体，可它们其实是
同一批笔画在互相穿插。

内置数据的分布：

```
独体字            527      半包围结构       1400
左右结构        14522      重叠结构           0
左中右结构         39      上中下结构        122
上下结构         4245      全包围结构         66
```

20,921 字（99.7%）可以给出结构分类。

`重叠结构` 一栏是 0，原因就是上一条：这套语料不用 `⿻` 表达字典意义的"重叠"。
这个枚举值仍然保留，因为 `geometric_structure()` 会如实报告几何读法（`木` 是
`⿻十人`，几何上是重叠），而 `structure()` 给出字典读法（独体字）。两个答案对应两个
不同的问题，差别本身就是要展示的东西。

---

## 安装

需要 MoonBit 工具链（`moon version` 应显示 0.1.20261126 或更新）。

```sh
moon add dlystar/hanziglyph
```

然后在你的包的 `moon.pkg` 里声明 import：

```
import { "dlystar/hanziglyph" @hg }
```

不用下载数据，没有构建步骤。表是编译进来的 —— 代价和原因见 [数据](#数据)。

**支持的目标：** `wasm`、`js`、`native`。库本身不做任何 I/O；自带的 CLI 用
`moonbitlang/x/sys` 取命令行参数。

---

## 快速开始

```moonbit nocheck
///|
fn main {
  let index = @hg.load_builtin()

  // 查一个字。
  match index.get('照') {
    Some(rec) => {
      println(rec.han.code_label()) // U+7167
      println(rec.stroke_total().unwrap()) // 13
      println(rec.structure().unwrap()) // AboveBelow
      println(rec.ids.unwrap().to_ids()) // ⿱昭灬
    }
    None => println("表里没有这个字")
  }

  // 反过来查：所有由 口 组成的字。
  let with_kou = index.containing('口')
  println(with_kou.length()) // 753
}
```

解析已有的 IDS 字符串：

```moonbit nocheck
match @hg.parse_ids("⿰女子") {
  Ok(tree) => {
    println(tree.depth())        // 1
    println(tree.leaves())       // [女, 子]
    println(tree.to_ids())       // ⿰女子  （可原样回写）
  }
  Err(e) => println(e)           // MalformedIds("...")
}
```

解析是严格的：空串、多余的尾随操作数、缺少操作数、以及元数不对的操作符（`⿲` 和 `⿳`
要三个，其余两个）都会报错。拆分歧义属于数据本身的 bug，解析器选择明确报错而不是猜。

---

## API

### 记录与索引

```moonbit nocheck
///|
pub struct HanziRecord {
  han : Han // 字符
  strokes : StrokeCount? // 总笔画数
  radical_pos : RadicalPosition? // 部首序号 + 剩余笔画
  ids : IdsNode? // 拆分树
}
```

四个互相独立的可选字段。一个字可以有笔画而没有拆分，也可以有部首而没有笔画；API 从不
用占位值填补，所以"未知"和"零"始终可区分。

```moonbit nocheck
HanziRecord::stroke_total() -> Int?
HanziRecord::radical() -> Radical?
HanziRecord::structure() -> Structure?            // 字典型：考虑独体字
HanziRecord::geometric_structure() -> Structure?  // 纯 IDS 几何，不含语义
```

故意暴露两个分类器。你要用的是 `structure()`；`geometric_structure()` 存在的理由是
二者的差别**就是**独体字问题本身，调用方对照两者就能亲眼看到它。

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

四个侧索引在首次查询时惰性构建，`upsert` 会使其失效，因此"加载 + 查一次"不会为用不到
的索引付出代价。

### 部首与笔画

```moonbit nocheck
Radical::from_number(38)          // Radical，越界时抛出
Radical::number() -> Int
Radical::char() -> Char           // 女
radical_char(38) -> Char
radical_stroke_count(38) -> Int   // 3
radical_of_glyph('女') -> Radical?
all_radicals() -> Array[(Radical, Char, Int)]
```

`radical_stroke_count` 是权威数据，不是公式。214 部首表里有真实的例外 —— 禸（114）是
4 画，龠（214）是 17 画 —— 用公式推会出错。

`RadicalPosition::implied_total()` 返回"剩余笔画 + 部首笔画"，可用来和 `kTotalStrokes`
相互校验，有时也是唯一能拿到的笔画数。

### 拆分树

```moonbit nocheck
pub enum IdsNode {
  Leaf(Han)                        // 作为部件使用的字
  Component(Char)                  // 非字的部件（部首变体、笔画）
  Branch(IdsOperator, Array[IdsNode])
}

IdsNode::leaves() -> Array[Char]          // 去重，按首次出现顺序
IdsNode::leaf_occurrences(Char) -> Int    // 计重复次数：品 有 3 个 口
IdsNode::depth() -> Int
IdsNode::to_ids() -> String
IdsNode::children() -> Array[IdsNode]
IdsNode::operator() -> IdsOperator?
```

`Leaf` 和 `Component` 是两个构造子，因为对使用者来说含义不同：`Leaf` 是可以继续递归
往上查的字，`Component` 是一个不能查的形体（氵、亻、丿）。

### IDS 标准对齐

本库的 IDS 语法遵循 **Unicode 标准 Annex #47《Ideographic Description Sequences》**
与 `UnicodeData.txt` 中 `Ideographic Description Characters` 区块（U+2FF0–U+2FFF）的
定义，具体落地为下面这条明确的接受域。

> 这 16 个字符不在普通中文字体的常用覆盖范围内。macOS 上 **Hiragino Sans GB** 完整
> 覆盖全部 16 个；多数其它系统字体只覆盖前 12 个，U+2FFC–U+2FFF 会显示为空白或
> 带叉方框。下表按码位逐行列出，**请以码位列为准**。

| 码位 | 字符 | Unicode 名称 | 本库行为 |
| --- | --- | --- | --- |
| U+2FF0 | ⿰ | IDEOGRAPHIC DESCRIPTION CHARACTER LEFT TO RIGHT | 二元，接受 |
| U+2FF1 | ⿱ | … ABOVE TO BELOW | 二元，接受 |
| U+2FF2 | ⿲ | … LEFT TO MIDDLE AND RIGHT | 三元，接受 |
| U+2FF3 | ⿳ | … ABOVE TO MIDDLE AND BELOW | 三元，接受 |
| U+2FF4–U+2FFB | ⿴ ⿵ ⿶ ⿷ ⿸ ⿹ ⿺ ⿻ | … FULL SURROUND / SURROUND FROM … / … OVERLAID | 二元，接受 |
| U+2FFC | ⿼ | … SURROUND FROM RIGHT | 二元，接受 |
| U+2FFD | ⿽ | … SURROUND FROM LOWER RIGHT | 二元，接受 |
| U+2FFE | ⿾ | … HORIZONTAL REFLECTION | **一元变换，拒绝** |
| U+2FFF | ⿿ | … ROTATION | **一元变换，拒绝** |

**接受域：U+2FF0–U+2FFD 共 14 个组合操作符，完整实现。**
**U+2FFE 与 U+2FFF 显式排除，理由与替代方案如下。**

**为什么 U+2FFE、U+2FFF 不在接受域内。** 这两个字符按 Unicode 的名称就是
*horizontal reflection* 与 *rotation* ——它们是**一元变换**，语法上作用于紧随其后的
*一个* 描述序列，而不是像 ⿰⿱ 那样把两个操作数并置。本库把操作符建模成带
`arity() : Int32` 的封闭枚举 `IdsOperator`，镜像与旋转的元数是 1，与「二元/三元组合」
不是同一类节点；硬塞进同一个枚举会让 `arity()` 与 `Branch(op, kids)` 的长度不变式
彼此矛盾。

这是一个**明确划定并披露的接受域**，不是解析遗漏。关键区别在于**失败方式**：遇到
U+2FFE/U+2FFF 时，`parse_ids` 抛出 `MalformedIds("unexpected character U+2FFE")` ——
**明确报错**，而不是静默吞掉。静默丢弃才会让上游数据与解析结果悄悄分叉（本库 0.2.0
就曾因漏掉 U+2FFD 而整行丢弃 `为` 的拆分，见 CHANGELOG）。若后续需要覆盖镜像与旋转，
正确做法是新增独立的 `Transform(TransformOp, IdsNode)` 节点，而不是扩充 `IdsOperator`，
这一设计边界记录在 `ids.mbt` 顶部注释。

另注：CJK Strokes 区块的 **U+31EF ㇯（IDEOGRAPHIC DESCRIPTION CHARACTER
SUBTRACTION，减笔）** 同样是一元变换，本库按笔画字符接受其在叶子位置出现，
但不作为结构操作符使用。

一句话对接口径：**遵循 Unicode IDS 标准，在 U+2FF0–U+2FFD 的 14 个组合操作符上实现
完整严格解析；U+2FFE/U+2FFF 两个一元变换字符在语法层显式拒绝并返回可定位的错误，
理由与替代实现路径如上。**

### 合法输入与预期输出（可复现）

下表每一行都是 `parse_ids` 的真实返回值，由 `moon test` 里的
`"ids conformance: accepted forms"` 与 `"ids conformance: rejected forms"` 两条测试固化，
不是文档里的示意。

| 输入 | 结果 | 输出 | `depth()` |
| --- | --- | --- | --- |
| `⿰女子` | 接受 | `⿰女子`（原样回写） | 1 |
| `⿴囗玉` | 接受 | `⿴囗玉` | 1 |
| `⿲丿丨丶` | 接受（三元） | `⿲丿丨丶` | 1 |
| `⿵冂人` | 接受 | `⿵冂人` | 1 |
| `⿶凵乂` | 接受 | `⿶凵乂` | 1 |
| `⿺辶首` | 接受 | `⿺辶首` | 1 |
| `⿻十人` | 接受 | `⿻十人` | 1 |
| `⿼ユ十` | 接受（U+2FFC） | `⿼ユ十` | 1 |
| `⿽丿丶` | 接受（U+2FFD） | `⿽丿丶` | 1 |
| `⿰女⿱山豆` | 接受（嵌套） | `⿰女⿱山豆` | 2 |

| 输入 | 结果 | `MalformedIds` 消息 |
| --- | --- | --- |
| `""`（空串） | 拒绝 | `empty sequence` |
| `⿰女`（缺操作数） | 拒绝 | `unexpected end of sequence` |
| `⿰女子子`（多余尾随） | 拒绝 | `trailing characters after position 3 in ⿰女子子` |
| `⿰女X`（非汉字） | 拒绝 | `unexpected character U+0058` |
| `女子`（无操作符） | 拒绝 | `trailing characters after position 1 in 女子` |
| `〾好`（U+303E 变体指示符，非 IDS） | 拒绝 | `unexpected character U+303E` |
| `⿾好`（U+2FFE 镜像变换） | 拒绝 | `unexpected character U+2FFE` |

"拒绝"指抛出 `HanziError::MalformedIds(String)`，消息里带出错位置或码位，
调用方可以据此定位自己的数据错在哪一行，而不是拿到一棵猜出来的树。

### 加载

```moonbit nocheck
load_builtin() -> HanziIndex              // 20,992 字的内置表
load_rows(Array[String]) -> HanziIndex    // 解析你自己准备的行
builtin_row_count() -> Int
```

`load_rows` 接受的格式与生成器输出一致（制表符分隔），所以你可以用扩展区的字符扩充
表，而不必 fork 这个库。

### 错误

```moonbit nocheck
///|
pub suberror HanziError {
  NotAnIdeograph(Char)
  InvalidStrokeCount(Char)
  MalformedIds(String)
  InvalidRadicalNumber(Int32)
}
```

每个构造子都携带出错的值；每个变体都有 `Show` 实现，输出一句人能读的说明。

---

## 示例

两个可运行示例，CI 都会跑：

```sh
# 字典条目该打印的东西，逐字输出。
moon run examples/dict-card --target native -- 照 好 木

# 部件 → 汉字，按部件重复次数分组。
moon run examples/component-search --target native -- 口
```

CLI 就是同一个库加了一层命令界面：

```sh
moon run cmd/main -- info 好          # 单字，全部字段
moon run cmd/main -- decompose 想     # 树形视图，带结构名
moon run cmd/main -- radical 38       # 女 部的 476 个字
moon run cmd/main -- contains 女      # 把 女 当部件用的 482 个字
moon run cmd/main -- strokes 4        # 203 个四画字
moon run cmd/main -- structure left-right
moon run cmd/main -- radicals         # 214 部首表
moon run cmd/main -- stats            # 覆盖率与类别分布
```

`decompose` 打印树：

```
$ moon run cmd/main -- decompose 想
⿱相心

⿱ 上下结构
  └ 相
  └ 心
```

注意 相 没有被继续展开。IDS 语料对每个字只存一层拆分，不是完整递归；`depth()` 报告的是
数据里真实存在的深度，而不是假装有更多。

---

## 数据

两个来源，由 `scripts/build_table.py` 合并：

| 来源 | 许可 | 提供 |
| --- | --- | --- |
| [Unicode Han Database](https://www.unicode.org/Public/UCD/latest/ucd/Unihan.zip)（`Unihan_IRGSources.txt`） | Unicode License | `kTotalStrokes`、`kRSUnicode` |
| [yi-bai/ids](https://github.com/yi-bai/ids) `ids_lv2.txt` | MIT | IDS 拆分 |

生成物是 `data_table.mbt` —— 586 KB 的 MoonBit 源码，每字一行制表符分隔记录，随仓库提交：

```
好	6	38.3	⿰女子
木	4	75.0	⿻十人
国	8	31.5	⿴囗玉
```

**为什么是生成源码，而不是二进制块或运行时下载。** `moon publish` 发布的就是源码，数据
本来也只能是源码；文本表在 code review 和 diff 里可读，上游数据变动时这一点很关键；
启动时的解析只是扫一遍约 2.1 万个短字符串，在 wasm 上远低于 1 毫秒。代价是发布包里多
一个 586 KB 的源文件 —— 看得见，但换来的是 clone 下来就能离线构建。

**内置表的覆盖：** 20,992 字，即 U+4E00–U+9FFF 全部。其中 20,841 字有拆分（99.3%）；
20,807 字（99.1%）另外通过一致性检查 —— 拆分的叶子不与字本身所属部首矛盾。能给出结构
分类的是 20,895 字（99.5%）：比有拆分的那一栏多出 54 个，正是上文那些残留笔画为零、
不需要 IDS 就能判定为独体字的字。超出基本区
之外，`is_ideograph` 能识别扩展区 A–I 和兼容表意文字，`load_rows` 也接受它们的记录，
只是没有预先编进去，因为这些字在真实文本中占比极小，却会让表体积大约变成三倍。

拆分覆盖率从 20,768 涨到 20,841 不是找到了新语料，而是**生成器原来太保守**：这 73 个字
上游一直都有记录，只是被两道过滤整条丢掉了。

- 一道拒绝含 `{` 或 `#` 的串，那些确实是占位符或裸笔顺，该丢；
- 另一道要求所有字符都在解析器字母表里，而字母表漏了两类合法的东西：U+2FFC、U+2FFD
  两个标准 IDS 操作符（`为` 写作 `⿵[U+2FFD]力丶丶`），以及 U+31C0–31EF 的笔画符号块
  （`九` 写作 `⿻丿㇈`）。`[1:]` `[:-1]` `[.,]` 这类**位置修饰**也一并剥掉了 ——
  它们记录的是"用部件的哪一笔"，不改变结构关系。

生成器还顺带修了一个更难发现的问题：它原先放行 `0x20000..0x3FFFF` 整个区段，而
`is_ideograph` 只认具体的块范围。yi-bai 语料在这个宽区段里用了 Unicode **从未分配**的
码位（U+2CEA2、U+324DC、U+327C1）来代指它叫不出名字的部件，于是有 39 行"生成器发了、
解析器拒了"，在运行时表现为凭空消失的拆分。现在两边用同一张块范围表，不会再漂移。

**许可。** 代码用 Apache-2.0，这要求所用数据能以宽松许可再分发。最常被引用的 IDS 语料
`cjkvi-ids` 是 GPLv2，因此不能用；本项目用的是 MIT 的 `yi-bai/ids`。
重新生成只需两条命令：

```sh
python3 scripts/fetch_data.py data/upstream      # 约 22 MB，下载到被 gitignore 的目录
python3 scripts/build_table.py data/upstream .   # 重写 data_table.mbt
```

CI 会验证仓库里的 `data_table.mbt` 可由上游复现，所以这张表不会悄悄漂移。

---

## 已知限制

写出来，而不是藏起来：

- **只有一层拆分。** IDS 语料是扁平的 —— 几乎每个字 `depth()` 都是 1。要做递归拆分需要
  另一个语料。
- **少量独体字误判。** 剩余笔画这个信号对 527 个独体字是对的，对少数字（其拆分中含真实汉字）
  会出错：`巴`（部首 49.1，拆分含 巳）和 `王`（部首 96.-1）会被报成合体字。这些例外记在
  `structure.mbt` 的文档注释里。
- **97 个字仍然拿不到结构分类。** 它们是残留笔画为正、而拆分又确实没有的字（`丑`、`业`、
  `严`、`临`、`久`、`之`、`乌`、`乐`、`侯`、`典`、`兼`、`南`、`度`、`或`、`薛`、`隋`）。
  `structure()` 对它们返回 `None` —— 部首说旁边有部件，拆分却缺失，这是未知而不是独体。
  其中一部分是因为 IDS 里含 yi-bai 自造的无码位符号（`〢`、`コ`、`ユ`、`リ`、`ス`），
  要处理得先给它们定一个有语义的映射，而不是当作普通部件塞进去。见
  [docs/data-sources.md](docs/data-sources.md)。
- **没有笔顺。** 笔画数和部首有，逐笔轨迹数据没有。那是图形数据问题，不是字形结构问题。
- **没有字体或字形几何。** 本库回答的是"字作为语言单位"的问题，不是"字画出来长什么样"。

---

## 开发

```sh
moon check -d          # 类型检查，暴露警告
moon test              # 58 个测试
moon fmt               # 格式化
moon info              # 重新生成 pkg.generated.mbti
```

CI（`.github/workflows/stable_check.yml`）在 Linux、macOS、Windows 上跑上述命令，外加
CLI 与示例的冒烟运行，以及数据表新鲜度检查。

---

## 许可

Apache-2.0，见 [LICENSE](LICENSE)。内置数据来自 Unicode Character Database（Unicode
License v3）和 `yi-bai/ids`（MIT）；所需的署名声明在 [NOTICE](NOTICE)，
[docs/data-sources.md](docs/data-sources.md) 逐项记录了从哪里取用了什么。

## 文档

- [docs/design.md](docs/design.md) —— 为什么 API 长这样，包括独体字分类问题以及失败的六种方案。
- [docs/data-sources.md](docs/data-sources.md) —— 数据出处、转换规则、覆盖率、许可。
- [CHANGELOG.md](CHANGELOG.md)
