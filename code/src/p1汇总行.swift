// ============================================================================
// 【汇总里的一行】—— 一条待办 + 直接父/子上下文
// ============================================================================
// 主行: 时间(灰) + 正文(白)。
// 下面缩进灰字: 「父：…」一行, 每个直接子节点「子：…」一行。
// 只显示一层, 不递归 —— 和 macOS 汇总的 取祖孙节点 一致。
// 左侧的 checkbox 在列表行里画 (要单独可点), 不在这里。
// ============================================================================

import SwiftUI

struct 汇总行V: View {

  let 项: 待办汇总.项

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: Theme.间距.s4) {
        if let 时间 = 项.时间 {
          Text(时间).foregroundStyle(Theme.secondaryText)
        }
        Text(项.正文).foregroundStyle(Theme.primaryText)
      }

      if let 父 = 项.父 {
        上下文行(前缀: "父：", 内容: 父)
      }
      ForEach(Array(项.子.enumerated()), id: \.offset) { _, 子 in
        上下文行(前缀: "子：", 内容: 子)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lineLimit(1)
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }

  private func 上下文行(前缀: String, 内容: String) -> some View {
    Text(前缀 + 内容)
      .font(.footnote)
      .foregroundStyle(Theme.secondaryText)
  }
}
