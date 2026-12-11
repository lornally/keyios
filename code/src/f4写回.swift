import Foundation

// ============================================================================
// 【dog 写回】—— 按行改原文, 不重建整篇
// ============================================================================
// 规则见 设计/D1文档写回.dog:
//   * 文本是唯一真源; 节点只是解析投影, 带 源行/原文, 每次写完重解析。
//   * 编辑框只改内容: 行首缩进和 ● 不进来, 由缩进/折叠操作单独改。
//   * 尾部区、空行、原缩进原样保留; 只有被操作的行会变。
// ============================================================================

enum dog写回 {

  enum 位置 {
    case 前
    case 后
    case 儿子
  }

  // MARK: - 改内容

  /// 把第 行 的内容换成 新内容 (不含行首缩进和 ●)。需要时自动包成块。
  static func 改内容(_ 文本: String, 行: Int, 新内容: String) -> String? {
    var 文 = 行文档(文本)
    guard 文.是节点行(行) else { return nil }
    let 新 = String(新内容.drop { $0 == " " || $0 == "\t" })
    guard !新.isEmpty else { return nil }

    let 前缀 = 文.行首前缀(行)
    if let 数 = 文.开块数(行) {
      guard let 闭 = 文.块闭行(行, 括号数: 数) else { return nil }
      文.行们.replaceSubrange(行...闭, with: 文.造块(前缀: 前缀, 内容: 新))
    } else if 文.要块(新) {
      文.行们.replaceSubrange(行...行, with: 文.造块(前缀: 前缀, 内容: 新))
    } else {
      文.行们[行] = 前缀 + 新
    }
    return 文.文本
  }

  // MARK: - 待办框

  /// 点一下左二待办框: 列表 → 待办 → 持续 → 暂缓 → 完成 → 列表.
  /// 原文用节点自己的 原文 (块节点也能改), 再走 改内容 落回那一行。
  static func 切待办(_ 文本: String, 行: Int, 原文: String) -> String? {
    guard let 新内容 = 循环待办(原文) else { return nil }
    return 改内容(文本, 行: 行, 新内容: 新内容)
  }

  /// 快捷栏直接设状态: 有行首符号改符号, 有框词改第一个框词, 都没有加 "+ ".
  /// 替换而不是追加; 符号行会顺手清掉其它框词 (用户操作时安全).
  static func 设待办(_ 文本: String, 行: Int, 原文: String, 目标: 待办状态) -> String? {
    guard let 新内容 = 设待办内容(原文, 目标: 目标), 新内容 != 原文 else { return nil }
    return 改内容(文本, 行: 行, 新内容: 新内容)
  }

  /// 内容级的待办状态 (行首符号 > 第一个框词 > 第一个平词).
  static func 当前待办(_ 内容: String) -> 待办状态? {
    dog解析.行首符号(内容)?.状态
      ?? dog解析.第一个框词(内容)?.状态
      ?? dog解析.第一个行动图标词(内容)?.状态
  }

  /// 内容里的状态循环 (纯字符串, 给自检和 切待办 复用).
  static func 循环待办(_ 内容: String) -> String? {
    let 当前 = 当前待办(内容)
    let 目标: 待办状态?
    if let 当前 { 目标 = 当前.下一个 } else { 目标 = .待办 }
    return 设待办内容(内容, 目标: 目标)
  }

  /// 把内容的待办标记设成 目标 (nil = 列表). 保持原有形式:
  /// 行首符号 → 改符号; 框词 → 改第一个框词; 平词 → 原位换平词; 都没有 → 新加 "+ ".
  /// 低优先级的隐藏标记顺手清掉 (符号 > 框词 > 平词).
  static func 设待办内容(_ 内容: String, 目标: 待办状态?) -> String? {
    if let 行首 = dog解析.行首符号(内容) {
      let 余 = dog解析.去行动图标词(dog解析.去框词(行首.余))
      guard let 目标 else {
        let 去 = 余.trimmingCharacters(in: 两端空白)
        return 去.isEmpty ? nil : 余
      }
      return String(目标.符号) + " " + 余
    }

    // 框词优先于平词; 框词行清掉平词.
    let 无平词 = dog解析.去行动图标词(内容)
    if let 首 = dog解析.第一个框词(无平词) {
      guard let 目标 else { return 删词(无平词, 首.范围) }
      if 首.状态 == 目标 { return 内容 }  // 同状态不动, 别名也不转码
      return String(无平词[..<首.范围.lowerBound]) + 目标.规范词
        + String(无平词[首.范围.upperBound...])
    }

    // 平词: 原位换, 保留时间戳和其它图标的顺序与位置.
    if dog解析.第一个行动图标词(内容) != nil {
      let 清理 = dog解析.去行动图标词(内容, 保留首个: true)
      guard let 首 = dog解析.第一个行动图标词(清理) else { return nil }
      guard let 目标 else { return 删词(清理, 首.范围) }
      if 首.状态 == 目标 { return 内容 }
      return String(清理[..<首.范围.lowerBound]) + 目标.行动词
        + String(清理[首.范围.upperBound...])
    }

    // 没有标记: 第一次加行首符号, 默认待办.
    guard let 目标, !内容.trimmingCharacters(in: 两端空白).isEmpty else { return nil }
    return String(目标.符号) + " " + 内容
  }

