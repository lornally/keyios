// ============================================================================
// 【日记列表页】—— 目前唯一做完的页面（见 设计/归档/mvp.md）
// ============================================================================
// 设计要点：
//   * 背景黑，主色绿
//   * **头部不放任何点击区**（为了单手操作；回收站气泡是唯一例外）
//   * 列表全屏，每行 = 文件名（缩减过）+ 最多 3 条摘要
//   * 底栏四个符号 = 四个状态; 点一下切换成该状态的跨文件汇总, 再点回到日记列表
//
// 这一页还负责"当爹"：底部条上的搜索/新建、列表行的点击，都由它来响应。
// ============================================================================

import Cat
import SwiftUI

struct 列表v: View {

  /// 内存里的日记表: 文件名 -> 那一篇。
  /// 字典本身**无序**，列表要的顺序在下面现排。
  /// 由 根V 从 iCloud 目录读出来传进来；#Preview 里传的是 t1 的假数据。
  let 日记表: [String: 日记]
  /// 从详情页返回时重读一遍 (那边可能刚写回)
  var 重读: () async -> Void = {}
  @State private var 出现过 = false

  // ── 状态 ──
  // `@State` = "这个值会变，变了就重画界面"。
  // 类比 Qt：相当于一个信号量，只不过你不用手动 connect/emit，SwiftUI 自动盯着。
  //
  // 用 `private` 是因为这些值只属于这一页，外面（App）不需要也不该碰。
  @State private var searchText = ""  // 搜索框里打的字
  @State private var isSearching = false  // 搜索开着吗？(点底部放大镜时置 true)
  @State private var 路径 = NavigationPath()
  @State private var 出错: 提示?
  @State private var 新建中 = false
  @State private var 待删: 日记?
  @State private var 筛选: 待办状态?
  /// 当前状态下跨文件的待办汇总。筛选为空时是空数组。
  /// 进筛选时建一次快照, 之后点框只改行本身, 不重建 —— 行不消失。
  @State private var 汇总: [待办汇总.块] = []
  /// 正在写回的行 (id)。挡住连点: 第二次点要等第一次写完重读。
  @State private var 写回中: Set<String> = []
  @State private var 显示回收站 = false

  /// 分组用的日期: 文件名里的日期优先, 解不出来就用文件的修改时间。
  /// 文件名优先是因为"改过一次"不该让一篇 10 月的日记跳到今天。
  private func 归组日期(_ d: 日记) -> Date? {
    日记名f.日期(d.文件名) ?? d.修改日
  }

  /// 字典 -> 列表。按日期**倒序**（新的在上）。
  /// 两样日期都没有的（正常不会发生）排在最后，它们之间按名字排。
  private var 按日期排: [日记] {
    日记表.values.sorted { a, b in
      switch (归组日期(a), 归组日期(b)) {
      case (let x?, let y?): return x > y
      case (nil, _?): return false  // 没日期的沉底
      case (_?, nil): return true
      default: return a.文件名 < b.文件名
      }
    }
  }

  /// 搜索时只留对得上的日记。状态筛选不再过滤文件 —— 它切换成按条汇总的视图。
  private var 过滤后: [日记] {
    guard 搜索中 else { return 按日期排 }
    return 按日期排.filter { d in
      d.文件名.contains(searchText)  // 磁盘文件名
        || 日记名f.缩写(d.文件名).contains(searchText)  // 缩减后的名字
        || d.摘要.contains { $0.contains(searchText) }  // 任一条摘要
    }
  }

  private var 搜索中: Bool { isSearching && !searchText.isEmpty }

