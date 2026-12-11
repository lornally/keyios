// ============================================================================
// 【脑图节点】—— 详情页要画的数据
// ============================================================================
// 由 f3解析dog 从 .dog 文本造 (rules: openlib/dog/参考备用/设计归档/dog格式细节.md §6).
// ============================================================================

import Cat

/// 待办状态 (dog 词表 5 态: 待办/持续/暂缓/完成; 列表 = 无框).
enum 待办状态: String, Sendable {
  case 待办
  case 持续
  case 暂缓
  case 完成

  /// 写回原文用的规范框词 (点完归一, 见 RD20 §2.2).
  var 规范词: String {
    switch self {
    case .待办: "未办框"
    case .持续: "进行框"
    case .暂缓: "暂缓框"
    case .完成: "已办框"
    }
  }

  /// 图标名 = 规范框词 (cat 的图标名).
  var 图标名: String { 规范词 }

  /// 行首符号 (dog 规范): + 待办, - 持续, | 暂缓, x 完成.
  var 符号: Character {
    switch self {
    case .待办: "+"
    case .持续: "-"
    case .暂缓: "|"
    case .完成: "x"
    }
  }

  static func 从符号(_ 符: Character) -> 待办状态? {
    switch 符 {
    case "+": .待办
    case "-": .持续
    case "|": .暂缓
    case "x": .完成
    default: nil
    }
  }

  /// 点一下的下一个状态; nil = 列表(无框).
  var 下一个: 待办状态? {
    switch self {
    case .待办: .持续
    case .持续: .暂缓
    case .暂缓: .完成
    case .完成: nil
    }
  }

  /// 框词 → 状态. 别名先经 Cat.keywords 落到规范图标名, 再进这里.
  static func 从图标名(_ 名: String) -> 待办状态? {
    switch 名 {
    case "未办框", "待定框": .待办
    case "进行框": .持续
    case "暂缓框": .暂缓
    case "已办框": .完成
    default: nil
    }
  }

  /// 尾缀平词的规范写法 (写回时原位替换用).
  var 行动词: String {
    switch self {
    case .待办: "todo"
    case .持续: "ing"
    case .暂缓: "hold"
    case .完成: "done"
    }
  }

  /// 尾缀行动图标词 → 状态. 词先经 Cat.keywords 落到规范图标名.
  /// 平词在 dog 里是普通状态图标 (不是可点的框词), 汇总页把它们和框词当同一状态轴.
  static func 从行动图标词(_ 词: String) -> 待办状态? {
    guard let 名 = Cat.keywords[词] else { return nil }
    return switch 名 {
    case "todo", "沙漏", "沙漏3": .待办  // 待定/pending 并入待办
    case "ing": .持续
    case "睡眠": .暂缓
    case "方格旗右杆": .完成
    default: nil
    }
  }
}

struct 脑图节点: Identifiable, Equatable, Sendable {

  /// 稳定身份: 折叠、编辑焦点都认它。改正文不会变, 所以别拿正文当 id。
  let id: String

  /// 行首时间戳(如 "08:30"), 显示成灰色; 没有就是 nil。
  var 时间: String? = nil

  /// 正文 —— 显示和编辑的都是它。
  var 正文: String

  /// 行尾图标词(ing / todo / done / !!), 显示成小胶囊; 没有就是 nil。
  var 图标: String? = nil

  /// 本行第一个框词的状态 (左二待办框); nil = 列表(无框)。
  var 待办: 待办状态? = nil

  /// 儿子, 按显示顺序。
  var 子: [脑图节点] = []

  /// 原文行号 (规范化换行后的 0 起; 包装块节点 = 开括号行)。
  /// 解析产物, 只用于写回; 每次重解析都会重算。
  var 源行: Int? = nil

  /// 这一行的原文: 去掉行首缩进和 ● 后剩下的那段。
  /// 包装块节点是块内容。编辑态显示和修改的都是它。
  var 原文: String? = nil

  var 有子: Bool { !子.isEmpty }

  /// 折叠徽上的 "+N": 所有子孙的数量。
  var 后代数: Int { 子.reduce(0) { $0 + 1 + $1.后代数 } }
}