  // MARK: - 汇总页打钩

  /// 汇总页的 checkbox: 按原文已有的形式设状态, 不新增第二种标记。
  static func 切汇总(
    _ 文本: String, 行: Int, 原文: String, 目标: 待办状态
  ) -> String? {
    guard let 新内容 = 设待办内容(原文, 目标: 目标), 新内容 != 原文 else { return nil }
    return 改内容(文本, 行: 行, 新内容: 新内容)
  }

  /// 删掉一个词, 顺带吃掉一个横向分隔符 (别吞换行); 删空了返回 nil.
  private static func 删词(_ 内容: String, _ 范围: Range<String.Index>) -> String? {
    var 起 = 范围.lowerBound
    var 止 = 范围.upperBound
    if 止 < 内容.endIndex, 是分隔(内容[止]) {
      止 = 内容.index(after: 止)
    } else if 起 > 内容.startIndex, 是分隔(内容[内容.index(before: 起)]) {
      起 = 内容.index(before: 起)
    }
    let 新 = String(内容[..<起]) + String(内容[止...])
    return 新.trimmingCharacters(in: 两端空白).isEmpty ? nil : 新
  }

  private static func 是分隔(_ c: Character) -> Bool {
    c == "_" || c == " " || c == "\t"
  }

  private static let 两端空白 = CharacterSet(charactersIn: " \t\n\r\u{0B}\u{0C}_")

  // MARK: - 折叠

  /// 折叠/展开一行: 加减行首的 ●。
  static func 切折叠(_ 文本: String, 行: Int) -> String? {
    var 文 = 行文档(文本)
    guard 文.是节点行(行) else { return nil }
    let 缩 = 文.缩进串(行)
    let 余 = 文.行们[行].dropFirst(缩.count)
    if 余.hasPrefix("●") {
      文.行们[行] = String(缩) + 余.dropFirst()
    } else {
      文.行们[行] = String(缩) + "●" + 余
    }
    return 文.文本
  }

  /// 批量设置折叠 (全部收起/展开用)。只加减 ●, 不改行数。
  static func 设折叠(_ 文本: String, 行们: [Int], 折叠: Bool) -> String? {
    var 文 = 行文档(文本)
    for 行 in 行们 {
      guard 文.是节点行(行) else { continue }
      let 缩 = 文.缩进串(行)
      let 余 = 文.行们[行].dropFirst(缩.count)
      let 有 = 余.hasPrefix("●")
      if 折叠 && !有 {
        文.行们[行] = String(缩) + "●" + 余
      } else if !折叠 && 有 {
        文.行们[行] = String(缩) + 余.dropFirst()
      }
    }
    return 文.文本
  }

  // MARK: - 插入 / 删除 / 缩进 / 移动

  /// 空正文里插第一行 (还没有任何节点时用)。返回新行号。
  static func 插入首行(_ 文本: String, 内容: String) -> (文本: String, 行: Int)? {
    var 文 = 行文档(文本)
    let 行 =
      文.行们.indices.first {
        !文.块内[$0] && 行文档.是昭标记(文.行们[$0])
      } ?? 文.体止
    let 新行们 = 文.新行(前缀: "", 内容: 内容)
    guard !新行们.isEmpty else { return nil }
    文.行们.insert(contentsOf: 新行们, at: 行)
    return (文.文本, 行)
  }

