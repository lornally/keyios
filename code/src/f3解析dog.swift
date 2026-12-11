import Foundation
import Cat

// ============================================================================
// 【dog 解析】—— .dog 文本 → 详情页的树
// ============================================================================
// 规则: openlib/dog/参考备用/设计归档/dog格式细节.md §6; 对照实现: macOS 版
//   f2_dog_io.py / f2_dog_io_block.py / f7_stamp.py (leftup/code)
// 纯函数, 不碰 UI / 磁盘 —— 所以能拿 swiftc 单独编译对拍.
//
// 和 macOS 版的有意差异:
//   * 拆三类有 UI 的修饰符: 时间戳 → 时间(灰字), 图标词 → 图标(小胶囊),
//     框词 → 待办状态(左二待办框; 只留第一个, 其余从正文剥掉);
//   * 链接不拆走, 但另给 链接们() 让展示层画虚线、接点击.
// ============================================================================

enum dog解析 {

  struct 结果: Sendable {
    var 树: [脑图节点]
    /// 文件里行首带 ● 的节点 id —— 打开时默认折叠
    var 折叠: Set<String>
    /// 规范化后的原文 (换行统一成 \n, 去 BOM)。写回按它的行号改。
    var 原文: String
  }

  /// 正文里的一个链接 (RD12 / RD20 §2.4)。
  struct 链接: Equatable, Sendable {
    /// 展示文本: 裸链接原样; 链接组去掉中括号。
    let 文: String
    /// 目标磁盘文件名, 带 .dog (链接组里的空格按磁盘规则转成 `_`)。
    let 目标: String
    /// 在传入正文里的范围, 展示层拿它画虚线。
    let 范围: Range<String.Index>
  }

  /// 文本 → 树. 左右子树按显示顺序接成一条 (详情页是顺序列表).
  static func 解析(_ 原文: String) -> 结果 {
    var 文本 = 原文
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
    if 文本.hasPrefix("\u{FEFF}") { 文本.removeFirst() }  // UTF-8 BOM

    // 顺序不能反: 先摘块, 再切区 —— 块内容里可能有区标记.
    let (摘后, 块, 行块) = 摘块(文本)
    let 正文 = 去掉尾部区(摘后)
    let (左, 右原) = 拆昭(正文)

    // 昭标记占一整行: 右子树原文以换行符开头, 去掉它, 行号才对得上。
    let 右 = 右原.hasPrefix("\n") ? String(右原.dropFirst()) : 右原
    let 右起始 = 左.reduce(0) { $1 == "\n" ? $0 + 1 : $0 } + 1

    var 序号 = 0
    var 折叠: Set<String> = []
    let 左树 = 子树(
      左, 块: 块, 行块: 行块, 起始行: 0, 序号: &序号, 折叠: &折叠)
    let 右树 = 子树(
      右, 块: 块, 行块: 行块, 起始行: 右起始, 序号: &序号, 折叠: &折叠)
    return 结果(树: 左树 + 右树, 折叠: 折叠, 原文: 文本)
  }

  // MARK: - 包装块 [[[ ... ]]]: 先整块摘走, 后面的切分就看不到块内容

  /// 行首: 空格缩进 + 可选 ● + 独占一行的 `[` 连跑 (≥3). 返回括号数, 不是块首返回 nil.
  /// 缩进只认空格: tab 缩进的开括号行按普通行处理 (设计 §5).
  private static func 开块(_ 行: String) -> Int? {
    var 正 = Substring(行)
    while 正.first == " " { 正 = 正.dropFirst() }
    if 正.first == "●" { 正 = 正.dropFirst() }
    let 数 = 正.prefix(while: { $0 == "[" }).count
    guard 数 >= 3, 正.count == 数 else { return nil }
    return 数
  }

  /// 写回时用同一个规则判断开括号行。
  static func 开块数(_ 行: String) -> Int? { 开块(行) }

