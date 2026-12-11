// ============================================================================
// 【待办汇总】—— 从所有日记里按状态抽出条目, 给底栏的四个状态视图用
// ============================================================================
// 只读第一版: 不做写回, 也不生成待办.dog。macOS 那份落盘到 ~/.keydog 是为了
// 链接和 help 态; iOS 从内存里已经读到的全文现算就够, 写进 iCloud 反而会多出
// 一篇假日记。
//
// 状态从两种写法来:
//   * 框词 / 行首符: 解析器已经落到 脑图节点.待办 (行首符合并后自动生效)
//   * 尾缀行动图标词 (todo/done/ing/hold/pending): 没有框词时兜底
// 写回要按源文件原来的形式改 (平词改平词 / 框词改框词), 所以这里只读, 不归一。
//
// 每条汇总 = 节点正文 + 直接父/子上下文 (对齐 macOS 的 取祖孙节点: 只带一层)。
// ============================================================================

import Cat
import Foundation

enum 待办汇总 {

  /// 汇总行下面带的一个上下文节点 (直接父 / 直接子)。
  struct 上下文: Hashable {
    let 时间: String?
    let 正文: String

    init?(节点: 脑图节点?) {
      guard let 节点, !节点.正文.isEmpty else { return nil }
      self.时间 = 节点.时间
      self.正文 = 节点.正文
    }
  }

  struct 项: Identifiable {
    let 文件名: String
    let 源行: Int
    let 时间: String?
    let 正文: String
    let 父: 上下文?
    let 子: [上下文]

    var id: String { "\(文件名)#\(源行)" }
  }

  /// 一个来源文件 = 一个块 (列表里的一组 Section)。
  struct 块: Identifiable {
    let 文件名: String
    let 标题: String
    let 项们: [项]

    var id: String { 文件名 }
  }

  // MARK: - 状态

  /// 节点状态: 框词/行首符优先; 没有就从尾缀行动图标词兜底。
  static func 状态(of 节点: 脑图节点) -> 待办状态? {
    if let 待办 = 节点.待办 { return 待办 }
    guard let 图标 = 节点.图标 else { return nil }
    for 词 in 图标.split(separator: " ") {
      if let 状态 = 行动图标状态(String(词)) { return 状态 }
    }
    return nil
  }

  /// 尾缀行动图标词 → 状态。词先经 cat 词表落到规范图标名, 再认。
  /// 平词 todo/done 在 dog 里是普通状态图标 (不是可点的框词), 这里只是读。
  static func 行动图标状态(_ 词: String) -> 待办状态? {
    guard let 名 = Cat.keywords[词] else { return nil }
    switch 名 {
    case "todo", "沙漏", "沙漏3": return .待办  // 待定/pending 并入待办 (同 待办状态.从图标名)
    case "ing": return .持续
    case "睡眠": return .暂缓
    case "方格旗右杆": return .完成
    default: return nil
    }
  }

  // MARK: - 构建

  /// 日记们按传入顺序成块 (调用方已经按日期倒序排好); 块内按原文顺序。
  /// 没有源行的节点跳过: 汇总靠源行跳回原文, 跳不了的不进汇总。
  static func 构建(日记们: [日记], 目标状态: 待办状态) -> [块] {
    var 块们: [块] = []
    for 日记 in 日记们 {
      guard let 全文 = 日记.全文 else { continue }
      let 值 = dog解析.解析(全文)
      var 项们: [项] = []

      func 收(_ 列表: [脑图节点], 父: 脑图节点?) {
        for 节点 in 列表 {
          if !节点.正文.isEmpty, let 源行 = 节点.源行, 状态(of: 节点) == 目标状态 {
            项们.append(
              项(
                文件名: 日记.文件名,
                源行: 源行,
                时间: 节点.时间,
                正文: 节点.正文,
                父: 上下文(节点: 父),
                子: 节点.子.compactMap { 上下文(节点: $0) }))
          }
          收(节点.子, 父: 节点)
        }
      }
      收(值.树, 父: nil)

      if !项们.isEmpty {
        块们.append(
          块(文件名: 日记.文件名, 标题: 日记名f.缩写(日记.文件名), 项们: 项们))
      }
    }
    return 块们
  }
}