  /// 在目标节点下面插一个新节点。当儿子 = 第一个儿子; 否则 = 弟弟。
  /// 返回新节点所在的行号。
  static func 插入(
    _ 文本: String, 目标行: Int, 当儿子: Bool, 内容: String
  ) -> (文本: String, 行: Int)? {
    var 文 = 行文档(文本)
    guard 文.是节点行(目标行) else { return nil }
    let 目标缩 = 文.缩进宽(目标行)

    let 行: Int
    let 新缩: Int
    if 当儿子 {
      行 = 文.自身止行(目标行) + 1
      新缩 = 目标缩 + 2
      文.去折叠标(目标行)  // 插儿子后要能看见
    } else {
      行 = 文.子树止行(目标行)
      新缩 = 目标缩
    }

    let 新行们 = 文.新行(前缀: String(repeating: " ", count: 新缩), 内容: 内容)
    guard !新行们.isEmpty else { return nil }
    文.行们.insert(contentsOf: 新行们, at: 行)
    return (文.文本, 行)
  }

  /// 删除一行节点。折叠的删整枝; 没折叠的只删本行, 儿子自动接到上一行
  /// (哥哥/父亲) —— 行不动, 缩进本来就比上一行深, 解析器会重新挂对。
  static func 删除(_ 文本: String, 行: Int, 折叠: Bool) -> String? {
    var 文 = 行文档(文本)
    guard 文.是节点行(行) else { return nil }
    let 止 = 折叠 ? 文.子树止行(行) : 文.自身止行(行) + 1
    文.行们.removeSubrange(行..<止)
    return 文.文本
  }

  /// 缩进/反缩进一格。增加 = 当上一个兄弟的儿子; 减少 = 当父亲的弟弟。
  /// 返回新文本和这一行搬完后的新行号 (编辑态要回到同一节点)。
  static func 缩进(
    _ 文本: String, 行: Int, 增加: Bool
  ) -> (文本: String, 行: Int)? {
    let 文 = 行文档(文本)
    guard 文.是节点行(行) else { return nil }
    if 增加 {
      guard let 前 = 文.前兄弟行(行) else { return nil }
      var 新文 = 文
      return 新文.搬运(从: 行, 到: 新文.自身止行(前) + 1, 新缩: 新文.缩进宽(前) + 2)
    } else {
      guard let 父 = 文.父行(行) else { return nil }
      let 父止 = 文.子树止行(父)
      var 新文 = 文
      return 新文.搬运(从: 行, 到: 父止, 新缩: 新文.缩进宽(父))
    }
  }

  /// 拖动: 把 从 这棵子树搬到目标行的 前/后/儿子。返回移动后的行号。
  static func 移动(
    _ 文本: String, 从: Int, 到目标: Int, 位置: 位置
  ) -> (文本: String, 行: Int)? {
    var 文 = 行文档(文本)
    guard 文.是节点行(从), 文.是节点行(到目标) else { return nil }
    let 子止 = 文.子树止行(从)
    guard !(到目标 >= 从 && 到目标 < 子止) else { return nil }  // 不能进自己子树

    let 目标缩 = 文.缩进宽(到目标)
    let 到: Int
    let 新缩: Int
    switch 位置 {
    case .前:
      到 = 到目标
      新缩 = 目标缩
    case .后:
      到 = 文.子树止行(到目标)
      新缩 = 目标缩
    case .儿子:
      到 = 文.自身止行(到目标) + 1
      新缩 = 目标缩 + 2
      文.去折叠标(到目标)
    }
    return 文.搬运(从: 从, 到: 到, 新缩: 新缩)
  }

  // MARK: - 落盘

  static func 写(_ 文本: String, 到 url: URL) throws {
    try 文本.write(to: url, atomically: true, encoding: .utf8)
  }
}

// ============================================================================
// 行文档: 一次操作里的临时行数组
// ============================================================================

private struct 行文档 {
  var 行们: [String]
  /// 正文结束: 第一行 父/形 标记的行号 (之后是尾部区)
  let 体止: Int
  /// 包装块内部行 (内容行 + 闭括号行); 这些不是节点行
  let 块内: [Bool]

  init(_ 文本: String) {
    let 行们 = 文本.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let 块内 = Self.标块内(行们)
    self.行们 = 行们
    self.块内 = 块内
    self.体止 =
      行们.indices.first {
        !块内[$0] && Self.是尾标记(行们[$0])
      } ?? 行们.count
  }