  /// 全篇摘块: 每个块换成占位符 (缩进/● 留在占位符前面), 内容按占位符记进字典.
  /// 没闭合的块当普通行, 不吞后面的行 (手写文件可能这样).
  ///
  /// 摘完的行数和原文保持一致 (块内行和闭括号行换成空行), 这样输出行号
  /// 就是原文行号; 行块 记 行号 -> 占位符, 子树靠它认出块节点.
  private static func 摘块(
    _ 文本: String
  ) -> (String, [String: String], [Int: String]) {
    let 行们 = 文本.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    var 块: [String: String] = [:]
    var 行块: [Int: String] = [:]
    var 出: [String] = []
    var i = 0

    while i < 行们.count {
      let 行 = 行们[i]
      guard let 数 = 开块(行) else {
        出.append(行)
        i += 1
        continue
      }

      let 闭 = String(repeating: "]", count: 数)
      var j = i + 1
      while j < 行们.count, 行们[j] != 闭 { j += 1 }
      guard j < 行们.count else {
        出.append(行)  // 没闭合: 当普通行
        i += 1
        continue
      }

      let 占 = "\u{0}\(UUID().uuidString)\u{1}"
      块[占] = 行们[(i + 1)..<j].joined(separator: "\n")
      let 头 = 行[..<行.firstIndex(of: "[")!]
      出.append(String(头) + 占)
      行块[i] = 占
      出.append(contentsOf: Array(repeating: "", count: j - i))
      i = j + 1
    }
    return (出.joined(separator: "\n"), 块, 行块)
  }

  /// 占位符 → 块内容. 每个占位符全篇只出现一次.
  private static func 填块(_ 文本: String, _ 块: [String: String]) -> String {
    guard !块.isEmpty else { return 文本 }
    var 出 = 文本
    for (占, 内容) in 块 { 出 = 出.replacingOccurrences(of: 占, with: 内容) }
    return 出
  }

  // MARK: - 拆尾部区 / 左右子树

  /// 尾部 `----- 父 -----` 和 `----- 形 -----` 之后都不是正文; 两区先后不定, 取最早的那个.
  private static func 去掉尾部区(_ 文本: String) -> String {
    var 最早: String.Index?
    for 标 in ["----- 父 -----", "----- 形 -----"] {
      if let r = 文本.range(of: 标, options: .backwards),
        (最早 == nil || r.lowerBound < 最早!)
      {
        最早 = r.lowerBound
      }
    }
    return 最早.map { String(文本[..<$0]) } ?? 文本
  }

  /// `----- 昭 -----` 切左右子树; 没有右子树时全部是左子树.
  private static func 拆昭(_ 文本: String) -> (String, String) {
    guard let r = 文本.range(of: "----- 昭 -----") else { return (文本, "") }
    return (String(文本[..<r.lowerBound]), String(文本[r.upperBound...]))
  }

  // MARK: - 缩进 → 树

  /// 每行的层级: 相对缩进推 (标准缩进栈). 空行不占层, 给 0.
  /// tab 当 2 个空格 (设计 §2; 与 f2读日记 的摘要解析一致).
  private static func 层级(_ 行们: [String]) -> [Int] {
    var 栈: [Int] = []
    var 级们: [Int] = []
    for 行 in 行们 {
      if 行.allSatisfy({ $0 == " " || $0 == "\t" }) {
        级们.append(0)
        continue
      }
      let 缩 = 缩进宽(行)
      while let 顶 = 栈.last, 缩 <= 顶 { 栈.removeLast() }
      栈.append(缩)
      级们.append(栈.count - 1)
    }
    return 级们
  }

  private static func 缩进宽(_ 行: String) -> Int {
    var 宽 = 0
    for c in 行 {
      if c == " " {
        宽 += 1
      } else if c == "\t" {
        宽 += 2
      } else {
        break
      }
    }
    return 宽
  }

