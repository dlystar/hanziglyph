// Stroke counts and the Kangxi radical system.
//
// Unihan's `kRSUnicode` packs two facts into one string: the Kangxi radical
// number and the number of *residual* strokes (笔画 outside the radical).
// Total strokes = radical strokes + residual strokes, but Unihan also ships
// `kTotalStrokes` directly; the two disagree for a few hundred characters
// because of regional conventions, so we keep both and never silently
// substitute one for the other.

///|
/// How many strokes a hanzi takes to write.
///
/// Kept as a struct rather than a bare `Int` so that the residual/total
/// distinction cannot be mixed up at call sites.
#derive(Eq, Debug)
pub struct StrokeCount {
  priv total : Int32
}

///|
pub impl Show for StrokeCount with fn to_string(self : StrokeCount) -> String {
  self.total.to_string() + "画"
}

///|
pub fn StrokeCount::new(total : Int32) -> StrokeCount raise HanziError {
  if total <= 0 {
    raise HanziError::InvalidStrokeCount(total)
  }
  { total, }
}

///|
/// The total stroke count.
pub fn StrokeCount::total(self : StrokeCount) -> Int32 {
  self.total
}

///|
/// A Kangxi radical, the 214-item filing system that every CJK dictionary
/// from the 18th century onward is built on.
///
/// The number is 1-based and follows the traditional ordering (一, 丨, 丶, …).
/// It is the join key between a hanzi and its "look it up by radical"
/// index, which is why it is the identity of this type rather than the
/// glyph.
#derive(Eq, Debug)
pub struct Radical {
  priv number : Int32
}

///|
pub impl Show for Radical with fn to_string(self : Radical) -> String {
  let ch = radical_char(self.number)
  "第\{self.number}部 \{ch}"
}

///|
/// Construct a radical from its Kangxi number.
pub fn Radical::from_number(n : Int32) -> Radical raise HanziError {
  if n < 1 || n > 214 {
    raise HanziError::InvalidRadicalNumber(n)
  }
  { number: n, }
}

///|
/// The Kangxi number, 1..=214.
pub fn Radical::number(self : Radical) -> Int32 {
  self.number
}

///|
/// The representative glyph of the radical, e.g. `'水'` for 85.
pub fn Radical::char(self : Radical) -> Char {
  radical_char(self.number)
}

///|
/// Where a hanzi sits inside its radical group.
///
/// `radical` + `residual` is the Unihan `kRSUnicode` pair, e.g. 好 is
/// `38.3` — radical 女 with three residual strokes.
///
/// `residual` is allowed to be negative. Characters that *are* radicals are
/// filed under themselves with a negative remainder that corrects for
/// strokes counted inside the radical glyph: 王 is `96.-1`, because radical
/// 玉 has five strokes and 王 has four.
#derive(Eq, Debug)
pub struct RadicalPosition {
  priv radical : Radical
  priv residual : Int32
}

///|
pub impl Show for RadicalPosition with fn to_string(self : RadicalPosition) -> String {
  Show::to_string(self.radical) + "\{self.residual}画"
}

///|
pub fn RadicalPosition::new(
  radical : Radical,
  residual : Int32,
) -> RadicalPosition {
  { radical, residual, }
}

///|
pub fn RadicalPosition::radical(self : RadicalPosition) -> Radical {
  self.radical
}

///|
/// Strokes outside the radical.
pub fn RadicalPosition::residual(self : RadicalPosition) -> Int32 {
  self.residual
}

///|
/// Total strokes implied by this radical position: residual strokes plus
/// the stroke count of the radical glyph itself.
pub fn RadicalPosition::implied_total(self : RadicalPosition) -> Int32 {
  self.residual + radical_stroke_count(self.radical.number)
}

///|
/// The 214 Kangxi radicals, in traditional order.
let radicals_table : Array[Char] = [
  '一', '丨', '丶', '丿', '乙', '亅', '二', '亠', '人', '儿', '入', '八',
  '冂', '冖', '冫', '几', '凵', '刀', '力', '勹', '匕', '匚', '匸', '十',
  '卜', '卩', '厂', '厶', '又', '口', '囗', '土', '士', '夂', '夊', '夕',
  '大', '女', '子', '宀', '寸', '小', '尢', '尸', '屮', '山', '巛', '工',
  '己', '巾', '干', '幺', '广', '廴', '廾', '弋', '弓', '彐', '彡', '彳',
  '心', '戈', '戶', '手', '支', '攴', '文', '斗', '斤', '方', '无', '日',
  '曰', '月', '木', '欠', '止', '歹', '殳', '毋', '比', '毛', '氏', '气',
  '水', '火', '爪', '父', '爻', '爿', '片', '牙', '牛', '犬', '玄', '玉',
  '瓜', '瓦', '甘', '生', '用', '田', '疋', '疒', '癶', '白', '皮', '皿',
  '目', '矛', '矢', '石', '示', '禸', '禾', '穴', '立', '竹', '米', '糸',
  '缶', '网', '羊', '羽', '老', '而', '耒', '耳', '聿', '肉', '臣', '自',
  '至', '臼', '舌', '舛', '舟', '艮', '色', '艸', '虍', '虫', '血', '行',
  '衣', '襾', '見', '角', '言', '谷', '豆', '豕', '豸', '貝', '赤', '走',
  '足', '身', '車', '辛', '辰', '辵', '邑', '酉', '釆', '里', '金', '長',
  '門', '阜', '隶', '隹', '雨', '靑', '非', '面', '革', '韋', '韭', '音',
  '頁', '風', '飛', '食', '首', '香', '馬', '骨', '高', '髟', '鬥', '鬯',
  '鬲', '鬼', '魚', '鳥', '鹵', '鹿', '麥', '麻', '黃', '黍', '黑', '黹',
  '黽', '鼎', '鼓', '鼠', '鼻', '齊', '齒', '龍', '龜', '龠',
]

