// ============================================================================
// 【日记详情页】—— 两种树样式 + 文字同丛色
// ============================================================================
// 骨架: 系统 List —— 行高/行距/分隔线/键盘行为全默认。
//   脑图(左轴): 一级从左轴起排, 儿子右下缩进; 横线用 List 自带的分隔线
//   列表: 圆点数量 = 层级, 一级一个大点, 同丛一色
// 交互: 双击已取消, 进编辑态走右上角[编辑] (见 设计/展示态脑图操作.dog)
// 数据: 按文件名从 iCloud 目录现读同名 .dog, 由 f3解析dog 解析成树。
// ============================================================================

import SwiftUI

struct 脑图V: View {

  /// 点的是哪一篇 —— 标题用文件名, 正文按同名 .dog 从磁盘现读
  let 日记: 日记

  // ── 状态 ──
  @State private var 树: [脑图节点] = []
  @State private var 折叠中: Set<String> = []
  @State private var 加载: 载入状态 = .加载中
  @State private var 样式: 树样式 = .左轴
  @State private var 文字同色 = true
  @State private var 编辑中 = false
  @State private var 待聚焦: String?
  /// 进编辑态时各节点的正文: 提交时如果被清空, 用它还原
  @State private var 编辑快照: [String: String] = [:]
  @FocusState private var 焦点: String?
  @Environment(\.displayScale) private var 显示倍率
  @Environment(\.defaultMinListRowHeight) private var 默认行高

  private enum 载入状态: Equatable {
    case 加载中
    case 失败(String)
    case 完成
  }