  /// 一段 (左或右) 文本 → 顶层节点数组. 父栈: 每层最近一个节点在 节点们 里的下标.
  private static func 子树(
    _ 文本: String, 块: [String: String], 行块: [Int: String],
    起始行: Int, 序号: inout Int, 折叠: inout Set<String>
  ) -> [脑图节点] {
    let 行们 = 文本.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let 级们 = 层级(行们)

    var 节点们: [脑图节点] = []
    var 父们: [Int?] = []
    var 父栈: [Int] = []

    for (i, (行, 级)) in zip(行们, 级们).enumerated() {
      var 正 = Substring(行)
      while 正.first == " " || 正.first == "\t" { 正 = 正.dropFirst() }
      if 正.isEmpty { continue }

      let 折叠标 = 正.first == "●"
      if 折叠标 { 正 = 正.dropFirst() }

      let 源行 = 起始行 + i
      // 块节点: 这一行是占位符, 原文取块内容; 普通节点: 原文是去掉缩进/● 的行.
      let 原文 = 行块[源行].flatMap { 块[$0] } ?? String(正)
      var 分析文 = 原文
      var 符号待办: 待办状态? = nil
      if let 符 = 行首符号(原文) {
        符号待办 = 符.状态
        分析文 = 符.余
      }
      let (时间, 图标, 正文, 关键词待办) = 拆两端(分析文)
      let 待办 = 符号待办 ?? 关键词待办

      let id = "n\(序号)"
      序号 += 1
      if 折叠标 { 折叠.insert(id) }

      let 父: Int? = 级 == 0 ? nil : (级 - 1 < 父栈.count ? 父栈[级 - 1] : nil)
      节点们.append(
        脑图节点(
          id: id, 时间: 时间, 正文: 正文, 图标: 图标, 待办: 待办,
          源行: 源行, 原文: 原文))
      父们.append(父)
      if 级 < 父栈.count { 父栈.removeSubrange(级...) }
      父栈.append(节点们.count - 1)
    }

    guard !节点们.isEmpty else { return [] }
    // 倒着挂: 轮到父节点时, 它的儿子们已经挂全了 (值类型, 顺序反了会丢子树)
    for i in stride(from: 节点们.count - 1, through: 0, by: -1) {
      if let 父 = 父们[i], 父 < i {
        节点们[父].子.insert(节点们[i], at: 0)
      }
    }
    return 节点们.indices.compactMap { 父们[$0] == nil ? 节点们[$0] : nil }
  }

  // MARK: - 节点文本: 拆出时间戳 / 图标词

  private enum 词类 { case 戳, 框, 图, 链, 文 }

  private struct 词 {
    let 类: 词类
    let 文: String
    let 范围: Range<String.Index>
  }

  /// 时间戳模式 (s9text.时间戳模式): 全量 → 日期 → 时分, 顺序不能换.
  /// 月/日做范围校验, 否则 17_56_00 会被当日期.
  private static let 时间戳模式 =
    "\\d{2}[_-](?:0?[1-9]|1[0-2])[_-](?:0?[1-9]|[12]\\d|3[01])-\\d{1,2}[_:]\\d{1,2}"
    + "|\\d{2}[_-](?:0?[1-9]|1[0-2])[_-](?:0?[1-9]|[12]\\d|3[01])"
    + "|\\d{1,2}[_:]\\d{1,2}"

  /// 修饰符分词: 中括号组 / 链接 / 时间戳 / 其余按空白和 `_` 切 (RD20 §1: `_` 也是分隔符).
  /// 链接先于时间戳匹配: 文件名里藏的日期 (`26-8-9-5_03_奶茶.dog`) 不算节点的时间戳.
  /// 正则是常量, 编译一次全篇共用.
  private static let 分词正则 = try! NSRegularExpression(
    pattern:
      "\\[[^\\[\\]]*\\]"
      + "|[^\\s/\\\\]+\\.dog(?=[\\s_]|$)"
      + "|(?:\(时间戳模式))(?=[\\s_]|$)"
      + "|[^\\s_]+")

  private static func 分词(_ 文本: String) -> [词] {
    let ns = 文本 as NSString
    return 分词正则.matches(in: 文本, range: NSRange(location: 0, length: ns.length)).compactMap { m in
      guard let r = Range(m.range, in: 文本) else { return nil }
      let tok = String(文本[r])
      return 词(类: 归类(tok), 文: tok, 范围: r)
    }
  }

  /// 框词 = 词表里、以"框"结尾、且能落到 5 个规范图标名之一的词.
  private static func 是框词(_ tok: String) -> Bool {
    tok.hasSuffix("框") && 图标词[tok].flatMap(待办状态.从图标名) != nil
  }

  private static func 归类(_ tok: String) -> 词类 {
    if 是链接组(tok) || 是链接(tok) { return .链 }
    if 是时间戳(tok) { return .戳 }
    if 是框词(tok) { return .框 }
    if 图标词[tok] != nil { return .图 }
    return .文
  }

  /// 两端扫到正文: 前缀区 [0,头), 尾缀区 [尾,count).
  private static func 两端区(_ 词们: [词]) -> (头: Int, 尾: Int) {
    var 头 = 0
    while 头 < 词们.count, 词们[头].类 != .文 { 头 += 1 }
    var 尾 = 词们.count
    while 尾 > 头, 词们[尾 - 1].类 != .文 { 尾 -= 1 }
    return (头, 尾)
  }