  /// 分块顺序: 本周在最前, 其余按月倒序。
  /// 今年的月份标题只写「11月」; 去年及更早写「2025年12月」。
  private var 分块: [列表块] {
    let 历 = Calendar.current
    let 今年 = 历.component(.year, from: Date())
    let 本周起点 = 历.dateInterval(of: .weekOfYear, for: Date())?.start

    // 排序键: 本周 = Int.max, 月份 = 年*100+月, 无日期 = 0。
    // 过滤后已经是日期倒序, 同一块里的顺序也就保住了。
    let 分组 = Dictionary(grouping: 过滤后) { d -> 分块键 in
      guard let 日 = 归组日期(d) else {
        return 分块键(排序: 0, 标题: "无日期", 显示标题: true)
      }
      if let 本周起点, 日 >= 本周起点 {
        return 分块键(排序: .max, 标题: "本周", 显示标题: false)
      }
      let 年 = 历.component(.year, from: 日)
      let 月 = 历.component(.month, from: 日)
      let 标题 = 年 == 今年 ? "\(月)月" : "\(年)年\(月)月"
      return 分块键(排序: 年 * 100 + 月, 标题: 标题, 显示标题: true)
    }
    return 分组.sorted { $0.key.排序 > $1.key.排序 }
      .map {
        列表块(
          标题: $0.key.标题, 日记们: $0.value, 显示标题: $0.key.显示标题)
      }
  }

  var body: some View {
    // NavigationStack 管"页面推进/返回"。
    NavigationStack(path: $路径) {
      ZStack {
        Theme.background.ignoresSafeArea()
        listContent
      }
      // 右上角回收站气泡。回收站是低频操作, 不占底栏位置 —— 这是"头部不放
      // 点击区"的唯一例外 (见 设计/P1列表页.dog)。列表从它下面滚过去。
      .overlay(alignment: .topTrailing) {
        回收站气泡
      }

      // ── 搜索：交给系统，不自己写 ──
      // `.searchable` 是系统给的搜索能力：搜索框长什么样、放在屏幕哪儿、
      // 键盘怎么弹、点外面怎么关，全归系统管。
      //
      // 为什么必须用它而不是自己搭一个输入框：
      // 自己搭就等于把"搜索该长什么样"这个决定**冻结在我写代码那天**，
      // 以后 iOS 改了搜索的位置和样式，我的代码不会跟着变。
      // 系统版会跟着系统版本自动变 —— iOS 26 的搜索框位置就跟以前不一样了。
      //
      // `isPresented: $isSearching` 让我们能从外面控制"搜索开不开"，
      // 底部那个放大镜按钮就是靠它把搜索唤起/收起的。
      .searchable(
        text: $searchText, isPresented: $isSearching,
        prompt: Text(筛选 == nil ? "搜索日记" : "搜索条目"))
      // 让搜索平时"收成一个按钮"，点开才展开成输入框。
      // 不加这行的话它会常驻占着屏幕底部一整条（之前的截图就是这样）。
      .modifier(MinimizedSearchField())

      // 列表行是 NavigationLink(value:)，点进这里定义的详情页
      .navigationDestination(for: 打开目标.self) { 目标 in
        脑图V(
          日记: 目标.日记,
          聚焦行: 目标.聚焦行,
          聚焦进编辑: 目标.聚焦进编辑,
          打开文件: { 名 in
            路径.append(打开目标(日记: 日记(文件名: 名, 摘要: [])))
          })
      }

      // 这一页不要系统"顶部"导航栏 —— 设计里头部不放任何东西。
      // 注意：`.bottomBar`（底部那条）不受这行影响，它们是两码事。
      .toolbar(.hidden, for: .navigationBar)

      // 底部那条按钮。内容在 p1_底部按钮.swift 里定义。
      .toolbar {
        Bar(
          筛选: 筛选,
          onSearch: { isSearching = true },
          onNew: { 新建今天() },
          on筛选: { 筛选 = $0 }
        )
      }
      // 底栏按钮的白色在 p1_底部按钮.swift 的 BarButton 里各自 tint。
      // 不要在这里给整页 tint：环境色会漏到详情页的系统控件（滑动删除等）。
      // 从详情页回来时重读, 列表摘要才是刚写回的样子。
      .onAppear {
        if 出现过 { Task { await 重读() } } else { 出现过 = true }
      }
      // 筛选切换 = 进入/退出某状态的汇总, 这时才按当时的状态重新过滤。
      .onChange(of: 筛选, initial: true) { _, 新 in 重建汇总(新) }
      // 日记表重读 (从详情返回/前台切回) 后刷新汇总内容:
      // 已在汇总里的行保留 (状态可能已经变了), 内容/状态用新解析的。
      .onChange(of: 日记表) { _, _ in
        重建汇总(筛选, 保留: Set(汇总.flatMap { $0.项们.map(\.id) }))
      }
      .alert(
        出错?.标题 ?? "出错了",
        isPresented: Binding(
          get: { 出错 != nil },
          set: { if !$0 { 出错 = nil } })
      ) {
        Button("好", role: .cancel) {}
      } message: {
        Text(出错?.说明 ?? "")
      }
      .sheet(
        isPresented: $显示回收站,
        onDismiss: { Task { await 重读() } }
      ) {
        回收站V()
      }
    }
  }