  var body: some View {
    ZStack {
      Theme.background.ignoresSafeArea()

      switch 加载 {
      case .加载中:
        ProgressView()
          .tint(Theme.accent)

      case .失败(let 说明):
        ContentUnavailableView(
          "读不到日记",
          systemImage: "exclamationmark.triangle",
          description: Text(说明))

      case .完成:
        列表骨架
      }
    }
    // 编辑时收起控制条, 把屏幕让给键盘和正文
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if !编辑中, 加载 == .完成 { 控制条 }
    }
    .navigationTitle(日记名f.缩写(日记.文件名))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button(编辑中 ? "完成" : "编辑") {
          if 编辑中 { 完成编辑() } else { 开始编辑() }
        }
      }
    }
    // 列表页的系统底栏别跟到详情页来 (否则会多出一组 ···)
    //.toolbar(.hidden, for: .bottomBar)
    .tint(Theme.accent)
    .task { await 装载() }
  }

  // MARK: - 展平: 折叠状态 + 层级 + 丛色

  /// 当前要显示的行(先序遍历, 折叠的后代不出现)。
  /// 两种样式吃同一份, 所以切换样式时折叠状态不会丢。
  private var 行们: [行项] {
    var 结果: [行项] = []
    let 色板 = Theme.脑图.色板
    for (序, 节点) in 树.enumerated() {
      展开(节点, 层: 0, 色: 色板[序 % 色板.count], 出: &结果)
    }
    填竖线层(&结果)
    return 结果
  }

  private func 展开(_ 节点: 脑图节点, 层: Int, 色: Color, 出: inout [行项]) {
    出.append(行项(节点: 节点, 层: 层, 色: 色))
    guard !折叠中.contains(节点.id) else { return }
    for 子 in 节点.子 {
      展开(子, 层: 层 + 1, 色: 色, 出: &出)
    }
  }

  /// 算每一行要画的祖先主干。缩进栈找爹；主干画到爹的最后一个儿子为止。
  private func 填竖线层(_ 行们: inout [行项]) {
    let 层们 = 行们.map(\.层)
    var 子们: [Int: [Int]] = [:]
    var 父们 = Array<Int?>(repeating: nil, count: 行们.count)
    var 栈: [Int] = []
    for (序, 层) in 层们.enumerated() {
      while let 上 = 栈.last, 层们[上] >= 层 {
        栈.removeLast()
      }
      if let 父 = 栈.last {
        子们[父, default: []].append(序)
        父们[序] = 父
      }
      栈.append(序)
    }

    var 末子: [Int: Int] = [:]
    for (父, 儿们) in 子们 {
      if let 最后 = 儿们.last { 末子[父] = 最后 }
    }

    for 序 in 行们.indices {
      var 层集: [Int] = []
      var 父 = 父们[序]
      while let 现父 = 父 {
        if let 最后 = 末子[现父], 序 <= 最后 {
          层集.append(层们[现父])
        }
        父 = 父们[现父]
      }
      行们[序].竖线层 = 层集
      if let 父 = 父们[序] {
        行们[序].是否末子 = 末子[父] == 序
      }
    }
  }

  // MARK: - 列表骨架

  /// 骨架就是系统 List：行高、行距、分隔线、滚动、键盘避让全交给它。
  /// 脑图/列表只是同一份 行们 的两种行样式。
  /// 这一版（A 步）先不画线：横向用 List 自带的分隔线；
  /// 左侧起点和竖向连线留到 C 步再加。
  private var 列表骨架: some View {
    List {
      ForEach(行们) { 行 in
        Group {
          if 样式 == .左轴 {
            轴行(行)
          } else {
            列表行(行)
          }
        }
        // 左右沿用系统默认 16；上下清 0, 让行内容自己撑满默认行高,
        // 竖线才能从行顶连到行底的分隔线。
        .listRowInsets(
          EdgeInsets(
            top: 0, leading: Theme.间距.s16, bottom: 0, trailing: Theme.间距.s16)
        )
      }
    }
    .listStyle(.insetGrouped)  // 和列表页同一套系统样式, 不自己铺底色
  }

  // MARK: - 方案 1: 左轴树

  /// 左轴样式：缩进 + 竖向主干；横向底线直接用 List 自带的分隔线。
  private func 轴行(_ 行: 行项) -> some View {
    内容(行)
      .padding(.leading, Theme.间距.s24 + CGFloat(行.层) * Theme.间距.s24)  // 每层右移 24
      // 行内容撑满系统默认行高, 竖线才能从行顶连到行底的分隔线
      .frame(maxWidth: .infinity, minHeight: 默认行高, alignment: .leading)
      // 分隔线的左起点对齐到本行的轴/主干；右边保持整行
      .alignmentGuide(.listRowSeparatorLeading) { _ in 行.分隔线起点 }
      // 竖向主干：每行只画经过自己的祖先主干，画到行底；横向交给分隔线
      .overlay { 竖线(行) }
      // 折叠热区: 行首 22pt 宽的隐形竖条, 一级正好盖住缩进符号的位置
      .overlay(alignment: .leading) {
        if 行.节点.有子 {
          Color.clear
            .frame(width: 22)
            .contentShape(Rectangle())
            .offset(x: CGFloat(行.层) * Theme.间距.s24)
            .onTapGesture { 切换折叠(行.节点) }
        }
      }
  }

  /// 这一行要画的竖向主干（祖先层）。线只到行底，和 List 的分隔线相接；
  /// 直接父那一根在行底拐一个圆角，横向交给系统的分隔线。
  private func 竖线(_ 行: 行项) -> some View {
    Canvas { 画布, 尺寸 in
      let 线宽 = Theme.脑图.线宽像素 / 显示倍率
      let 色 = Color(uiColor: .separator)
      let 圆角 = Theme.脑图.折角
      let 高 = 尺寸.height

      for 层 in 行.竖线层 {
        let x = Theme.间距.s24 + CGFloat(层) * Theme.间距.s24 + Theme.脑图.主干偏移
        let 是直接父 = 层 == 行.层 - 1

        var 线 = Path()
        线.move(to: CGPoint(x: x, y: 0))
        线.addLine(to: CGPoint(x: x, y: 是直接父 && 行.是否末子 ? 高 - 圆角 : 高))
        画布.stroke(线, with: .color(色), lineWidth: 线宽)

        if 是直接父 {
          var 拐 = Path()
          拐.move(to: CGPoint(x: x, y: 高 - 圆角))
          拐.addQuadCurve(
            to: CGPoint(x: x + 圆角, y: 高),
            control: CGPoint(x: x, y: 高))
          画布.stroke(拐, with: .color(色), lineWidth: 线宽)
        }
      }
    }
    .allowsHitTesting(false)
  }

  // MARK: - 方案 2: 列表 + 圆点阶梯

  private func 列表行(_ 行: 行项) -> some View {
    HStack(alignment: .top, spacing: Theme.间距.s8) {
      标记区(行)
      内容(行)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func 标记区(_ 行: 行项) -> some View {
    let 点径: [CGFloat] = [11, 8.5, 7, 6, 5]
    let 径 = 点径[min(行.层, 点径.count - 1)]
    return HStack(spacing: Theme.间距.s4) {
      ForEach(0...行.层, id: \.self) { _ in
        Circle().fill(行.色).frame(width: 径, height: 径)
      }
    }
    .frame(height: 行.层 == 0 ? 26 : 22)  // 圆点跟着第一行文字的高度走
    .contentShape(Rectangle())
    .onTapGesture { 切换折叠(行.节点) }
  }

  // MARK: - 两种样式共用的一行

  @ViewBuilder
  private func 内容(_ 行: 行项) -> some View {
    if 编辑中 {
      编辑内容(行)
    } else {
      显示内容(行)
    }
  }

  private func 显示内容(_ 行: 行项) -> some View {
    let 顶层 = 行.层 == 0
    let 正 = Text(行.节点.正文)
      .font(顶层 ? .headline : .body)  // 17pt: 顶层加粗, 正文常规
      .foregroundStyle(正文颜色(行))

    return HStack(alignment: .firstTextBaseline, spacing: 0) {
      // 时间只做前缀, 和正文拼成同一段文字 —— 折行才会从内容左边对齐
      // 不额外加 lineSpacing: 用系统字体的默认行高, 和备忘录正文一致。
      if let 时间 = 行.节点.时间 {
        Text(时间 + "  ")
          .font(.footnote)  // 13pt
          .monospacedDigit()
          .foregroundStyle(时间颜色(行)) + 正
      } else {
        正
      }
      if let 图标 = 行.节点.图标 {
        // 一行可以有多个图标词 (盘上空格隔开), 各画一个小胶囊
        ForEach(Array(图标.split(separator: " ").enumerated()), id: \.offset) { _, 词 in
          图标徽(String(词), 色: 行.色)
        }
      }
      if 行.节点.有子, 折叠中.contains(行.id) {
        折叠徽(行)
      }
    }
  }

  private func 编辑内容(_ 行: 行项) -> some View {
    let 顶层 = 行.层 == 0
    return HStack(alignment: .firstTextBaseline, spacing: 0) {
      if let 时间 = 行.节点.时间 {
        Text(时间 + "  ")
          .font(.footnote)  // 13pt
          .monospacedDigit()
          .foregroundStyle(时间颜色(行))
      }
      TextField("", text: 正文绑定(行.id), axis: .vertical)
        .textFieldStyle(.plain)
        .font(顶层 ? .headline : .body)  // 和显示态一致
        .foregroundStyle(正文颜色(行))
        .focused($焦点, equals: 行.id)
        .onSubmit { 焦点 = nil }
        .onAppear {
          guard 待聚焦 == 行.id else { return }
          待聚焦 = nil
          DispatchQueue.main.async { 焦点 = 行.id }
        }
      // 编辑时 TextField 会吃掉整行宽度, 徽章贴不到文字尾巴上, 先不显示
    }
  }

  private func 图标徽(_ 文本: String, 色: Color) -> some View {
    let (背景, 字色) = 图标配色(色)
    return Text(文本)
      .font(.caption2.weight(.semibold))
      .tracking(0.5)
      .foregroundStyle(字色)
      .padding(.horizontal, 5)
      .padding(.vertical, 1.5)
      .background(RoundedRectangle(cornerRadius: 4.5).fill(背景))
      .padding(.leading, 6)
      .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
  }

  private func 折叠徽(_ 行: 行项) -> some View {
    Button { 切换折叠(行.节点) } label: {
      Text("+\(行.节点.后代数)")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(行.色)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule().fill(行.色.opacity(0.14)))
    }
    .buttonStyle(.plain)
    .padding(.leading, 6)
    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
  }

  // ── 颜色: 上色开关只换文字/时间/图标, 不换圆点和线 ──
  private func 正文颜色(_ 行: 行项) -> Color {
    if 文字同色 { return 行.色 }
    return 行.层 == 0 ? Theme.primaryText : Theme.脑图.正文灰白
  }

  private func 时间颜色(_ 行: 行项) -> Color {
    文字同色 ? 行.色.混(Theme.脑图.时间灰, 0.45) : Theme.脑图.时间灰
  }

  private func 图标配色(_ 色: Color) -> (背景: Color, 字色: Color) {
    文字同色
      ? (色.opacity(0.12), 色.混(.white, 0.22))
      : (Color.white.opacity(0.08), Theme.脑图.图标灰)
  }

  // MARK: - 折叠 / 编辑

  private func 切换折叠(_ 节点: 脑图节点) {
    guard 节点.有子 else { return }
    if 折叠中.contains(节点.id) {
      折叠中.remove(节点.id)
    } else {
      折叠中.insert(节点.id)
    }
    if 待聚焦 == 节点.id { 待聚焦 = nil }
  }

  private func 开始编辑(_ 节点id: String? = nil) {
    if 编辑快照.isEmpty {
      编辑快照 = 全部正文(树)
    }
    待聚焦 = 节点id
    编辑中 = true
  }

  private func 完成编辑() {
    焦点 = nil
    整理正文(&树)
    待聚焦 = nil
    编辑中 = false
    编辑快照 = [:]
  }

  /// 落盘前的那点整理搬到提交时: 去首尾空白; 清空了的还原成编辑前
  private func 整理正文(_ 列表: inout [脑图节点]) {
    for i in 列表.indices {
      let 新 = 列表[i].正文.trimmingCharacters(in: .whitespacesAndNewlines)
      if 新.isEmpty {
        列表[i].正文 = 编辑快照[列表[i].id] ?? 列表[i].正文
      } else {
        列表[i].正文 = 新
      }
      整理正文(&列表[i].子)
    }
  }

  private func 全部正文(_ 列表: [脑图节点]) -> [String: String] {
    var 结果: [String: String] = [:]
    func 收(_ 列: [脑图节点]) {
      for 节点 in 列 {
        结果[节点.id] = 节点.正文
        收(节点.子)
      }
    }
    收(列表)
    return 结果
  }

  private func 正文绑定(_ id: String) -> Binding<String> {
    Binding(
      get: { 取正文(id, 在: 树) ?? "" },
      set: { 新 in 设正文(id, 新, 在: &树) })
  }

  private func 取正文(_ id: String, 在 列表: [脑图节点]) -> String? {
    for 节点 in 列表 {
      if 节点.id == id { return 节点.正文 }
      if let 找 = 取正文(id, 在: 节点.子) { return 找 }
    }
    return nil
  }

  private func 设正文(_ id: String, _ 新: String, 在 列表: inout [脑图节点]) {
    for i in 列表.indices {
      if 列表[i].id == id {
        列表[i].正文 = 新
        return
      }
      设正文(id, 新, 在: &列表[i].子)
    }
  }

  private func 全部收起() {
    var 集: Set<String> = []
    func 收(_ 列: [脑图节点]) {
      for 节点 in 列 where 节点.有子 {
        集.insert(节点.id)
        收(节点.子)
      }
    }
    收(树)
    折叠中 = 集
  }

  // MARK: - 从磁盘装载

  /// 目录探测和读文件都可能等 iCloud, 整体扔到后台线程 (和 根V 同一套路).
  private func 装载() async {
    let 名 = 日记.文件名
    let 结果 = await Task.detached(priority: .userInitiated) {
      () -> (值: dog解析.结果?, 错: String?) in
      guard let 目录 = 日记读取.目录() else {
        return (nil, "找不到 iCloud 日记目录。\n真机要先登录 iCloud 并打开 iCloud Drive。")
      }
      let 文件 = 目录.appendingPathComponent(名 + ".dog")
      guard let 文本 = try? String(contentsOf: 文件, encoding: .utf8) else {
        return (nil, "读不到 \(文件.lastPathComponent)。\n可能还没从 iCloud 下载下来。")
      }
      return (dog解析.解析(文本), nil)
    }.value

    if let 值 = 结果.值 {
      应用(值)
      加载 = .完成
    } else {
      加载 = .失败(结果.错 ?? "未知错误")
    }
  }

  /// 把解析结果铺到界面上
  private func 应用(_ 值: dog解析.结果) {
    焦点 = nil
    树 = 值.树
    折叠中 = 值.折叠
    待聚焦 = nil
    编辑中 = false
    编辑快照 = [:]
  }

  // MARK: - 底部控制条

  private var 控制条: some View {
    HStack(spacing: Theme.间距.s8) {
      styleSwitch

      Button {
        文字同色.toggle()
      } label: {
        小胶囊("上色", 选中: 文字同色)
      }
      .buttonStyle(.plain)

      Button {
        全部收起()
      } label: {
        小胶囊("收起", 选中: false)
      }
      .buttonStyle(.plain)

      Button {
        折叠中 = []
      } label: {
        小胶囊("展开", 选中: false)
      }
      .buttonStyle(.plain)
    }
    .padding(Theme.间距.s4)
    .background(Capsule().fill(Theme.barBackground))
    .padding(.horizontal, Theme.间距.s16)  // 和正文的左右边距对齐
    .padding(.bottom, Theme.间距.s8)
  }

  private var styleSwitch: some View {
    HStack(spacing: Theme.间距.s4) {
      ForEach(树样式.allCases) { 项 in
        Button {
          样式 = 项
        } label: {
          小胶囊(项.名称, 选中: 样式 == 项)
        }
        .buttonStyle(.plain)
      }
    }
  }

  private func 小胶囊(_ 名称: String, 选中: Bool) -> some View {
    Text(名称)
      .font(.footnote.weight(.medium))
      .foregroundStyle(选中 ? Theme.accent : Color.white.opacity(0.55))
      .padding(.horizontal, Theme.间距.s12)
      .frame(minHeight: 28)  // 最小 28, 大字号时跟着文字长高, 不剪字
      .background(Capsule().fill(选中 ? Theme.accent.opacity(0.15) : .clear))
  }
}