  /// 两端贪心吞修饰符 (修饰符 = 戳/框/图/链, 文是正文).
  /// 返回 (时间, 图标, 正文, 待办). 链接不拆走, 留在正文里;
  /// 多个框词只留第一个当状态, 但都从正文剥掉.
  private static func 拆两端(
    _ 文本: String
  ) -> (String?, String?, String, 待办状态?) {
    let 词们 = 分词(文本)
    guard !词们.isEmpty else {
      return (nil, nil, 文本.trimmingCharacters(in: 两端空白), nil)
    }

    // 单词节点: 整段是正文, 不认图标/框词 (RD20 §1.2); 时间戳/链接照认.
    if 词们.count == 1, 词们[0].类 == .框 || 词们[0].类 == .图 {
      return (nil, nil, 文本.trimmingCharacters(in: 两端空白), nil)
    }

    let (头, 尾) = 两端区(词们)

    // 时间: 两端修饰符区里的第一个戳; 日期 + 时刻两段 (26-8-9 5:03) 合成一个.
    var 时间位: [Int] = []
    if let k = (0..<头).first(where: { 词们[$0].类 == .戳 }) {
      时间位 = [k]
      if !有时刻(词们[k].文), k + 1 < 头, 词们[k + 1].类 == .戳, 有时刻(词们[k + 1].文) {
        时间位.append(k + 1)
      }
    } else if let k = (尾..<词们.count).first(where: { 词们[$0].类 == .戳 }) {
      时间位 = [k]
    }
    let 时间 = 时间位.isEmpty ? nil : 时间位.map { 格式化(词们[$0].文) }.joined(separator: " ")

    // 图标: 两端修饰符区里的非行动图标词, 头在前. 多个用空格隔开, 各画一个胶囊.
    // 行动词 (todo/ing/睡眠/done…) 归待办状态, 不再画胶囊; 优先级低于框词.
    let 图标位 = (0..<头).filter { 词们[$0].类 == .图 } + (尾..<词们.count).filter { 词们[$0].类 == .图 }
    var 显示图标位: [Int] = []
    var 行动状态: 待办状态? = nil
    for k in 图标位 {
      if let 状态 = 行动词状态(词们[k].文) {
        if 行动状态 == nil { 行动状态 = 状态 }
      } else {
        显示图标位.append(k)
      }
    }
    let 图标 = 显示图标位.isEmpty ? nil : 显示图标位.map { 词们[$0].文 }.joined(separator: " ")

    // 框词: 第一个决定左二待办框的状态; 所有框词都不进正文.
    let 框位 = (0..<头).filter { 词们[$0].类 == .框 } + (尾..<词们.count).filter { 词们[$0].类 == .框 }
    let 待办 = 框位.first.flatMap { 框词状态(词们[$0].文) } ?? 行动状态

    // 正文: 原文去掉拆走的戳/框/图标. 链接原样留着.
    let 去 = Set(时间位 + 图标位 + 框位)
    let 正文 = 去.isEmpty ? 文本 : 去掉(文本, 词们: 词们, 位: 去)
    return (时间, 图标, 正文.trimmingCharacters(in: 两端空白), 待办)
  }

  /// 框词 → 状态 (别名先经词表落到规范图标名).
  private static func 框词状态(_ 框词: String) -> 待办状态? {
    图标词[框词].flatMap(待办状态.从图标名)
  }

  /// 行动图标词 (平词) → 状态; 非行动图标返回 nil.
  private static func 行动词状态(_ 词: String) -> 待办状态? {
    待办状态.从行动图标词(词)
  }

  /// 本行第一个可点的框词 (和展示同一套两端规则). 写回时按它替换/删除.
  static func 第一个框词(
    _ 文本: String
  ) -> (范围: Range<String.Index>, 状态: 待办状态)? {
    let 词们 = 分词(文本)
    guard 词们.count > 1 else { return nil }  // 单词节点是正文
    let (头, 尾) = 两端区(词们)
    for (k, 词) in 词们.enumerated() where k < 头 || k >= 尾 {
      guard 词.类 == .框, let 状态 = 框词状态(词.文) else { continue }
      return (词.范围, 状态)
    }
    return nil
  }

  /// 本行第一个行动图标词 (平词状态). 写回时按它原位替换/删除.
  static func 第一个行动图标词(
    _ 文本: String
  ) -> (范围: Range<String.Index>, 状态: 待办状态)? {
    let 词们 = 分词(文本)
    guard 词们.count > 1 else { return nil }  // 单词节点是正文
    let (头, 尾) = 两端区(词们)
    for (k, 词) in 词们.enumerated() where k < 头 || k >= 尾 {
      guard 词.类 == .图, let 状态 = 行动词状态(词.文) else { continue }
      return (词.范围, 状态)
    }
    return nil
  }

