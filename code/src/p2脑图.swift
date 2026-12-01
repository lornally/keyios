// ============================================================================
// 【日记详情页】—— 两种树样式 + 文字同丛色
// ============================================================================
// 骨架: 系统 List —— 行高/行距/分隔线/键盘行为全默认。
//   脑图(左轴): 一级从左轴起排, 儿子右下缩进; 横线用 List 自带的分隔线
//   列表: 圆点数量 = 层级, 一级一个大点, 同丛一色
// 交互: 双击已取消, 进编辑态走右上角[编辑] (见 设计/M1展示态脑图操作.dog)
// 数据: 按文件名从 iCloud 目录现读同名 .dog, 由 f3解析dog 解析成树。
// ============================================================================

import Observation
import SwiftUI
import UniformTypeIdentifiers

struct 脑图V: View {

  /// 点的是哪一篇 —— 标题用文件名, 正文按同名 .dog 从磁盘现读
  let 日记: 日记

  // ── 状态 ──
  @State private var 树: [脑图节点] = []
  @State private var 折叠中: Set<String> = []
  @State private var 加载: 载入状态 = .加载中
  @State private var 样式: 树样式 = .左轴
  @State private var 文字同色 = true
  @State private var 编辑行id: String?
  private var 编辑中: Bool { 编辑行id != nil }
  @State private var 待聚焦: String?
  /// 进编辑态时各节点的正文: 提交时如果被清空, 用它还原
  @State private var 编辑快照: [String: String] = [:]
  @FocusState private var 焦点: String?
  @Environment(\.displayScale) private var 显示倍率
  @Environment(\.defaultMinListRowHeight) private var 默认行高

  // ── 拖动 ──
  private let 短滑阈值: CGFloat = 30
  private let 删除阈值: CGFloat = 120

  /// 拖动状态用引用类型: onDrag 写、DropDelegate 读, 不依赖两次刷新之间的同步。
  @State private var 拖动态 = 拖动状态()

  /// 只认本 app 自己拖出来的节点
  private var 节点类型: UTType { UTType(exportedAs: "cn.isuyu.keyios.node") }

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