// MARK: - 两种样式共用的行数据

private enum 树样式: CaseIterable, Identifiable {
  case 左轴
  case 列表

  var id: Self { self }
  var 名称: String { self == .左轴 ? "脑图" : "列表" }
}

private struct 行项: Identifiable {
  let 节点: 脑图节点
  let 层: Int
  let 色: Color
  /// 这一行要画的祖先主干层级（0 起，不含本行）
  var 竖线层: [Int] = []
  /// 是不是爹的最后一个儿子（决定主干在行底收口还是继续往下）
  var 是否末子 = false

  var id: String { 节点.id }

  /// 父主干（也是本行竖线）的 x
  var 主干x: CGFloat {
    Theme.间距.s24 + CGFloat(层) * Theme.间距.s24 - Theme.脑图.主干偏移
  }

  /// 本行分隔线的左起点：一级从轴开始；其余让出圆角，接在主干拐弯后面
  var 分隔线起点: CGFloat {
    层 == 0 ? Theme.脑图.轴x : 主干x + Theme.脑图.折角
  }
}

// MARK: - 配色

// 色板和各档灰都在 Theme.脑图 里 (改颜色只改 Theme.swift)。
// SwiftUI 没有现成的两色混合, 同色模式下时间/图标要按比例调。
private extension Color {
  /// t = 0 是自己, t = 1 是另一个
  func 混(_ 另: Color, _ t: Double) -> Color {
    let 甲 = UIColor(self).分量
    let 乙 = UIColor(另).分量
    return Color(
      red: 甲.r + (乙.r - 甲.r) * t,
      green: 甲.g + (乙.g - 甲.g) * t,
      blue: 甲.b + (乙.b - 甲.b) * t)
  }
}

private extension UIColor {
  var 分量: (r: Double, g: Double, b: Double) {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    getRed(&r, green: &g, blue: &b, alpha: &a)
    return (Double(r), Double(g), Double(b))
  }
}

// 这一页的 #Preview 去掉了: 内容现在要从 iCloud 目录读, 预览里没有那份文件.
// 想看布局跑真机/模拟器 (模拟器会走 日记读取 的宿主机目录回退).