  /// 行首符号: 内容开头正好是 符号 + 空格. 返回状态和去掉这两个字符后的内容.
  static func 行首符号(_ 文本: String) -> (状态: 待办状态, 余: String)? {
    guard 文本.count >= 2 else { return nil }
    let 符 = 文本.first!
    let 空格位 = 文本.index(after: 文本.startIndex)
    guard 文本[空格位] == " ", let 状态 = 待办状态.从符号(符) else { return nil }
    return (状态, String(文本.dropFirst(2)))
  }

  /// 去掉内容里所有框词 (行首符号不管). 只认两端修饰区, 和展示一致.
  static func 去框词(_ 文本: String) -> String {
    let 词们 = 分词(文本)
    guard 词们.count > 1 else { return 文本 }  // 单词节点是正文
    let (头, 尾) = 两端区(词们)
    var 位: [Int] = []
    for (k, 词) in 词们.enumerated() where (k < 头 || k >= 尾) && 词.类 == .框 {
      位.append(k)
    }
    guard !位.isEmpty else { return 文本 }
    return 去掉(文本, 词们: 词们, 位: Set(位))
      .trimmingCharacters(in: 两端空白)
  }

  /// 去掉内容里所有行动图标词 (框词/行首符号不管). 保留首个 = 只删后面的.
  static func 去行动图标词(_ 文本: String, 保留首个: Bool = false) -> String {
    let 词们 = 分词(文本)
    guard 词们.count > 1 else { return 文本 }  // 单词节点是正文
    let (头, 尾) = 两端区(词们)
    var 位: [Int] = []
    for (k, 词) in 词们.enumerated()
    where (k < 头 || k >= 尾) && 词.类 == .图 && 行动词状态(词.文) != nil {
      位.append(k)
    }
    if 保留首个, !位.isEmpty { 位.removeFirst() }
    guard !位.isEmpty else { return 文本 }
    return 去掉(文本, 词们: 词们, 位: Set(位))
      .trimmingCharacters(in: 两端空白)
  }

  /// 删掉指定 token; 顺带吃掉旁边一个分隔符, 免得留下双空格.
  private static func 去掉(_ 文本: String, 词们: [词], 位: Set<Int>) -> String {
    var 范围们: [Range<String.Index>] = []
    for k in 位.sorted() {
      var 起 = 词们[k].范围.lowerBound
      var 止 = 词们[k].范围.upperBound
      if 起 > 文本.startIndex, 是分隔(文本[文本.index(before: 起)]) {
        起 = 文本.index(before: 起)
      } else if 止 < 文本.endIndex, 是分隔(文本[止]) {
        止 = 文本.index(after: 止)
      }
      范围们.append(起..<止)
    }

    // 相邻的两个 token 都拆走时会抢同一个分隔符, 范围会重叠, 先合并.
    var 合: [Range<String.Index>] = []
    for r in 范围们 {
      if let 上 = 合.last, r.lowerBound <= 上.upperBound {
        合[合.count - 1] = 上.lowerBound..<max(上.upperBound, r.upperBound)
      } else {
        合.append(r)
      }
    }

    var 出 = ""
    var 到 = 文本.startIndex
    for r in 合 {
      出 += 文本[到..<r.lowerBound]
      到 = r.upperBound
    }
    出 += 文本[到...]
    return 出
  }

  private static func 是分隔(_ c: Character) -> Bool { c == "_" || c.isWhitespace }

  private static let 两端空白 = CharacterSet(charactersIn: " \t\n\r\u{0B}\u{0C}_")

  // MARK: - 链接 / 时间戳的小零件

  /// 裸链接 token: `xxx.dog`, 不含空白和路径分隔符 (s9text.是链接).
  private static func 是链接(_ tok: String) -> Bool {
    guard tok.hasSuffix(".dog"), tok.count > 4 else { return false }
    return !tok.contains { $0.isWhitespace || $0 == "/" || $0 == "\\" }
  }

  /// 链接组: `[...]` 且最后一个词是链接 (s9text.是链接组). 用户的 `[笔记]` 不算.
  private static func 是链接组(_ tok: String) -> Bool {
    guard tok.hasPrefix("["), tok.hasSuffix("]") else { return false }
    let 内 = tok.dropFirst().dropLast()
    guard let 末 = 内.split(whereSeparator: \.isWhitespace).last else { return false }
    return 是链接(String(末))
  }

