// ============================================================================
// 【汇总里的一行】—— 一条待办 + 直接父/子上下文
// ============================================================================
// 主行: checkbox 图标 + 时间(灰) + 正文(白)。
// 下面缩进灰字: 「父：…」一行, 每个直接子节点「子：…」一行。
// 只显示一层, 不递归 —— 和 macOS 汇总的 取祖孙节点 一致。
// ============================================================================

import Cat
import SwiftUI

struct 汇总行V: View {

  let 项: 待办汇总.项
  let 状态: 待办状态?

  var body: some View {
    HStack(alignment: .top, spacing: Theme.间距.s12) {
      if let 状态 {
        Image(状态.图标名, bundle: CatAssets.bundle)
          .resizable()
          .frame(width: 20, height: 20)
          .padding(.top, 1)
          .accessibilityHidden(true)
      }

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: Theme.间距.s4) {
          if let 时间 = 项.时间 {
            Text(时间).foregroundStyle(Theme.secondaryText)
          }
          Text(项.正文).foregroundStyle(Theme.primaryText)
        }

        if let 父 = 项.父 {
          上下文行(前缀: "父：", 上下文: 父)
        }
        ForEach(Array(项.子.enumerated()), id: \.offset) { _, 子 in
          上下文行(前缀: "子：", 上下文: 子)
        }
      }
    }
    .lineLimit(1)
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }

  private func 上下文行(前缀: String, 上下文: 待办汇总.上下文) -> some View {
    let 内容 = [上下文.时间, 上下文.正文].compactMap { $0 }.joined(separator: " ")
    return Text(前缀 + 内容)
      .font(.footnote)
      .foregroundStyle(Theme.secondaryText)
  }
}
