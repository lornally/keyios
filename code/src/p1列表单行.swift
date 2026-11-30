// ============================================================================
// 【列表里的一行】长什么样
// ============================================================================
// 目标长相（对齐 Keynote 稿）：
//
//     ( 今天   10:12 买菜   11:22 洗衣服 )
//       ↑主色   ↑灰   ↑白    ↑灰  ↑白
//
// 一行 = 缩减后的文件名 + 摘要（一级节点的原始文本，最多 3 条）。
// 数据里**没有**"时间"和"正文"两个字段 —— 摘要就是一整条字符串；
// 下面把开头的 "10:12" 拆出来上灰色，纯粹是显示层的临时做法
//（以后 dog 解析器会把前缀/正文/尾缀分好，那时这里就删掉）。
//
// 位置不够时按固定顺序压缩（每一步放得下就停），见下面的 压缩级。
// ============================================================================

import SwiftUI

struct 单行V: View {

  /// 要画的这一篇
  let 日记: 日记

  var body: some View {
    // 按压缩顺序排队，第一个放得下的就是这一行最终的样子。
    // 前六档用 fixedSize 按"完整宽度"去量，量出来超过可用宽度就自动轮下一档；
    // 最后一档不固定宽度，兜底：再挤就让文字自己截断。
    ViewThatFits(in: .horizontal) {
      候选行V(日记: 日记, 级别: .原样).fixedSize(horizontal: true, vertical: false)
      候选行V(日记: 日记, 级别: .名短).fixedSize(horizontal: true, vertical: false)
      候选行V(日记: 日记, 级别: .无时间).fixedSize(horizontal: true, vertical: false)
      候选行V(日记: 日记, 级别: .缩末).fixedSize(horizontal: true, vertical: false)
      候选行V(日记: 日记, 级别: .缩次).fixedSize(horizontal: true, vertical: false)
      候选行V(日记: 日记, 级别: .删末).fixedSize(horizontal: true, vertical: false)
      候选行V(日记: 日记, 级别: .缩首)
    }
    .font(.body)  // 系统正文 17pt, 且跟随"文字大小"设置
    .lineLimit(1)  // 一行放不下就截断（不折行）
    .frame(maxWidth: .infinity, alignment: .leading)

    // 行距和左右留白都交给 List 的默认值（对齐备忘录），这里不再自己给 padding。
    // 背景不在这里画 —— 一整个分块共用一张圆角底, 行与行之间只隔一根线
    // (见 p1列表.swift 的 分块/listContent)。
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 【压缩级】—— 位置不够时按这个顺序往下试
// ────────────────────────────────────────────────────────────────────────────
// 例（三条摘要都在）：
//   原样     9:18 aaaabbbbccceee   10:18 奥额u…   11:18 aoeu…
//   名短     左边名字从 "27周五" 压成 "27"
//   无时间   摘要里的 9:18 / 10:18 / 11:18 全部不画
//   缩末     第三条只留开头 6 个字
//   缩次     第二条也只留开头 6 个字
//   删末     第三条整个不画（第二条保持截短的样子）
//   缩首     第一条也只留开头 6 个字
// ────────────────────────────────────────────────────────────────────────────
private enum 压缩级 {
  case 原样
  case 名短
  case 无时间
  case 缩末
  case 缩次
  case 删末
  case 缩首

  /// 只有最前面两档还画摘要里的时间戳。
  var 显示时间: Bool {
    switch self {
    case .原样, .名短: true
    default: false
    }
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 【按某一档压缩级画出来的整行】
// ────────────────────────────────────────────────────────────────────────────
private struct 候选行V: View {

  let 日记: 日记
  let 级别: 压缩级

  var body: some View {
    let 条们 = 显示条

    HStack(spacing: 10) {
      // 文件名：缩减过的，主色，加粗。名字很短，别让摘要把它挤没了。
      Text(名)
        .foregroundStyle(Theme.accent)
        .fontWeight(.semibold)
        .fixedSize(horizontal: true, vertical: false)

      ForEach(条们.indices, id: \.self) { i in
        HStack(spacing: 4) {
          if 级别.显示时间, let 时间 = 条们[i].时间 {
            Text(时间).foregroundStyle(Theme.secondaryText)  // 时间：灰
          }
          Text(条们[i].正文).foregroundStyle(Theme.primaryText)  // 正文：白
        }
      }
    }
  }

  /// 这一档用完整名字还是极短名字
  private var 名: String {
    级别 == .原样 ? 日记名f.缩写(日记.文件名) : 日记名f.极短(日记.文件名)
  }

  /// 这一档要画的摘要（已经截好、删好；时间戳仍留在结构里，画不画由 显示时间 决定）
  private var 显示条: [条] {
    let 原 = 日记.摘要.map(拆时间)
    switch 级别 {
    case .原样, .名短, .无时间:
      return 原
    case .缩末:
      return 截短(原, 从: 原.count - 1)
    case .缩次:
      return 截短(原, 从: 原.count - 2)
    case .删末:
      // 只有满 3 条时才真的删第三条；少于 3 条没有可删的，退化成和上一档一样
      guard 原.count == 3 else { return 截短(原, 从: 原.count - 2) }
      return [原[0], 截短条(原[1])]
    case .缩首:
      // 第三条已在上一档删掉；这里只把剩下的截短
      let 留 = 原.count == 3 ? Array(原.prefix(2)) : 原
      return 留.map(截短条)
    }
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 【摘要的小零件】
// ────────────────────────────────────────────────────────────────────────────

/// 一条摘要拆开后的样子
private struct 条 {
  let 时间: String?
  let 正文: String
}

/// 摘要开头如果是 "10:12" 这种时间, 拆出来; 拆不出就整条当正文。
/// 纯显示层的事 —— 数据里没这个字段。
private func 拆时间(_ 摘要: String) -> 条 {
  let 两截 = 摘要.split(separator: " ", maxSplits: 1)
  guard 两截.count == 2 else { return 条(时间: nil, 正文: 摘要) }
  let 时分 = 两截[0].split(separator: ":")
  guard 时分.count == 2,
    let 时 = Int(时分[0]), let 分 = Int(时分[1]),
    时 < 24, 分 < 60
  else { return 条(时间: nil, 正文: 摘要) }
  return 条(时间: String(两截[0]), 正文: String(两截[1]))
}

/// 从第 起 条开始往后都截短（起可以为负 / 越界，越界时自然没有效果）。
private func 截短(_ 条们: [条], 从 起: Int) -> [条] {
  条们.enumerated().map {
    $0.offset >= 起 ? 截短条($0.element) : $0.element
  }
}

private func 截短条(_ 原: 条) -> 条 {
  条(时间: 原.时间, 正文: 截短正文(原.正文))
}

/// 摘要正文压缩：只留开头 6 个字，末尾接省略号。
/// 本来就不长的不动 —— 压缩一个短词没意义。
private func 截短正文(_ 正文: String) -> String {
  正文.count > 6 ? String(正文.prefix(6)) + "…" : 正文
}

// ────────────────────────────────────────────────────────────────────────────
// #Preview：不是 app 会跑的代码，只是给编辑器/预览工具"单独画这一屏"用。
// 这里挑了三行不同"时间远近"的（今天 / 前天 / 上月X日），方便一眼看出
// 文件名缩减后长短不一、摘要条数不一样时长什么样。
// 用真的 List 来装 —— 预览里的行距/缩进就是 app 里系统给的那套。
// （完整说明见 p1列表.swift 末尾）
// ────────────────────────────────────────────────────────────────────────────
#Preview {
  ZStack {
    Theme.background.ignoresSafeArea()
    List {
      Section {
        ForEach(["26-10-16_日记", "26-10-14_日记", "26-09-16_日记"], id: \.self) { 名 in
          单行V(日记: 日记表[名]!)
        }
      } header: {
        Text("本周")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.secondaryText)
          .textCase(nil)
      }
    }
    .listStyle(.insetGrouped)
    .listSectionSpacing(.compact)
  }
  .preferredColorScheme(.dark)
}

/// 长摘要：看压缩顺序用（在预览里把手机切窄一点更明显）
#Preview("长摘要") {
  ZStack {
    Theme.background.ignoresSafeArea()
    List {
      Section {
        单行V(
          日记: 日记(
            文件名: "26-10-23_日记",
            摘要: [
              "9:18 aaaabbbbccceee",
              "10:18 奥额u奥额u哦饿啊u欧哦啊哦u",
              "11:18 aoeuoeuoeuo4oeuoeu",
            ]))
      } header: {
        Text("压缩")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.secondaryText)
          .textCase(nil)
      }
    }
    .listStyle(.insetGrouped)
    .listSectionSpacing(.compact)
  }
  .preferredColorScheme(.dark)
}