  /// 正文里的链接 (RD12 / RD20 §2.4): 链接是两端附缀, 夹在正文中间的 `.dog` 不算.
  /// 规则和 拆两端 的边界一致 —— 从头尾各扫一串非正文词.
  static func 链接们(_ 文本: String) -> [链接] {
    let 词们 = 分词(文本)
    guard !词们.isEmpty else { return [] }
    let (头, 尾) = 两端区(词们)

    return 词们.enumerated().compactMap { k, 词 in
      guard 词.类 == .链, k < 头 || k >= 尾 else { return nil }
      let 是组 = 词.文.hasPrefix("[") && 词.文.hasSuffix("]")
      let 内 = 是组 ? String(词.文.dropFirst().dropLast()) : 词.文
      return 链接(文: 内, 目标: 磁盘名(内), 范围: 词.范围)
    }
  }

  /// 链接名 → 磁盘文件名 (s9text.x2_): 日期和时刻先收成 `日期-时刻`,
  /// 空格/斜杠/冒号/制表等一律换 `_`, 再去掉首尾空白和点.
  private static func 磁盘名(_ 文本: String) -> String {
    let ns = 文本 as NSString
    let 收 = 日期时刻粘连.stringByReplacingMatches(
      in: 文本, range: NSRange(location: 0, length: ns.length), withTemplate: "$1-$2")
    let 换 = 收.map { c -> Character in
      switch c {
      case "/", "\\", ":", "\n", "\r", "\t", "\u{0}", " ": "_"
      default: c
      }
    }
    return String(换).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
  }

  private static let 日期时刻粘连 = try! NSRegularExpression(
    pattern: "(\\d{2}-\\d{1,2}-\\d{1,2}) (\\d{1,2}:\\d{1,2})(?=[\\s_/]|$)")

  private static let 戳正则 = try! NSRegularExpression(
    pattern: "^(?:\(时间戳模式))$")
  private static let 日期区正则 = try! NSRegularExpression(
    pattern: "^\\d{2}[_-]\\d{1,2}[_-]\\d{1,2}$")
  private static let 全戳正则 = try! NSRegularExpression(
    pattern: "^(\\d{2})[_-](\\d{1,2})[_-](\\d{1,2})(?:[ -](\\d{1,2})[_:](\\d{1,2}))?$")
  private static let 时分正则 = try! NSRegularExpression(
    pattern: "^(\\d{1,2})[_:](\\d{1,2})$")

  private static func 是时间戳(_ tok: String) -> Bool {
    分组匹配(tok, 戳正则) != nil
  }

  /// 戳里有时刻段. 日期内部的 `_` 不算 (`26_8_9` 是日期, `5_03` 是时分).
  private static func 有时刻(_ 戳: String) -> Bool {
    if 戳.contains(":") { return true }
    guard 戳.contains("_") else { return false }
    return 分组匹配(戳, 日期区正则) == nil
  }

  /// 灰字展示 (f7_stamp.格式化时间戳): 月日时分补零, `_` 换成 `:`.
  private static func 格式化(_ 戳: String) -> String {
    if let m = 分组匹配(戳, 全戳正则) {
      var 出 = String(format: "%@-%02d-%02d", m[1], Int(m[2])!, Int(m[3])!)
      if m[4] != "", m[5] != "" {
        出 += String(format: " %02d:%02d", Int(m[4])!, Int(m[5])!)
      }
      return 出
    }
    if let m = 分组匹配(戳, 时分正则) {
      return String(format: "%02d:%02d", Int(m[1])!, Int(m[2])!)
    }
    return 戳
  }

  /// 正则匹配并按捕获组切开; 下标 0 是整串. 匹配不上返回 nil.
  private static func 分组匹配(_ 文本: String, _ 正则: NSRegularExpression) -> [String]? {
    let ns = 文本 as NSString
    guard let m = 正则.firstMatch(in: 文本, range: NSRange(location: 0, length: ns.length)) else {
      return nil
    }
    return (0..<m.numberOfRanges).map { i in
      let r = m.range(at: i)
      return r.location == NSNotFound ? "" : ns.substring(with: r)
    }
  }

  // MARK: - 词表 (来自 cat 库的 key.yaml)

  /// 关键词 → 图标名. 在表里且不以"框"结尾 = 图标; 以"框"结尾且是状态框 = 框词.
  private static let 图标词 = Cat.keywords
}
