import SwiftUI

// 启动后的第一屏: 先把日记表从磁盘读出来, 读完再交给列表页。
//
// 为什么要垫这一层: 读盘可能要等 iCloud 下载, 会慢; 列表页只该管"怎么画",
// 不该在 init 里干等。所以读盘放后台, 读完改一下 @State, SwiftUI 自动重画。
//
// 为什么第一次打开特别慢 (2026-11-15 的推断):
//   第一次 iCloud 要先认容器, 把这几十个小文件从云端同步到本地, 可能要十几秒;
//   读完文件就落到本地了, 所以第二次打开是毫秒级。慢的不是界面, 是 iCloud。
//   既然等躲不掉, 就把"在等什么"画出来 —— 见下面的 加载页。
struct 根V: View {

  /// 已经读到内存里的日记。不是读完才赋值 —— 名单一到就先摆空行,
  /// 之后读一篇填一行 (见 处理).
  @State private var 表: [String: 日记] = [:]

  /// 读失败时的说明 (找不到目录等)
  @State private var 出错: String?

  /// 目录在了 (哪怕里面没有 .dog) —— 空目录也进列表, 显示样例/新建入口
  @State private var 目录ok = false

  /// 正在读的时候 .task 和 scenePhase 会同时来, 别叠第二份
  @State private var 是否在装 = false

  /// 从后台回到前台时重读一遍 —— 在 Mac 上改了日记, 切回来就能看到
  @Environment(\.scenePhase) private var 场景

  var body: some View {
    ZStack {
      Theme.background.ignoresSafeArea()

      if 目录ok {
        列表v(日记表: 表, 重读: { await 装载() })
      } else if let 出错 {
        ContentUnavailableView(
          "读不到日记",
          systemImage: "exclamationmark.triangle",
          description: Text(出错))
      } else {
        加载页
      }
    }
    .task { await 装载() }
    .onChange(of: 场景) { _, 新场景 in
      if 新场景 == .active { Task { await 装载() } }
    }
  }

  // MARK: - 加载页

  /// 目录一列出来就切到列表 (列表自己一行一行长出来), 所以这一页只管
  /// "还没拿到名单"的那段等待 —— 说清在等什么 (正在连接 iCloud…), 别干转圈。
  private var 加载页: some View {
    VStack(spacing: Theme.间距.s16) {
      Text("Keyios")
        .font(.largeTitle.weight(.semibold))
        .foregroundStyle(Theme.accent)

      ProgressView()
        .controlSize(.large)
        .tint(Theme.accent)

      Text("正在连接 iCloud…")
        .font(.footnote)
        .foregroundStyle(Theme.secondaryText)
    }
    .padding(.horizontal, Theme.间距.s40)
  }

  // MARK: - 读盘

  private func 装载() async {
    guard !是否在装 else { return }  // 启动时 .task 和 scenePhase 会同时触发
    是否在装 = true
    defer { 是否在装 = false }

    let 起 = Date()

    // 目录探测和读文件都可能等 iCloud, 都扔到后台线程。
    // Task.detached 而不是普通 Task: 普通 Task 会继承主线程, 照样卡界面。
    let 目录起 = Date()
    let 目录 = await Task.detached(priority: .userInitiated) {
      // 目录只问一次 —— url(forUbiquityContainerIdentifier:) 第一次会很慢
      日记读取.目录()
    }.value
    let 目录毫秒 = 打点.毫秒(目录起)

    guard let 目录 else {
      目录ok = false
      出错 = "找不到 iCloud 容器 \(日记读取.容器id)。\n真机要先登录 iCloud 并打开 iCloud Drive。"
      打点.记(String(format: "找不到 iCloud 目录: 探测 %.0f ms", 目录毫秒))
      return
    }
    目录ok = true

    // 边读边报: 名单先到 -> 列表先摆出所有行; 之后读一篇填一行, 不等全部读完
    let 读起 = Date()
    let 结果 = await Task.detached(priority: .userInitiated) { () -> [String: 日记] in
      await 日记读取.读表(目录: 目录) { 事件 in
        // 回调在后台线程, 改界面要回主线程
        Task { @MainActor in 处理(事件) }
      }
    }.value
    let 读毫秒 = 打点.毫秒(读起)
    打点.记(
      String(
        format: "读表完成 %d 篇: 目录 %.0f ms, 读完 %.0f ms, 总 %.0f ms",
        结果.count, 目录毫秒, 读毫秒, 打点.毫秒(起)))

    if 结果.isEmpty {
      表 = [:]  // 文件删光了: 别留旧行
      出错 = nil  // 空目录不是错误, 列表页显示样例/新建入口
    } else {
      出错 = nil
      表 = 结果  // 收尾对齐: 把已经不在磁盘上的行去掉
    }
  }

  /// 把读表过程中的事件落到界面上
  private func 处理(_ 事件: 日记读取.读表事件) {
    switch 事件 {
    case .名单(let 项们):
      // 先把行摆出来 (摘要空着), 像 Apple Notes: 有标题先看, 内容慢慢填
      for 项 in 项们 where 表[项.名] == nil {
        表[项.名] = 日记(文件名: 项.名, 摘要: [], 修改日: 项.修改日)
      }
    case .读到一篇(let 名, let 摘要, let 修改日, let 搜索, let 全文, let 文件):
      表[名] = 日记(
        文件名: 名, 摘要: 摘要, 修改日: 修改日, 搜索: 搜索, 全文: 全文, 文件: 文件)
    }
  }
}