      // 系统拖起后, 在 List 外面铺一层 drop 目标。
      // List 行会吞 drop; 顶层 overlay 不在 List 层级里, 有机会收到。
      if 拖动态.拖动中 {
        GeometryReader { geo in
          Color.clear
            .contentShape(Rectangle())
            .onDrop(
              of: [节点类型],
              delegate: 列表拖放(
                位置: { 本地 in
                  let 原点 = geo.frame(in: .global).origin
                  return 拖放位置(
                    在: CGPoint(x: 本地.x + 原点.x, y: 本地.y + 原点.y))
                },
                提示: { self.拖动态.提示 = $0 },
                清提示: {
                  self.拖动态.提示 = nil
                  // 取消拖动/拖出屏幕时兜底收起 overlay
                  DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if self.拖动态.提示 == nil { self.拖动态.拖动中 = false }
                  }
                },
                放到: { self.放到(到: $0) }
              )
            )
        }
      }
    }
    // 编辑时用键盘上方的一整行快捷栏; 平时是底部控制条
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if 编辑行id != nil {
        键盘快捷栏
      } else if 加载 == .完成 {
        控制条
      }
    }
    .navigationTitle(日记名f.缩写(日记.文件名))
    .navigationBarTitleDisplayMode(.inline)
    // 列表页的系统底栏别跟到详情页来 (否则会多出一组 ···)
    //.toolbar(.hidden, for: .bottomBar)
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
    let 所有行 = 行们
    return List {
      ForEach(Array(所有行.enumerated()), id: \.element.id) { 序, 行 in
        Group {
          if 编辑中 {
            行体(行)
          } else {
            // 手势交给系统 .onDrag, 快速滑动就是滚动, 只有系统判断为拖动才起拖
            行体(行)
              .onDrag {
                self.拖动态.id = 行.id
                self.拖动态.拖动中 = true
                return 拖放提供者(行.id)
              }
              .simultaneousGesture(横滑手势(行))
          }
        }
        // 左右沿用系统默认 16；上下清 0, 让行内容自己撑满默认行高,
        // 竖线才能从行顶连到行底的分隔线。
        .listRowInsets(
          EdgeInsets(
            top: 0, leading: Theme.间距.s16, bottom: 0, trailing: Theme.间距.s16)
        )
        .offset(x: 拖动态.横滑id == 行.id ? 拖动态.横滑位移 : 0)
        // 记每行在屏幕上的框, drop 落在哪一行/哪条缝自己算
        .background {
          GeometryReader { geo in
            Color.clear.preference(
              key: 行框键.self,
              value: [
                行.id: 行框(框: geo.frame(in: .global), 偏移: 拖动态.滚动偏移)
              ])
          }
        }
        // 缝隙: 把那一行的分隔线点亮加粗; 行中央: 整行加重
        .overlay(alignment: .top) {
          if 拖动态.提示 == .前(行.id) {
            插入线(起点: 序 > 0 ? 所有行[序 - 1].分隔线起点 : 行.分隔线起点)
          }
        }
        .overlay(alignment: .bottom) {
          if 拖动态.提示 == .后(行.id) {
            插入线(起点: 行.分隔线起点)
          }
        }
        .background {
          if 拖动态.提示 == .儿子(行.id) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .fill(Color(uiColor: .secondarySystemFill))
          }
        }
        .background {
          if 拖动态.横滑id == 行.id, 拖动态.横滑位移 < -删除阈值 {
            Color.red.opacity(0.18)
          }
        }
      }
    }
    .listStyle(.insetGrouped)  // 和列表页同一套系统样式, 不自己铺底色
    .modifier(滚动监听 { self.拖动态.滚动偏移 = $0 })
    .onPreferenceChange(行框键.self) {
      拖动态.行框们 = $0
    }
  }

  @ViewBuilder
  private func 行体(_ 行: 行项) -> some View {
    if 样式 == .左轴 {
      轴行(行)
    } else {
      列表行(行)
    }
  }

  // MARK: - 方案 1: 左轴树

  /// 左轴样式：缩进 + 竖向主干；横向底线直接用 List 自带的分隔线。
  private func 轴行(_ 行: 行项) -> some View {
    内容(行)
      .padding(.leading, Theme.间距.s24 * 2 + CGFloat(行.层) * Theme.间距.s24)  // 折叠列 + 缩进
      // 行内容撑满系统默认行高, 竖线才能从行顶连到行底的分隔线
      .frame(maxWidth: .infinity, minHeight: 默认行高, alignment: .leading)
      // 分隔线的左起点对齐到本行的轴/主干；右边保持整行
      .alignmentGuide(.listRowSeparatorLeading) { _ in 行.分隔线起点 }
      // 竖向主干：每行只画经过自己的祖先主干，画到行底；横向交给分隔线
      .overlay { 竖线(行) }
      // 最左一列: 空白折叠气泡; 不能折叠的行留同宽空位
      .overlay(alignment: .leading) {
        折叠列(行)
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
        let x =
          Theme.间距.s24 * 2 + CGFloat(层) * Theme.间距.s24 + Theme.脑图.主干偏移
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

  /// 拖到行上/下缝隙时，把那条分隔线点亮加粗
  private func 插入线(起点: CGFloat) -> some View {
    Capsule()
      .fill(Theme.accent)
      .frame(height: 3)
      .padding(.leading, 起点)
      .shadow(color: Theme.accent.opacity(0.55), radius: 3)
  }

  /// 全局坐标落在哪一行/哪条缝；非法或没有目标返回 nil
  private func 拖放位置(在 全局: CGPoint) -> 拖放位置? {
    guard 拖动态.id != nil else { return nil }
    let 框们 = 拖动态.行框们
    guard !框们.isEmpty else { return nil }
    let 当前偏移 = 拖动态.滚动偏移

    // 行框是"测量时全局框 + 当时滚动偏移"; 滚动后按差值还原当前位置
    func 当前框(_ 项: 行框) -> CGRect {
      项.框.offsetBy(dx: 0, dy: -(当前偏移 - 项.偏移))
    }

    var 命中 = 框们.first {
      let 框 = 当前框($0.value)
      return 全局.y >= 框.minY && 全局.y <= 框.maxY
    }
    if 命中 == nil {
      命中 = 框们.min {
        abs(当前框($0.value).midY - 全局.y) < abs(当前框($1.value).midY - 全局.y)
      }
    }
    guard let 命中 else { return nil }

    let 框 = 当前框(命中.value)
    let 比例 = (全局.y - 框.minY) / max(框.height, 1)
    let 位: 拖放位置 =
      比例 < 0.25 ? .前(命中.key) : (比例 > 0.75 ? .后(命中.key) : .儿子(命中.key))
    return 能放(到: 位) ? 位 : nil
  }

  // MARK: - 方案 2: 列表 + 圆点阶梯

  private func 列表行(_ 行: 行项) -> some View {
    HStack(alignment: .top, spacing: Theme.间距.s8) {
      折叠列(行)
      标记区(行)
      内容(行)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// 行最左固定宽度的一列: 能折叠的行画一个空白气泡, 其它行留空
  @ViewBuilder
  private func 折叠列(_ 行: 行项) -> some View {
    if 行.节点.有子, 编辑行id != 行.id {
      Circle()
        .fill(Color(uiColor: .tertiarySystemFill))
        .overlay {
          if 折叠中.contains(行.id) {
            Circle()
              .fill(Color(uiColor: .secondaryLabel))
              .frame(width: 6, height: 6)
          }
        }
        .frame(width: 20, height: 20)
        .frame(width: Theme.间距.s24, height: Theme.间距.s24)
        .contentShape(Rectangle())
        .onTapGesture { 切换折叠(行.节点) }
        .accessibilityLabel(折叠中.contains(行.id) ? "展开" : "折叠")
    } else {
      Color.clear
        .frame(width: Theme.间距.s24, height: Theme.间距.s24)
    }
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
  }

  // MARK: - 两种样式共用的一行

  @ViewBuilder
  private func 内容(_ 行: 行项) -> some View {
    if 编辑行id == 行.id {
      编辑内容(行)
    } else {
      显示内容(行)
        // 中央文字区单击 -> 这一行进入编辑
        .contentShape(Rectangle())
        .onTapGesture { 开始编辑(行.id) }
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
      TextField("", text: 正文绑定(行.id))
        .textFieldStyle(.plain)
        .font(顶层 ? .headline : .body)  // 和显示态一致
        .foregroundStyle(正文颜色(行))
        .focused($焦点, equals: 行.id)
        // C1: 回车 = 新建弟弟
        .onSubmit { 新建节点(儿子: false) }
        .onAppear {
          guard 待聚焦 == 行.id else { return }
          待聚焦 = nil
          DispatchQueue.main.async { 焦点 = 行.id }
        }
      // 编辑态: 修饰符显示原文, 不显示图标徽章
      if let 图标 = 行.节点.图标 {
        Text(" " + 图标)
          .font(.footnote)
          .foregroundStyle(时间颜色(行))
      }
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
    guard 节点.有子, 节点.id != 编辑行id else { return }
    if 折叠中.contains(节点.id) {
      折叠中.remove(节点.id)
    } else {
      折叠中.insert(节点.id)
    }
    if 待聚焦 == 节点.id { 待聚焦 = nil }
  }

  private func 开始编辑(_ 节点id: String) {
    if 编辑快照.isEmpty {
      编辑快照 = 全部正文(树)
    }
    待聚焦 = 节点id
    编辑行id = 节点id
  }

  private func 完成编辑() {
    焦点 = nil
    整理正文(&树)
    待聚焦 = nil
    编辑行id = nil
    编辑快照 = [:]
  }

  // MARK: - 编辑态键盘操作

  private func 删除当前() {
    guard let id = 编辑行id else { return }
    焦点 = nil
    withAnimation { 删除节点(id: id) }
    编辑行id = nil
    编辑快照 = [:]
  }

  private func 新建节点(儿子: Bool) {
    guard let 当前id = 编辑行id else { return }
    let 新 = 脑图节点(id: UUID().uuidString, 时间: 当前时间(), 正文: "")
    var 新树 = 树
    var 成功 = false
    if 儿子 {
      成功 = 插成儿子(&新树, 目标id: 当前id, 节点: 新)
      折叠中.remove(当前id)
    } else {
      成功 = 插成兄弟(&新树, 目标id: 当前id, 节点: 新, 后面: true)
    }
    guard 成功 else { return }
    树 = 新树
    焦点 = nil
    待聚焦 = 新.id
    编辑行id = 新.id
  }

  private func 移动当前(上: Bool) {
    guard let id = 编辑行id else { return }
    var 新树 = 树
    guard 移动兄弟(&新树, id: id, 上: 上) else { return }
    树 = 新树
  }

  private func 缩进当前(增加: Bool) {
    guard let id = 编辑行id else { return }
    缩进行(id: id, 增加: 增加)
  }

  private func 缩进行(id: String, 增加: Bool) {
    var 新树 = 树
    if 增加 {
      guard let 前id = 前一兄弟(树, id: id), let 节点 = 取出(&新树, id: id) else { return }
      guard 插成儿子(&新树, 目标id: 前id, 节点: 节点) else { return }
    } else {
      guard let 父id = 父id(树, id: id), let 节点 = 取出(&新树, id: id) else { return }
      guard 插成兄弟(&新树, 目标id: 父id, 节点: 节点, 后面: true) else { return }
    }
    树 = 新树
  }

  /// 左右短滑 = 缩进/反缩进; 长向左滑 = 删除。只认主轴, 过斜不响应。
  private func 横滑手势(_ 行: 行项) -> some Gesture {
    DragGesture(minimumDistance: 12)
      .onChanged { 值 in
        guard !拖动态.拖动中 else { 清横滑(); return }
        let 移 = 值.translation
        guard abs(移.width) > abs(移.height) * 1.2, abs(移.width) > 8 else {
          清横滑()
          return
        }
        拖动态.横滑id = 行.id
        拖动态.横滑位移 = max(-160, min(移.width, 160))
      }
      .onEnded { 值 in
        guard 拖动态.横滑id == 行.id, !拖动态.拖动中 else { 清横滑(); return }
        let 移 = 值.translation
        guard abs(移.width) > abs(移.height) * 1.2 else { 清横滑(); return }
        let id = 行.id
        if 移.width < -删除阈值 {
          withAnimation { 删除节点(id: id) }
        } else if 移.width < -短滑阈值 {
          withAnimation { 缩进行(id: id, 增加: false) }
        } else if 移.width > 短滑阈值 {
          withAnimation { 缩进行(id: id, 增加: true) }
        }
        清横滑()
      }
  }

  private func 清横滑() {
    拖动态.横滑id = nil
    拖动态.横滑位移 = 0
  }

  private func 当前时间() -> String {
    let 格式 = DateFormatter()
    格式.dateFormat = "HH:mm"
    return 格式.string(from: Date())
  }

  @discardableResult
  private func 移动兄弟(_ 列表: inout [脑图节点], id: String, 上: Bool) -> Bool {
    if let i = 列表.firstIndex(where: { $0.id == id }) {
      let j = 上 ? i - 1 : i + 1
      guard 列表.indices.contains(j) else { return true }
      列表.swapAt(i, j)
      return true
    }
    for k in 列表.indices {
      if 移动兄弟(&列表[k].子, id: id, 上: 上) { return true }
    }
    return false
  }

  private func 前一兄弟(_ 列表: [脑图节点], id: String) -> String? {
    if let i = 列表.firstIndex(where: { $0.id == id }) {
      return i > 0 ? 列表[i - 1].id : nil
    }
    for 节点 in 列表 {
      if let 找 = 前一兄弟(节点.子, id: id) { return 找 }
    }
    return nil
  }

  private func 父id(_ 列表: [脑图节点], id: String, 父: String? = nil) -> String? {
    if 列表.contains(where: { $0.id == id }) { return 父 }
    for 节点 in 列表 {
      if let 找 = 父id(节点.子, id: id, 父: 节点.id) { return 找 }
    }
    return nil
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

  // MARK: - 删除 / 拖动

  /// 滑动删除。折叠的节点删整枝；展开的只删本行，儿子给上一行（哥哥/父亲）。
  private func 删除节点(id: String) {
    var 新树 = 树
    if 删(&新树, id: id) { 树 = 新树 }
    if 焦点 == id { 焦点 = nil }
    if 待聚焦 == id { 待聚焦 = nil }
  }

  @discardableResult
  private func 删(_ 列表: inout [脑图节点], id: String) -> Bool {
    if let i = 列表.firstIndex(where: { $0.id == id }) {
      let 节点 = 列表[i]
      if 折叠中.contains(id) {
        清掉折叠(节点)
        列表.remove(at: i)
      } else {
        let 子 = 节点.子
        列表.remove(at: i)
        折叠中.remove(id)
        if !子.isEmpty {
          if i > 0 {
            列表[i - 1].子.append(contentsOf: 子)
            折叠中.remove(列表[i - 1].id)  // 上一行原本折叠的话, 展开才能看到新儿子
          } else {
            列表.insert(contentsOf: 子, at: i)
          }
        }
      }
      return true
    }
    for j in 列表.indices {
      if 删(&列表[j].子, id: id) { return true }
    }
    return false
  }

  private func 清掉折叠(_ 节点: 脑图节点) {
    折叠中.remove(节点.id)
    for 子 in 节点.子 { 清掉折叠(子) }
  }

  private func 拖放提供者(_ id: String) -> NSItemProvider {
    let 提供者 = NSItemProvider()
    let 类型id = 节点类型.identifier
    提供者.registerDataRepresentation(
      forTypeIdentifier: 类型id, visibility: .all
    ) { 完成 in
      完成(id.data(using: .utf8), nil)
      return nil
    }
    return 提供者
  }

  /// 拖放能不能落：不能拖到自己身上，也不能拖进自己的子树（会成环）。
  private func 能放(到 位置: 拖放位置) -> Bool {
    guard let 拖动id = 拖动态.id else { return false }
    let 目标id = 位置.目标id
    guard 目标id != 拖动id else { return false }
    guard let 节点 = 找节点(树, id: 拖动id) else { return false }
    return !含(节点, id: 目标id)
  }

  private func 放到(到 位置: 拖放位置) {
    guard let 拖动id = 拖动态.id else { return }
    let 目标id = 位置.目标id
    let 有目标 = 找节点(树, id: 目标id) != nil
    guard 有目标 else { return }

    withAnimation {
      // 先在局部副本上改, 最后整体赋值: 保证 @State 的 setter 被调用,
      // 树的变化才会驱动 List 重排。
      var 新树 = 树
      guard let 节点 = 取出(&新树, id: 拖动id) else {
        return
      }
      switch 位置 {
      case .儿子:
        _ = 插成儿子(&新树, 目标id: 目标id, 节点: 节点)
        折叠中.remove(目标id)  // 目标折叠的话, 展开才能看到新儿子
      case .前:
        _ = 插成兄弟(&新树, 目标id: 目标id, 节点: 节点, 后面: false)
      case .后:
        _ = 插成兄弟(&新树, 目标id: 目标id, 节点: 节点, 后面: true)
      }
      树 = 新树
    }
    self.拖动态.id = nil
    拖动态.提示 = nil
    拖动态.拖动中 = false
  }

  private func 找节点(_ 列表: [脑图节点], id: String) -> 脑图节点? {
    for 节点 in 列表 {
      if 节点.id == id { return 节点 }
      if let 找 = 找节点(节点.子, id: id) { return 找 }
    }
    return nil
  }

  private func 含(_ 节点: 脑图节点, id: String) -> Bool {
    节点.id == id || 节点.子.contains { 含($0, id: id) }
  }

  @discardableResult
  private func 取出(_ 列表: inout [脑图节点], id: String) -> 脑图节点? {
    if let i = 列表.firstIndex(where: { $0.id == id }) {
      return 列表.remove(at: i)
    }
    for j in 列表.indices {
      if let 节点 = 取出(&列表[j].子, id: id) { return 节点 }
    }
    return nil
  }

  @discardableResult
  private func 插成儿子(_ 列表: inout [脑图节点], 目标id: String, 节点: 脑图节点) -> Bool {
    for i in 列表.indices {
      if 列表[i].id == 目标id {
        列表[i].子.insert(节点, at: 0)
        return true
      }
      if 插成儿子(&列表[i].子, 目标id: 目标id, 节点: 节点) { return true }
    }
    return false
  }

  @discardableResult
  private func 插成兄弟(
    _ 列表: inout [脑图节点], 目标id: String, 节点: 脑图节点, 后面: Bool
  ) -> Bool {
    if let i = 列表.firstIndex(where: { $0.id == 目标id }) {
      列表.insert(节点, at: 后面 ? i + 1 : i)
      return true
    }
    for j in 列表.indices {
      if 插成兄弟(&列表[j].子, 目标id: 目标id, 节点: 节点, 后面: 后面) { return true }
    }
    return false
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
    编辑行id = nil
    编辑快照 = [:]

    // 空日记: 直接摆一个空节点, 进编辑态
    if 树.isEmpty {
      let 空 = 脑图节点(id: UUID().uuidString, 正文: "")
      树 = [空]
      开始编辑(空.id)
    }
  }

  // MARK: - 键盘快捷栏

  /// 编辑态: 键盘正上方一整行, 所有操作一次露出, 不靠系统 ···
  private var 键盘快捷栏: some View {
    HStack(spacing: 0) {
      快捷按钮("delete.left", "删除") { 删除当前() }
      快捷按钮("plus", "新建儿子") { 新建节点(儿子: true) }
      快捷按钮("equal", "新建弟弟") { 新建节点(儿子: false) }
      快捷按钮("chevron.up", "上移") { 移动当前(上: true) }
      快捷按钮("chevron.down", "下移") { 移动当前(上: false) }
      快捷按钮("increase.indent", "增加缩进") { 缩进当前(增加: true) }
      快捷按钮("decrease.indent", "减少缩进") { 缩进当前(增加: false) }

      Button("完成") { 完成编辑() }
        .font(.body.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, Theme.间距.s12)
        .frame(minHeight: 44)
    }
    .frame(height: 46)
    .background(.bar)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(Color(uiColor: .separator))
        .frame(height: 0.5)
    }
  }

  private func 快捷按钮(_ 图: String, _ 名: String, _ 动: @escaping () -> Void) -> some View {
    Button(action: 动) {
      Image(systemName: 图)
        .font(.system(size: 17, weight: .medium))
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(名)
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
    Theme.间距.s24 * 2 + CGFloat(层) * Theme.间距.s24 - Theme.脑图.主干偏移
  }

  /// 本行分隔线的左起点：一级从轴开始；其余让出圆角，接在主干拐弯后面
  var 分隔线起点: CGFloat {
    层 == 0 ? Theme.脑图.轴x + Theme.间距.s24 : 主干x + Theme.脑图.折角
  }
}

// MARK: - 拖动

private enum 拖放位置: Equatable {
  case 儿子(String)  // 落到行中间: 当儿子
  case 前(String)  // 落到行上 1/4: 排到前面当兄弟
  case 后(String)  // 落到行下 1/4: 排到后面当兄弟

  var 目标id: String {
    switch self {
    case .儿子(let id), .前(let id), .后(let id): id
    }
  }
}

/// 拖动状态是引用类型：手势写、body 读，不依赖两次刷新之间的同步。
private struct 行框: Equatable {
  var 框: CGRect
  /// 测量这一框时的列表滚动偏移
  var 偏移: CGFloat
}

@Observable
private final class 拖动状态 {
  var id: String?
  var 提示: 拖放位置?
  /// 系统拖起后, 顶层 drop overlay 才出现
  var 拖动中 = false
  /// 列表当前滚动偏移（iOS 18 onScrollGeometryChange）
  var 滚动偏移: CGFloat = 0
  /// 每行测量时的全局框 + 当时的滚动偏移
  var 行框们: [String: 行框] = [:]
  /// 正在横滑的行 + 位移
  var 横滑id: String?
  var 横滑位移: CGFloat = 0
}

private struct 列表拖放: DropDelegate {
  let 位置: (CGPoint) -> 拖放位置?
  let 提示: (拖放位置?) -> Void
  let 清提示: () -> Void
  let 放到: (拖放位置) -> Void

  func validateDrop(info: DropInfo) -> Bool {
    位置(info.location) != nil
  }

  func dropUpdated(info: DropInfo) -> DropProposal? {
    let 位 = 位置(info.location)
    提示(位)
    return 位 == nil ? DropProposal(operation: .cancel) : DropProposal(operation: .move)
  }

  func dropExited(info: DropInfo) {
    清提示()
  }

  func performDrop(info: DropInfo) -> Bool {
    guard let 位 = 位置(info.location) else {
      清提示()
      return false
    }
    放到(位)
    return true
  }
}

private struct 滚动监听: ViewModifier {
  let 更新: (CGFloat) -> Void

  func body(content: Content) -> some View {
    if #available(iOS 18.0, *) {
      content.onScrollGeometryChange(for: CGFloat.self) {
        $0.contentOffset.y
      } action: { _, 新 in
        更新(新)
      }
    } else {
      content
    }
  }
}

private struct 行框键: PreferenceKey {
  static var defaultValue: [String: 行框] { [:] }
  static func reduce(value: inout [String: 行框], nextValue: () -> [String: 行框]) {
    value.merge(nextValue()) { _, 新 in 新 }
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