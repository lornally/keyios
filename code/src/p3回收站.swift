import SwiftUI

// ============================================================================
// 【回收站】—— 列表左滑删掉的日记, 可恢复
// ============================================================================

struct 回收站V: View {

  @Environment(\.dismiss) private var dismiss
  @State private var 项们: [回收项] = []
  @State private var 加载 = true
  @State private var 出错: String?

  var body: some View {
    NavigationStack {
      Group {
        if 加载 {
          ProgressView()
            .tint(Theme.accent)
        } else if 项们.isEmpty {
          ContentUnavailableView(
            "回收站是空的",
            systemImage: "trash",
            description: Text("列表里左滑删除的日记会先到这里。"))
        } else {
          List {
            ForEach(项们) { 项 in
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text(项.名)
                  if let 日期 = 项.日期 {
                    Text(日期, style: .date)
                      .font(.caption)
                      .foregroundStyle(Theme.secondaryText)
                  }
                }
                Spacer()
                Button("恢复") { 恢复(项) }
              }
            }
          }
        }
      }
      .navigationTitle("回收站")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("关闭") { dismiss() }
        }
      }
    }
    .task { await 读() }
    .alert(
      "恢复失败",
      isPresented: Binding(
        get: { 出错 != nil },
        set: { if !$0 { 出错 = nil } })
    ) {
      Button("好", role: .cancel) {}
    } message: {
      Text(出错 ?? "")
    }
  }

  private func 读() async {
    加载 = true
    项们 = await 日记回收站.项们()
    加载 = false
  }

  private func 恢复(_ 项: 回收项) {
    Task {
      do {
        try await 日记回收站.恢复(项)
        await 读()
      } catch let 错 as 日记回收站.错误 {
        出错 = 错.说明
      } catch {
        出错 = error.localizedDescription
      }
    }
  }
}

#Preview {
  回收站V()
    .preferredColorScheme(.dark)
}