  var 文本: String { 行们.joined(separator: "\n") }

  // MARK: - 判断

  func 是节点行(_ 行: Int) -> Bool {
    行 >= 0 && 行 < 体止 && !块内[行] && !是空行(行)
      && !Self.是尾标记(行们[行]) && !Self.是昭标记(行们[行])
  }

  func 是空行(_ 行: Int) -> Bool {
    行 >= 0 && 行 < 行们.count
      && 行们[行].allSatisfy { $0 == " " || $0 == "\t" }
  }

  func 缩进串(_ 行: Int) -> Substring {
    行们[行].prefix { $0 == " " || $0 == "\t" }
  }

  func 缩进宽(_ 行: Int) -> Int {
    缩进串(行).reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
  }

  func 行首前缀(_ 行: Int) -> String {
    let 缩 = 缩进串(行)
    let 余 = 行们[行].dropFirst(缩.count)
    return String(缩) + (余.hasPrefix("●") ? "●" : "")
  }

  func 开块数(_ 行: Int) -> Int? {
    dog解析.开块数(行们[行])
  }

  func 块闭行(_ 行: Int, 括号数: Int) -> Int? {
    let 闭 = String(repeating: "]", count: 括号数)
    return ((行 + 1)..<行们.count).first { 行们[$0] == 闭 }
  }

  /// 这一行自己的结尾: 块节点是闭括号行, 普通节点就是自己。
  func 自身止行(_ 行: Int) -> Int {
    guard let 数 = 开块数(行), let 闭 = 块闭行(行, 括号数: 数) else { return 行 }
    return 闭
  }

  /// 这棵子树之后的第一行 (不含尾部区)。
  func 子树止行(_ 行: Int) -> Int {
    let 本缩 = 缩进宽(行)
    var i = 自身止行(行) + 1
    var 止 = i
    while i < 体止 {
      if 是空行(i) {
        i += 1
        continue
      }
      if 缩进宽(i) <= 本缩 { break }
      if let 数 = 开块数(i), let 闭 = 块闭行(i, 括号数: 数) {
        i = 闭 + 1
      } else {
        i += 1
      }
      止 = i
    }
    return 止
  }

  /// 范围内所有节点行 (不含块内容行 / 闭括号行)。
  func 节点行们(_ 范围: Range<Int>) -> [Int] {
    var 出: [Int] = []
    var i = max(范围.lowerBound, 0)
    let 止 = min(范围.upperBound, 行们.count)
    while i < 止 {
      if 块内[i] || 是空行(i) {
        i += 1
        continue
      }
      if Self.是尾标记(行们[i]) || Self.是昭标记(行们[i]) {
        i += 1
        continue
      }
      出.append(i)
      if let 数 = 开块数(i), let 闭 = 块闭行(i, 括号数: 数) {
        i = 闭 + 1
      } else {
        i += 1
      }
    }
    return 出
  }

  /// 父节点行: 前面最近的、缩进更浅的节点行。
  func 父行(_ 行: Int) -> Int? {
    let 本缩 = 缩进宽(行)
    let 起 = 区起(行)
    var i = 行 - 1
    while i >= 起 {
      if 是节点行(i) && 缩进宽(i) < 本缩 { return i }
      i -= 1
    }
    return nil
  }

  /// 上一个兄弟行: 父行之后、本行之前, 最近的同缩进节点行。
  func 前兄弟行(_ 行: Int) -> Int? {
    let 本缩 = 缩进宽(行)
    let 起 = (父行(行) ?? -1) + 1
    var i = 行 - 1
    while i >= max(起, 区起(行)) {
      if 是节点行(i) && 缩进宽(i) == 本缩 { return i }
      i -= 1
    }
    return nil
  }

  /// 本行所在的子树区起点: 昭标记的下一行 (左边是 0)。
  func 区起(_ 行: Int) -> Int {
    var i = 行 - 1
    while i >= 0 {
      if !块内[i] && Self.是昭标记(行们[i]) { return i + 1 }
      i -= 1
    }
    return 0
  }

  // MARK: - 改动