  /// 今天有 .dog 就追加一条一级节点; 没有就建今天的文件。然后直接进详情编辑。
  private func 新建今天() {
    guard !新建中 else { return }
    新建中 = true
    Task {
      defer { 新建中 = false }
      do {
        let 结果 = try await 新建便签.今天()
        路径.append(
          打开目标(
            日记: 日记(
              文件名: 结果.文件名, 摘要: [], 全文: 结果.文本, 文件: 结果.文件),
            聚焦行: 结果.行))
      } catch let 错 as 新建便签.错误 {
        出错 = 提示(标题: "新建失败", 说明: 错.说明)
      } catch {
        出错 = 提示(标题: "新建失败", 说明: error.localizedDescription)
      }
    }
  }

  // MARK: - 回收站气泡

  /// 右上角的玻璃气泡, 只放图标不放文字。
  /// 44×44 是系统最小点击区; 图标用白色, 和底栏同色。
  private var 回收站气泡: some View {
    Button { 显示回收站 = true } label: {
      Image(systemName: "trash")
        .font(.system(size: 17, weight: .medium))
        .foregroundStyle(Theme.底部胶囊)
        .frame(width: 44, height: 44)
        .background(.ultraThinMaterial, in: Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
    }
    .buttonStyle(.plain)
    .accessibilityLabel("回收站")
    .padding(.top, Theme.间距.s8)
    .padding(.trailing, Theme.间距.s16)
  }

  // MARK: - 列表本体

  @ViewBuilder
  private var listContent: some View {
    if 筛选 != nil {
      汇总列表
    } else if !分块.isEmpty {
      日记列表
    } else if 日记表.isEmpty {
      空日记视图
    } else {
      空搜索视图
    }
  }

  /// 目录里有日记, 但搜索没命中: 不说"还没有日记"。
  private var 空搜索视图: some View {
    ContentUnavailableView(
      "没有匹配",
      systemImage: "line.3.horizontal.decrease.circle",
      description: Text("换个词，或取消搜索"))
  }

  // MARK: - 日记列表 (没选状态时)

  private var 日记列表: some View {
    // 分块 + 吸顶标题 + 行间发丝线 + 整块圆角, 都是 List(.insetGrouped) 自带的行为,
    // 不用自己拼 ScrollView。
    List {
      ForEach(分块) { 块 in
        Section {
          ForEach(块.日记们) { d in
            NavigationLink(value: 打开目标(日记: d)) {
              单行V(日记: d)
            }
            // 列表页删除整篇 .dog: 左滑出按钮, 再确认一次 (文件不可逆)。
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
              Button(role: .destructive) {
                待删 = d
              } label: {
                Label("删除", systemImage: "trash")
              }
            }
            // 行底色、行内边距、行高、分隔线、行尾箭头全用系统默认（对齐备忘录）。
            // 以前是自己接手势、自己 .listRowInsets + 单行里的 13/14 + 自定义行底色。
          }
        } header: {
          if 块.显示标题 {
            Text(块.标题)
              .font(.footnote.weight(.semibold))
              .foregroundStyle(Theme.secondaryText)
              .textCase(nil)
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .listSectionSpacing(.compact)  // 系统给紧凑档, 不自己编数值
    .alert(
      "删除这篇日记？",
      isPresented: Binding(
        get: { 待删 != nil },
        set: { if !$0 { 待删 = nil } }),
      presenting: 待删
    ) { d in
      Button("删除", role: .destructive) { 删除(d) }
      Button("取消", role: .cancel) { 待删 = nil }
    } message: { d in
      Text("\(日记名f.缩写(d.文件名)) 会移到回收站。")
    }
  }

  // MARK: - 状态汇总 (选了状态时)

  /// 跨文件按条聚合, 按来源文件分块。
  /// 点左边 checkbox 打钩 (完成 ⇄ 待办), 行留在原地并换成新状态图标;
  /// 点行回原文定位, 不进编辑。退出筛选后下次进来才按状态重新过滤。
  @ViewBuilder
  private var 汇总列表: some View {
    if 显示块们.isEmpty {
      ContentUnavailableView(
        搜索中 ? "没有匹配" : "没有\(筛选?.rawValue ?? "")",
        systemImage: "checklist",
        description: Text(搜索中 ? "换个词，或取消搜索" : "这个状态的条目会出现在这里"))
    } else {
      List {
        ForEach(显示块们) { 块 in
          Section {
            ForEach(块.项们) { 项 in
              if let 日记 = 日记表[项.文件名] {
                HStack(alignment: .top, spacing: Theme.间距.s4) {
                  Button {
                    切状态(项)
                  } label: {
                    Image(项.状态.图标名, bundle: CatAssets.bundle)
                      .resizable()
                      .frame(
                        width: Theme.待办图标边长, height: Theme.待办图标边长
                      )
                      .padding(.top, 1)
                      .frame(width: 44, height: 44, alignment: .top)
                  }
                  .buttonStyle(.plain)
                  .accessibilityLabel(项.状态 == .完成 ? "取消完成" : "标记完成")
                  .accessibilityHint("改源文件的状态")
                  .accessibilityIdentifier("汇总勾选-\(项.id)")

                  NavigationLink(
                    value: 打开目标(日记: 日记, 聚焦行: 项.源行, 聚焦进编辑: false)
                  ) {
                    汇总行V(项: 项)
                  }
                }
              }
            }
          } header: {
            Text(块.标题)
              .font(.footnote.weight(.semibold))
              .foregroundStyle(Theme.secondaryText)
              .textCase(nil)
          }
        }
      }
      .listStyle(.insetGrouped)
      .listSectionSpacing(.compact)
    }
  }

  /// 汇总只按搜索词再滤一层; 不改状态视图本身。
  private var 显示块们: [待办汇总.块] {
    guard 搜索中 else { return 汇总 }
    return 汇总.compactMap { 块 in
      let 项们 = 块.项们.filter { 项 in
        项.正文.localizedCaseInsensitiveContains(searchText)
          || (项.父?.localizedCaseInsensitiveContains(searchText) ?? false)
          || 项.子.contains { $0.localizedCaseInsensitiveContains(searchText) }
      }
      return 项们.isEmpty ? nil : 待办汇总.块(文件名: 块.文件名, 标题: 块.标题, 项们: 项们)
    }
  }

  private func 重建汇总(_ 新: 待办状态?, 保留: Set<String> = []) {
    guard let 新 else {
      if !汇总.isEmpty { 汇总 = [] }
      return
    }
    汇总 = 待办汇总.构建(日记们: 按日期排, 目标状态: 新, 保留: 保留)
  }

  /// 汇总行的 checkbox: 当前是完成就退回待办, 否则标完成。
  /// 写完只改这一行的状态和原文, 不重建汇总 —— 行留在原地, 可以继续点。
  private func 切状态(_ 项: 待办汇总.项) {
    guard !写回中.contains(项.id),
      let 日记 = 日记表[项.文件名], let 全文 = 日记.全文, let 文件 = 日记.文件
    else { return }
    let 目标: 待办状态 = 项.状态 == .完成 ? .待办 : .完成
    // ponytail: 用列表快照写; 要防 Mac 同时改, 再加 mtime/内容校验
    guard let 新内容 = dog写回.设待办内容(项.原文, 目标: 目标),
      新内容 != 项.原文,
      let 新文本 = dog写回.改内容(全文, 行: 项.源行, 新内容: 新内容)
    else { return }

    写回中.insert(项.id)
    Task {
      defer { 写回中.remove(项.id) }
      do {
        try dog写回.写(新文本, 到: 文件)
        // 先原地换图标/原文; 重读后的重建会再用新解析覆盖一遍。
        for b in 汇总.indices {
          if let i = 汇总[b].项们.firstIndex(where: { $0.id == 项.id }) {
            汇总[b].项们[i].状态 = 目标
            汇总[b].项们[i].原文 = 新内容
            break
          }
        }
        await 重读()
      } catch {
        出错 = 提示(标题: "改状态失败", 说明: error.localizedDescription)
      }
    }
  }

  private func 删除(_ d: 日记) {
    待删 = nil
    Task {
      do {
        try await 日记删除.删(名: d.文件名)
        await 重读()
      } catch let 错 as 日记删除.错误 {
        出错 = 提示(标题: "删除失败", 说明: 错.说明)
      } catch {
        出错 = 提示(标题: "删除失败", 说明: error.localizedDescription)
      }
    }
  }

  /// 目录在, 但一篇都没有: 不自动写 iCloud, 给个内置样例和 + 提示。
  private var 空日记视图: some View {
    VStack(spacing: Theme.间距.s24) {
      Text("还没有日记")
        .font(.title3.weight(.semibold))
        .foregroundStyle(Theme.primaryText)

      VStack(alignment: .leading, spacing: Theme.间距.s8) {
        Text("样例")
          .font(.caption)
          .foregroundStyle(Theme.secondaryText)
        单行V(
          日记: 日记(
            文件名: "今天",
            摘要: ["10:12 买菜", "11:22 洗衣服", "20:00 散步"]))
          .padding(.horizontal, Theme.间距.s16)
          .padding(.vertical, Theme.间距.s12)
          .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
              .fill(Color(uiColor: .secondarySystemBackground)))
      }
      .allowsHitTesting(false)

      Text("点底部的 + 建今天的第一条便签")
        .font(.footnote)
        .foregroundStyle(Theme.secondaryText)
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, Theme.间距.s24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

}

// ────────────────────────────────────────────────────────────────────────────
// 【分块列表用的小东西】
// ────────────────────────────────────────────────────────────────────────────

private struct 打开目标: Hashable {
  let 日记: 日记
  var 聚焦行: Int? = nil
  /// 汇总跳转 = false: 只滚到并高亮那一行, 不进编辑态。
  var 聚焦进编辑: Bool = true
}

private struct 提示 {
  let 标题: String
  let 说明: String
}

private struct 列表块: Identifiable {
  let 标题: String
  let 日记们: [日记]
  let 显示标题: Bool

  var id: String { 标题 }
}

private struct 分块键: Hashable {
  let 排序: Int
  let 标题: String
  let 显示标题: Bool
}

// ────────────────────────────────────────────────────────────────────────────
// 【iOS 版本差异的一个例子】—— 为什么这里要包一层
// ────────────────────────────────────────────────────────────────────────────
// `.searchToolbarBehavior` 是 iOS 26 才加的 API。我们的最低支持版本是 iOS 17，
// 所以在老系统上不能直接调用它，得用 `if #available` 判断。
//
// `ViewModifier` 就是"一段可复用的修饰"：写一次，以后想给别的视图加同样的行为
// 就 `.modifier(MinimizedSearchField())`。这里包它纯粹是为了能塞进版本判断
// （`if #available` 不能直接写在修饰符链中间）。
// ────────────────────────────────────────────────────────────────────────────
private struct MinimizedSearchField: ViewModifier {

  func body(content: Content) -> some View {
    if #available(iOS 26.0, *) {
      // minimize = 不用的时候把搜索框收成一个小按钮
      content.searchToolbarBehavior(.minimize)
    } else {
      content  // iOS 17~25 没这个 API，原样返回
    }
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 【#Preview 是干嘛的】—— 下面这段不是 app 会跑的代码
// ────────────────────────────────────────────────────────────────────────────
// 它声明"这一坨是给预览用的"，作用只有一个：
//   让编辑器和预览工具（Xcode 画布、axe 之类）能单独画出这一屏，不用跑整个 app。
//
// 写不写都不影响 app 正常运行 —— 它纯粹是"想单独看这一屏长什么样"时省事用的。
// 习惯上每个界面文件末尾都配一个。
// ────────────────────────────────────────────────────────────────────────────
#Preview {
  列表v(日记表: 日记表)
    .preferredColorScheme(.dark)  // app 根部设了深色, 预览单独跑要自己加
}