///|
/// How many strokes each radical glyph takes, index 0 being radical 1.
///
/// Generated from the `kTotalStrokes` of the 214 radical characters
/// themselves, which is why it is not simply "radicals 1-6 have one stroke,
/// 7-29 have two": the traditional ranges have exceptions. 禸 is radical
/// 114 and takes four strokes, not the five its neighbours take, and 龠 is
/// radical 214 and takes seventeen.
let radical_strokes_table : Array[Int32] = [
  // 1 (6 部首) 一丨丶丿乙亅
  1, 1, 1, 1, 1, 1,
  // 2 (23 部首) 二亠人儿入八冂冖冫几凵刀力勹匕匚匸十卜卩厂厶又
   2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
  // 3 (31 部首) 口囗土士夂夊夕大女子宀寸小尢尸屮山巛工己巾干幺广廴廾弋弓彐彡彳
   3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
  3, 3, 3, 3, 3,
  // 4 (34 部首) 心戈戶手支攴文斗斤方无日曰月木欠止歹殳毋比毛氏气水火爪父爻爿片牙牛犬
   4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
  4, 4, 4, 4, 4, 4, 4, 4,
  // 5 (19 部首) 玄玉瓜瓦甘生用田疋疒癶白皮皿目矛矢石示
   5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5,
  // 4 (1 部首) 禸
   4,
  // 5 (3 部首) 禾穴立
   5, 5, 5,
  // 6 (29 部首) 竹米糸缶网羊羽老而耒耳聿肉臣自至臼舌舛舟艮色艸虍虫血行衣襾
   6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6,
  6, 6, 6,
  // 7 (20 部首) 見角言谷豆豕豸貝赤走足身車辛辰辵邑酉釆里
   7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7,
  // 8 (9 部首) 金長門阜隶隹雨靑非
   8, 8, 8, 8, 8, 8, 8, 8, 8,
  // 9 (11 部首) 面革韋韭音頁風飛食首香
   9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9,
  // 10 (8 部首) 馬骨高髟鬥鬯鬲鬼
   10, 10, 10, 10, 10, 10, 10, 10,
  // 11 (6 部首) 魚鳥鹵鹿麥麻
   11, 11, 11, 11, 11, 11,
  // 12 (4 部首) 黃黍黑黹
   12, 12, 12, 12,
  // 13 (4 部首) 黽鼎鼓鼠
   13, 13, 13, 13,
  // 14 (2 部首) 鼻齊
   14, 14,
  // 15 (1 部首) 齒
   15,
  // 16 (2 部首) 龍龜
   16, 16,
  // 17 (1 部首) 龠
   17,
]

///|
/// The representative glyph for Kangxi radical `n` (1-based).
pub fn radical_char(n : Int32) -> Char {
  if n < 1 || n > 214 {
    return '\u{FFFD}'
  }
  radicals_table[n - 1]
}

///|
/// How many strokes the radical glyph `n` takes.
pub fn radical_stroke_count(n : Int32) -> Int32 {
  if n < 1 || n > 214 {
    return 0
  }
  radical_strokes_table[n - 1]
}

///|
/// Reverse lookup: which Kangxi radical a glyph *is*.
///
/// Only finds a radical when the input is literally one of the 214
/// representative glyphs. To find which radical a compound hanzi is filed
/// under, use the data table (`HanziIndex`), because that mapping is
/// lexicographic history, not geometry.
pub fn radical_of_glyph(c : Char) -> Radical? {
  for i in 0..<214 {
    if radicals_table[i] == c {
      return Some({ number: i + 1, })
    }
  }
  None
}

///|
/// All 214 radical glyphs, for building alphabetical or stroke-ordered
/// radical pickers.
pub fn all_radicals() -> Array[(Radical, Char, Int32)] {
  let out = []
  for i in 0..<214 {
    out.push(({ number: i + 1, }, radicals_table[i], radical_strokes_table[i]))
  }
  out
}