  /// 把子树 从 搬到 到 (原文本坐标), 整体改缩进。返回新行号。
  mutating func 搬运(
    从: Int, 到 原到: Int, 新缩: Int
  ) -> (文本: String, 行: Int)? {
    let 子止 = 子树止行(从)
    let 剪数 = 子止 - 从
    guard 原到 <= 从 || 原到 >= 子止 else { return nil }

    let 本缩 = 缩进宽(从)
    let 子行们 = 节点行们(从..<子止)
    let 差 = 新缩 - 本缩

    var 块 = Array(行们[从..<子止])
    if 差 != 0 {
      for 原 in 子行们 {
        let 内 = 原 - 从
        guard 块.indices.contains(内) else { continue }
        块[内] = 移行缩进(块[内], 差: 差)
      }
    }

    行们.removeSubrange(从..<子止)
    let 到 = 原到 > 从 ? 原到 - 剪数 : 原到
    guard 到 >= 0, 到 <= 行们.count else { return nil }
    行们.insert(contentsOf: 块, at: 到)
    return (文本, 到)
  }

  mutating func 去折叠标(_ 行: Int) {
    guard 是节点行(行) else { return }
    let 缩 = 缩进串(行)
    let 余 = 行们[行].dropFirst(缩.count)
    if 余.hasPrefix("●") {
      行们[行] = String(缩) + 余.dropFirst()
    }
  }

  func 移行缩进(_ 行: String, 差: Int) -> String {
    let 缩 = 行.prefix { $0 == " " || $0 == "\t" }
    if 差 > 0 {
      return String(repeating: " ", count: 差) + 行
    }
    var 前缀 = String(缩)
    var 余 = -差
    while 余 > 0, let 末 = 前缀.last {
      余 -= 末 == "\t" ? 2 : 1
      前缀.removeLast()
    }
    return 前缀 + 行.dropFirst(缩.count)
  }

  // MARK: - 块

  func 要块(_ 文本: String) -> Bool {
    if 文本.contains("\n") { return true }
    let 行们 = 文本.split(separator: "\n", omittingEmptySubsequences: false)
    for 行 in 行们 {
      let 正 = 行.drop { $0 == " " }
      if 正.hasPrefix("●") { return true }
      if dog解析.开块数(String(行)) != nil { return true }
      if 正.count >= 3 && 正.allSatisfy({ $0 == "]" }) { return true }
    }
    for 标 in ["----- 昭 -----", "----- 父 -----", "----- 形 -----"] {
      if 文本.contains(标) { return true }
    }
    return false
  }

  func 造块(前缀: String, 内容: String) -> [String] {
    let 行们 = 内容.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let 数 = max(3, 行们.map { 最长闭括号($0) }.max().map { $0 + 1 } ?? 3)
    return [前缀 + String(repeating: "[", count: 数)]
      + 行们
      + [String(repeating: "]", count: 数)]
  }

  /// 新节点的一行 (需要包装就多行)。
  func 新行(前缀: String, 内容: String) -> [String] {
    let 新 = String(内容.drop { $0 == " " || $0 == "\t" })
    guard !新.isEmpty else { return [] }
    return 要块(新) ? 造块(前缀: 前缀, 内容: 新) : [前缀 + 新]
  }

  private func 最长闭括号(_ 行: String) -> Int {
    var 最长 = 0
    var 现在 = 0
    for c in 行 {
      if c == "]" {
        现在 += 1
        最长 = max(最长, 现在)
      } else {
        现在 = 0
      }
    }
    return 最长
  }

  // MARK: - 标记 / 块内

  static func 是尾标记(_ 行: String) -> Bool {
    let 正 = 行.trimmingCharacters(in: .whitespaces)
    return 正 == "----- 父 -----" || 正 == "----- 形 -----"
  }

  static func 是昭标记(_ 行: String) -> Bool {
    行.trimmingCharacters(in: .whitespaces) == "----- 昭 -----"
  }

  /// 标出所有块内部行 (内容 + 闭括号); 开括号行本身不算内部。
  static func 标块内(_ 行们: [String]) -> [Bool] {
    var 块内 = [Bool](repeating: false, count: 行们.count)
    var i = 0
    while i < 行们.count {
      guard let 数 = dog解析.开块数(行们[i]) else {
        i += 1
        continue
      }
      let 闭 = String(repeating: "]", count: 数)
      guard let j = ((i + 1)..<行们.count).first(where: { 行们[$0] == 闭 }) else {
        i += 1  // 没闭合: 当普通行
        continue
      }
      for k in (i + 1)...j { 块内[k] = true }
      i = j + 1
    }
    return 块内
  }
}
