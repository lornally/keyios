// ============================================================================
// 【日记详情页】—— 两种树样式 + 文字同丛色
// ============================================================================
// 骨架: 系统 List —— 行高/行距/分隔线/键盘行为全默认。
//   脑图(左轴): 一级从左轴起排, 儿子右下缩进; 横线用 List 自带的分隔线
//   列表: 圆点数量 = 层级, 一级一个大点, 同丛一色
// 交互: 双击已取消, 进编辑态走右上角[编辑] (见 设计/M1展示态脑图操作.dog)
// 数据: 按文件名从 iCloud 目录现读同名 .dog, 由 f3解析dog 解析成树。
// ============================================================================

import Cat
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// 行首两列(折叠 + 待办)的固定宽度.
private let 前导列宽 = Theme.间距.s24 + Theme.间距.s40

/// 键盘上方那行快捷栏的高度.
/// 编辑时 List 自己也要让出同样高度, 否则系统的聚焦滚动只认键盘,
/// 会把正在编辑的行塞到快捷栏下面 (长文档滚到底时最明显).
private let 快捷栏高: CGFloat = 50

struct 脑图V: View {

  /// 点的是哪一篇 —— 标题用文件名, 正文按同名 .dog 从磁盘现读
  let 日记: 日记
  /// 从列表新建进来时, 直接编辑这一行 (原文行号)
  var 聚焦行: Int? = nil
  /// 汇总页跳进来 = false: 只滚到并高亮那一行, 不进编辑态。
  var 聚焦进编辑: Bool = true
  /// 点节点里的链接时, 由列表页把目标文件推进同一个导航栈
  var 打开文件: (String) -> Void = { _ in }

  // ── 状态 ──
  @State private var 树: [脑图节点] = []
  @State private var 折叠中: Set<String> = []
  @State private var 加载: 载入状态 = .加载中
  @AppStorage("脑图样式") private var 样式名 = "脑图"
  @AppStorage("文字同色") private var 文字同色 = true
  /// 图标高度跟正文一起随系统字号缩放 (cat 的图标是矢量资源)。
  @ScaledMetric(relativeTo: .body) private var 图标高: CGFloat = 18

  private var 样式: 树样式 {
    get { 树样式(名称: 样式名) }
    nonmutating set { 样式名 = newValue.名称 }
  }
  @State private var 编辑行id: String?
  private var 编辑中: Bool { 编辑行id != nil }
  @State private var 待聚焦: String?
  /// 换编辑行的那一轮, 旧行的编辑器多留一帧: 新旧两个输入框同时在,
  /// 新框才能直接接过第一响应者; 拆早了键盘会先收起再弹出。
  @State private var 换出编辑: 换出编辑器?
  /// 当前磁盘上的原文 (规范化换行后); 所有写回都从它出发。
  @State private var 原文本 = ""
  @State private var 文件url: URL?
  /// 编辑框里的原文 (不含行首缩进和 ●)
  @State private var 编辑原文 = ""
  @State private var 编辑前原文 = ""
  @State private var 编辑源行: Int?
  @State private var 编辑多行 = false
  /// 进编辑前这一行是不是 ● 折叠的; 编辑时临时展开, 退出后还原
  @State private var 编辑前折叠 = false
  @State private var 保存出错: String?
  @State private var 链接出错: String?
  @State private var 搜索 = ""
  @State private var 搜索中 = false
  @State private var 待滚: String?
  /// 汇总跳转后短暂高亮的那一行; 2 秒后自动清掉。
  @State private var 高亮行id: String?
  @State private var 撤销栈: [String] = []
  @FocusState private var 焦点: String?
  @Environment(\.displayScale) private var 显示倍率
  @Environment(\.defaultMinListRowHeight) private var 默认行高

  // ── 拖动 ──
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
        if 搜索.isEmpty {
          列表骨架
        } else {
          搜索结果
        }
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
    // 编辑时用键盘上方的一整行快捷栏; 平时的底栏走系统 toolbar (见下)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if 编辑行id != nil {
        键盘快捷栏
      }
    }
    .navigationTitle(日记名f.缩写(日记.文件名))
    .navigationBarTitleDisplayMode(.inline)
    .searchable(text: $搜索, isPresented: $搜索中, prompt: Text("搜索节点"))
    .modifier(MinimizedSearchField())
    // 和列表页同一套系统底栏: 搜索 + 五个控制项, 系统合成玻璃胶囊。
    // 编辑态整条隐藏 (含收起的搜索钮), 只留键盘快捷栏。
    .toolbar {
      if 加载 == .完成 {
        底部搜索项 { 搜索中 = true }
        ToolbarItem(placement: .bottomBar) { 控制组 }
      }
    }
    .toolbar(编辑中 ? .hidden : .visible, for: .bottomBar)
    .onChange(of: 搜索) { _, 新 in
      if !新.isEmpty, 编辑行id != nil { _ = 完成编辑() }
    }
    .task { await 装载() }
    .background {
      摇一摇 { 摇一摇撤销() }
    }
    .alert(
      "写回失败",
      isPresented: Binding(
        get: { 保存出错 != nil },
        set: { if !$0 { 保存出错 = nil } })
    ) {
      Button("好", role: .cancel) {}
    } message: {
      Text(保存出错 ?? "")
    }
    .alert(
      "打不开链接",
      isPresented: Binding(
        get: { 链接出错 != nil },
        set: { if !$0 { 链接出错 = nil } })
    ) {
      Button("好", role: .cancel) {}
    } message: {
      Text(链接出错 ?? "")
    }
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
    return ScrollViewReader { 滚动 in
      List {
      ForEach(Array(所有行.enumerated()), id: \.element.id) { 序, 行 in
        Group {
          if 编辑中 {
            行体(行)
          } else {
            // 拖动交给系统 .onDrag (长按起拖); 滑动交给系统 swipeActions。
            // 两者都是系统手势, 和滚动一起由系统仲裁, 不再自己写 DragGesture。
            行体(行)
              .onDrag {
                self.拖动态.id = 行.id
                self.拖动态.拖动中 = true
                return 拖放提供者(行.id)
              }
          }
        }
        // 左滑: 删除排第一 => 长左滑松手直接删; 短滑滑出后点[减少缩进]
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
          if !编辑中 {
            Button(role: .destructive) {
              withAnimation { self.删除节点(id: 行.id) }
            } label: {
              Label("删除", systemImage: "trash")
            }
            Button {
              withAnimation { self.缩进行(id: 行.id, 增加: false) }
            } label: {
              Label("减少缩进", systemImage: "decrease.indent")
            }
          }
        }
        // 右滑: 增加缩进
        .swipeActions(edge: .leading) {
          if !编辑中 {
            Button {
              withAnimation { self.缩进行(id: 行.id, 增加: true) }
            } label: {
              Label("增加缩进", systemImage: "increase.indent")
            }
          }
        }
        // 左右沿用系统默认 16；上下清 0, 让行内容自己撑满默认行高,
        // 竖线才能从行顶连到行底的分隔线。
        .listRowInsets(
          EdgeInsets(
            top: 0, leading: Theme.间距.s16, bottom: 0, trailing: Theme.间距.s16)
        )
        // 从汇总跳进来时, 这一行短暂亮一下, 告诉用户落在哪。
        .background {
          if 高亮行id == 行.id {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .fill(Theme.accent.opacity(0.14))
          }
        }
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
      }
    }
    .listStyle(.insetGrouped)  // 和列表页同一套系统样式, 不自己铺底色
    // 编辑时键盘上方还有快捷行, 系统聚焦滚动默认只让键盘, 这里让出快捷行的高度.
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if 编辑中 { Color.clear.frame(height: 快捷栏高) }
    }
    .modifier(滚动监听 { self.拖动态.滚动偏移 = $0 })
    .onPreferenceChange(行框键.self) {
      拖动态.行框们 = $0
    }
    // 新插入的节点/搜索结果: 等 List 摆好再滚, 否则还是停在顶上。
    .onAppear { 滚动到(待滚, 用: 滚动) }
    .onChange(of: 待滚) { _, 目标 in 滚动到(目标, 用: 滚动) }
    }
  }

  private func 滚动到(_ 目标: String?, 用 滚动: ScrollViewProxy) {
    guard let 目标 else { return }
    DispatchQueue.main.async {
      withAnimation { 滚动.scrollTo(目标, anchor: .center) }
      待滚 = nil
    }
  }

  // MARK: - 搜索

  @ViewBuilder
  private var 搜索结果: some View {
    if 搜索项们.isEmpty {
      ContentUnavailableView("没有匹配", systemImage: "magnifyingglass")
    } else {
      List {
        ForEach(搜索项们) { 项 in
          Button {
            跳到(项)
          } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(搜索标题(项.节点))
                .foregroundStyle(Theme.primaryText)
              Text(项.路径.isEmpty ? "顶层" : 项.路径.joined(separator: " / "))
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .buttonStyle(.plain)
        }
      }
      .listStyle(.insetGrouped)
    }
  }

  private var 搜索项们: [搜索项] {
    guard !搜索.isEmpty else { return [] }
    var 出: [搜索项] = []
    func 收(_ 列表: [脑图节点], 祖先: [String], 路径: [String]) {
      for 节点 in 列表 {
        if 搜索标题(节点).localizedCaseInsensitiveContains(搜索) {
          出.append(搜索项(节点: 节点, 祖先: 祖先, 路径: 路径))
        }
        let 自己 = 节点.正文.isEmpty ? (节点.时间 ?? "") : 节点.正文
        收(节点.子, 祖先: 祖先 + [节点.id], 路径: 路径 + [自己])
      }
    }
    收(树, 祖先: [], 路径: [])
    return 出
  }

  private func 搜索标题(_ 节点: 脑图节点) -> String {
    let 文 = [
      节点.时间, 节点.正文, 节点.图标, 节点.待办?.rawValue, 节点.待办?.行动词,
    ].compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
    return 文.isEmpty ? "(空)" : 文
  }

  /// 点结果: 清搜索, 展开祖先, 滚到那一行。
  private func 跳到(_ 项: 搜索项) {
    折叠中.subtract(项.祖先)
    搜索 = ""
    DispatchQueue.main.async { 待滚 = 项.节点.id }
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
      // 多行节点没有这个内边距时, 最后一行会直接贴住下面的分隔线
      .padding(.vertical, Theme.间距.s4)
      .padding(.leading, 前导列宽 + CGFloat(行.层) * Theme.间距.s24)  // 折叠 + 待办 + 缩进
      // 行内容撑满系统默认行高, 竖线才能从行顶连到行底的分隔线
      .frame(maxWidth: .infinity, minHeight: 默认行高, alignment: .leading)
      // 分隔线的左起点对齐到本行的轴/主干；右边保持整行
      .alignmentGuide(.listRowSeparatorLeading) { _ in 行.分隔线起点 }
      // 竖向主干：每行只画经过自己的祖先主干，画到行底；横向交给分隔线
      .overlay { 竖线(行) }
      // 最左两列: 折叠气泡 + 待办框; 不能操作的行留同宽空位
      .overlay(alignment: .leading) {
        HStack(spacing: 0) {
          折叠列(行)
          待办列(行)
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
        let x =
          前导列宽 + CGFloat(层) * Theme.间距.s24 + Theme.脑图.主干偏移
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
      待办列(行)
      标记区(行)
      内容(行)
    }
    .padding(.vertical, Theme.间距.s4)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// 行最左固定宽度的一列: 能折叠的行画一个空白气泡, 其它行留空
  @ViewBuilder
  private func 折叠列(_ 行: 行项) -> some View {
    if 行.节点.有子, 编辑行id == nil {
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

  /// 左二: 待办框. 点一下: 列表 → 待办 → 持续 → 暂缓 → 完成 → 列表.
  /// 编辑态整列隐藏 (本行和其他行都不响应, 和折叠列一致).
  @ViewBuilder
  private func 待办列(_ 行: 行项) -> some View {
    if 编辑行id == nil {
      Button { 切待办(行.节点) } label: {
        if let 状态 = 行.节点.待办 {
          Image(状态.图标名, bundle: CatAssets.bundle)
            .resizable()
            .frame(width: Theme.待办图标边长, height: Theme.待办图标边长)
        } else {
          // 列表(无框) = 圆点, 和未办框(空心方框)区分开.
          Circle()
            .fill(Color(uiColor: .tertiaryLabel))
            .frame(width: 8, height: 8)
        }
      }
      .buttonStyle(.plain)
      .frame(width: Theme.间距.s40, height: Theme.间距.s24)
      .contentShape(Rectangle())
      .accessibilityLabel(行.节点.待办?.rawValue ?? "列表")
      .accessibilityHint("切换待办状态")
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
    if 编辑行id == 行.id || 换出编辑?.id == 行.id {
      // 换出那一轮仍走同一个分支, 输入框实例不重建, 第一响应者才能直接交接。
      编辑器(行)
    } else {
      显示内容(行)
        // 整行可点 (短行右边的空白也算), 单击进入编辑
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { 开始编辑(行.id) }
    }
  }

  private func 显示内容(_ 行: 行项) -> some View {
    let 顶层 = 行.层 == 0
    let 正 = 正文文本(行)
      .font(顶层 ? .headline : .body)  // 17pt: 顶层加粗, 正文常规
      .foregroundStyle(正文颜色(行))

    // 时间只做前缀, 和正文拼成同一段文字 —— 折行才会从内容左边对齐
    // 不额外加 lineSpacing: 用系统字体的默认行高, 和备忘录正文一致。
    let 文本: Text
    if let 时间 = 行.节点.时间 {
      文本 =
        Text(时间 + "  ")
        .font(.footnote)  // 13pt
        .monospacedDigit()
        .foregroundStyle(时间颜色(行)) + 正
    } else {
      文本 = 正
    }

    return HStack(alignment: .firstTextBaseline, spacing: 0) {
      文本视图(文本, 颜色: 行.色)
      if let 图标 = 行.节点.图标 {
        // 一行可以有多个图标词 (盘上空格隔开), 各画一个小胶囊
        ForEach(Array(图标.split(separator: " ").enumerated()), id: \.offset) { _, 词 in
          图标徽(String(词), 色: 行.色)
        }
      }
      if 行.节点.有子, 折叠中.contains(行.id), 编辑行id == nil {
        折叠徽(行)
      }
    }
    .environment(\.openURL, OpenURLAction { 处理链接($0) })
  }

  @ViewBuilder
  private func 文本视图(_ 文本: Text, 颜色: Color) -> some View {
    if #available(iOS 18.0, *) {
      文本.textRenderer(链接点线(颜色: 颜色))
    } else {
      文本
    }
  }

  // MARK: - 链接

  /// 正文 → Text。链接是两端附缀 (dog 规则), 画点线; 点击走 openURL 截住。
  private func 正文文本(_ 行: 行项) -> Text {
    let 正文 = 行.节点.正文
    let 链接们 = dog解析.链接们(正文)
    guard !链接们.isEmpty else { return Text(正文) }

    var 出 = Text("")
    var 到 = 正文.startIndex
    for 链接 in 链接们 {
      出 = 出 + Text(正文[到..<链接.范围.lowerBound])
      var 属 = AttributedString(链接.文)
      if let url = 链接URL(链接.目标) { 属.link = url }
      属.foregroundColor = 正文颜色(行)
      var 段 = Text(属).customAttribute(链接标())
      if #unavailable(iOS 18.0) {
        // iOS 17: 用系统点线; iOS 18+ 由 链接点线 自绘, 好控制离文字的距离。
        段 = 段.underline(true, pattern: .dot, color: 行.色)
      }
      出 = 出 + 段
      到 = 链接.范围.upperBound
    }
    出 = 出 + Text(正文[到...])
    return 出
  }

  /// 给 SwiftUI Text 认的 URL; 真正的打开动作在环境里的 openURL 做。
  private func 链接URL(_ 目标: String) -> URL? {
    var 组件 = URLComponents()
    组件.scheme = "keyios-dog"
    组件.host = "open"
    组件.queryItems = [URLQueryItem(name: "name", value: 目标)]
    return 组件.url
  }

  private func 处理链接(_ url: URL) -> OpenURLAction.Result {
    guard url.scheme == "keyios-dog",
      let 名 = URLComponents(url: url, resolvingAgainstBaseURL: false)?
        .queryItems?.first(where: { $0.name == "name" })?.value,
      !名.isEmpty
    else { return .systemAction }
    打开链接文件(名)
    return .handled
  }

  /// 链接是同一个日记目录里的另一个 .dog; 存在才跳。
  private func 打开链接文件(_ 目标: String) {
    let 名 = 目标.hasSuffix(".dog") ? String(目标.dropLast(4)) : 目标
    guard let 文件url else { return }
    let 文件 = 文件url.deletingLastPathComponent().appendingPathComponent(名 + ".dog")
    guard FileManager.default.fileExists(atPath: 文件.path) else {
      链接出错 = "找不到 \(名).dog。"
      return
    }
    打开文件(名)
  }

  @ViewBuilder
  private func 编辑器(_ 行: 行项) -> some View {
    let 字体: Font = 行.层 == 0 ? .headline : .body
    let 在编辑 = 编辑行id == 行.id
    let 换出 = 在编辑 ? nil : 换出编辑
    // 换出的输入框只再显示一帧, 写的字落到临时副本里, 别碰当前编辑内容。
    let 文 = Binding(
      get: { 在编辑 ? 编辑原文 : (换出?.文 ?? "") },
      set: { 新 in if 在编辑 { 编辑原文 = 新 } }
    )
    let 多行 = 在编辑 ? 编辑多行 : (换出?.多行 ?? false)
    // 编辑的是原文: 时间、框词、图标都在里面, 和展示态分开。
    if 多行 {
      TextEditor(text: 文)
        .font(字体)
        .foregroundStyle(正文颜色(行))
        .scrollContentBackground(.hidden)
        .focused($焦点, equals: 行.id)
        .frame(minHeight: 72, maxHeight: 220)
        .onAppear { 聚焦(行.id) }
    } else {
      TextField("", text: 文)
        .textFieldStyle(.plain)
        .font(字体)
        .foregroundStyle(正文颜色(行))
        .focused($焦点, equals: 行.id)
        // C1: 回车 = 新建弟弟
        .onSubmit { 新建节点(儿子: false) }
        .onAppear { 聚焦(行.id) }
    }
  }

  private func 聚焦(_ id: String) {
    guard 待聚焦 == id else { return }
    待聚焦 = nil
    DispatchQueue.main.async { 焦点 = id }
  }

  @ViewBuilder
  private func 图标徽(_ 词: String, 色: Color) -> some View {
    if let 名 = Cat.keywords[词] {
      // 图标来自 cat 包内的 asset catalog (见 demo/样例图标.swift)。
      Image(名, bundle: CatAssets.bundle)
        .resizable()
        .scaledToFit()
        .frame(width: 图标高, height: 图标高)
        .padding(.leading, 6)
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 5 }
        .accessibilityLabel(词)
    } else {
      // 词表里查不到 (理论上不会有): 退回原来的文字胶囊。
      let (背景, 字色) = 图标配色(色)
      Text(词)
        .font(.caption2.weight(.semibold))
        .tracking(0.5)
        .foregroundStyle(字色)
        .padding(.horizontal, 5)
        .padding(.vertical, 1.5)
        .background(RoundedRectangle(cornerRadius: 4.5).fill(背景))
        .padding(.leading, 6)
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
    }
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
    // 折叠只在展示态做: 编辑行必须展开, 其他行也没有键盘目标。
    guard 编辑行id == nil, 节点.有子, let 行 = 节点.源行,
      let 新文本 = dog写回.切折叠(原文本, 行: 行)
    else { return }
    _ = 写入(新文本)
  }

  /// 点左二待办框: 改本行框词 → 写盘 → 重解析。写失败会弹错。
  private func 切待办(_ 节点: 脑图节点) {
    guard 编辑行id == nil, let 行 = 节点.源行, let 原文 = 节点.原文,
      let 新文本 = dog写回.切待办(原文本, 行: 行, 原文: 原文)
    else { return }
    _ = 写入(新文本)
  }

  private func 开始编辑(_ 节点id: String) {
    if 编辑行id != nil, !完成编辑() { return }
    guard let 节点 = 找节点(树, id: 节点id) else { return }
    进入编辑态(节点)
  }

  /// 进编辑: 临时展开本节点 (只改内存, 文件里的 ● 不动), 退出时还原。
  private func 进入编辑态(_ 节点: 脑图节点, 保持焦点: Bool = false) {
    编辑前折叠 = 折叠中.contains(节点.id)
    折叠中.remove(节点.id)
    编辑前原文 = 节点.原文 ?? 节点.正文
    编辑原文 = 编辑前原文
    编辑源行 = 节点.源行
    编辑多行 = 编辑原文.contains("\n")
    编辑行id = 节点.id
    if 保持焦点 {
      // 写回后接着编辑: 焦点直接换到新行, 中间不置 nil, 键盘不收起.
      待聚焦 = nil
      焦点 = 节点.id
    } else {
      // 从展示态进编辑: TextField 这一轮还没建出来, 等下一轮再聚焦.
      待聚焦 = 节点.id
      DispatchQueue.main.async { 焦点 = 节点.id }
    }
    测试编辑日志.记("编辑 \(节点.id)")
  }

  /// 提交当前编辑: 改原文行, 写盘, 重解析。返回 false = 写盘失败, 保持编辑态。
  @discardableResult
  private func 完成编辑() -> Bool {
    guard 编辑行id != nil else { return true }
    // 清空或没改: 直接退出, 不写盘。
    if 编辑原文.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      || 编辑原文 == 编辑前原文
    {
      清编辑态()
      return true
    }
    guard let 行 = 编辑源行 else {
      // 空日记: 还没有任何原文行, 把这段存成第一行。
      guard let 结果 = dog写回.插入首行(原文本, 内容: 编辑原文) else {
        保存出错 = "插不进第一行。"
        return false
      }
      guard 写入(结果.文本, 聚焦行: 结果.行, 进入编辑: false) else { return false }
      清编辑态()
      return true
    }
    guard let 新文本 = dog写回.改内容(原文本, 行: 行, 新内容: 编辑原文) else {
      保存出错 = "这一行改不了。"
      return false
    }
    guard 写入(新文本) else { return false }
    清编辑态()
    return true
  }

  /// 把编辑框里的文字合进文本; 没改就原样返回。
  private func 合并编辑文字(_ 文本: String) -> String? {
    guard let 行 = 编辑源行 else { return 文本 }
    if 编辑原文.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      || 编辑原文 == 编辑前原文
    {
      return 文本
    }
    guard let 改 = dog写回.改内容(文本, 行: 行, 新内容: 编辑原文) else {
      保存出错 = "这一行改不了。"
      return nil
    }
    return 改
  }

  private func 清编辑态(恢复折叠: Bool = true) {
    if 编辑行id != nil { 测试编辑日志.记("无编辑") }
    if 恢复折叠, 编辑前折叠, let id = 编辑行id {
      折叠中.insert(id)
    }
    编辑前折叠 = false
    焦点 = nil
    待聚焦 = nil
    编辑行id = nil
    编辑原文 = ""
    编辑前原文 = ""
    编辑源行 = nil
    编辑多行 = false
  }

  // MARK: - 编辑态键盘操作

  private func 新建节点(儿子: Bool) {
    // 先合入编辑框里的字, 但不退出编辑态: 退出会丢焦点, 键盘收起再弹出.
    guard let 行 = 编辑源行, let 文本 = 合并编辑文字(原文本),
      let 结果 = dog写回.插入(
        文本, 目标行: 行, 当儿子: 儿子, 内容: 当前时间())
    else { return }
    换出编辑 = 编辑行id.map { 换出编辑器(id: $0, 文: 编辑原文, 多行: 编辑多行) }
    guard 写入(结果.文本, 聚焦行: 结果.行, 进入编辑: true) else {
      换出编辑 = nil
      return
    }
    // 等新框接过第一响应者再拆旧框.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { 换出编辑 = nil }
  }

  private func 缩进当前(增加: Bool) {
    guard let 源行 = 编辑源行, let 文本 = 合并编辑文字(原文本) else { return }
    guard let 结果 = dog写回.缩进(文本, 行: 源行, 增加: 增加) else { return }
    _ = 写入(结果.文本, 聚焦行: 结果.行, 进入编辑: true)
  }

  /// 键盘栏设待办: 先合入编辑框里的字, 再原地设标记, 留在编辑态.
  private func 设编辑行待办(_ 目标: 待办状态) {
    guard let 源行 = 编辑源行, let 文本 = 合并编辑文字(原文本),
      let 新文本 = dog写回.设待办(文本, 行: 源行, 原文: 编辑原文, 目标: 目标)
    else { return }
    _ = 写入(新文本, 聚焦行: 源行, 进入编辑: true)
  }

  private func 缩进行(id: String, 增加: Bool) {
    guard 准备结构操作(), let 现 = 找节点(树, id: id), let 行 = 现.源行,
      let 结果 = dog写回.缩进(原文本, 行: 行, 增加: 增加)
    else { return }
    _ = 写入(结果.文本)
  }

  private func 当前时间() -> String {
    let 格式 = DateFormatter()
    格式.dateFormat = "HH:mm"
    return 格式.string(from: Date())
  }

  /// 结构操作前先把正在编辑的行落盘; 写失败就不做结构操作。
  private func 准备结构操作() -> Bool {
    编辑行id == nil ? true : 完成编辑()
  }

  /// 按源行在树里找节点 (写回后重解析, 用行号认回新节点)。
  private func 按源行找(_ 源行: Int, 在 列表: [脑图节点]) -> 脑图节点? {
    for 节点 in 列表 {
      if 节点.源行 == 源行 { return 节点 }
      if let 找 = 按源行找(源行, 在: 节点.子) { return 找 }
    }
    return nil
  }

  /// 目标的祖先 id (从根到父); 找不到返回 nil。
  private func 祖先路径(
    of 目标: String, in 列表: [脑图节点], 路: [String] = []
  ) -> [String]? {
    for 节点 in 列表 {
      if 节点.id == 目标 { return 路 }
      if let 结果 = 祖先路径(of: 目标, in: 节点.子, 路: 路 + [节点.id]) {
        return 结果
      }
    }
    return nil
  }

  /// 展开目标的祖先, 否则滚过去时那一行根本没渲染。
  private func 展开祖先(of 目标: String) {
    if let 路 = 祖先路径(of: 目标, in: 树) {
      折叠中.subtract(路)
    }
  }

  private func 所有节点(_ 列表: [脑图节点]) -> [脑图节点] {
    列表 + 列表.flatMap { 所有节点($0.子) }
  }

  /// 写盘 -> 重解析 -> 换树。成功返回 true; 失败保持原样并弹错。
  @discardableResult
  private func 写入(
    _ 新文本: String, 聚焦行: Int? = nil, 进入编辑: Bool = false, 可撤销: Bool = true
  ) -> Bool {
    guard let 文件url else {
      保存出错 = "找不到日记文件。"
      return false
    }
    let 记 = 可撤销 && 新文本 != 原文本
    if 记 {
      if 撤销栈.count >= 50 { 撤销栈.removeFirst() }
      撤销栈.append(原文本)
    }
    do {
      let 写起 = Date()
      try dog写回.写(新文本, 到: 文件url)
      打点.慢("写回 \(日记.文件名)", 写起)
    } catch {
      if 记 { 撤销栈.removeLast() }
      保存出错 = "写盘失败: \(error.localizedDescription)"
      return false
    }
    let 结果 = dog解析.解析(新文本)
    let 新编辑 = 进入编辑 ? 聚焦行.flatMap { 按源行找($0, 在: 结果.树) } : nil
    应用(结果, 保留编辑: 新编辑 != nil)
    if let 新编辑 { 进入编辑态(新编辑, 保持焦点: true) }
    return true
  }

  /// 摇一摇: 撤销上一次已写盘的改动。编辑框里的字交给系统撤销。
  private func 摇一摇撤销() {
    guard 编辑行id == nil else { return }
    guard let 前 = 撤销栈.popLast() else { return }
    if !写入(前, 可撤销: false) { 撤销栈.append(前) }
  }

  private func 全部折叠(_ 折叠: Bool) {
    guard 准备结构操作() else { return }
    let 行们 = 所有节点(树)
      .filter { !折叠 || $0.有子 }
      .compactMap(\.源行)
    guard let 新文本 = dog写回.设折叠(原文本, 行们: 行们, 折叠: 折叠) else { return }
    _ = 写入(新文本)
  }

  // MARK: - 删除 / 拖动

  /// 滑动删除。折叠的节点删整枝；展开的只删本行，儿子自动接到上一行。
  private func 删除节点(id: String) {
    guard 准备结构操作(), let 现 = 找节点(树, id: id), let 行 = 现.源行,
      let 新文本 = dog写回.删除(原文本, 行: 行, 折叠: 折叠中.contains(id))
    else { return }
    _ = 写入(新文本)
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
    defer {
      self.拖动态.id = nil
      拖动态.提示 = nil
      拖动态.拖动中 = false
    }
    guard let 拖动id = 拖动态.id else { return }
    guard 准备结构操作(),
      let 源 = 找节点(树, id: 拖动id), let 源行 = 源.源行,
      let 目标 = 找节点(树, id: 位置.目标id), let 目标行 = 目标.源行
    else { return }

    let 位: dog写回.位置
    switch 位置 {
    case .儿子: 位 = .儿子
    case .前: 位 = .前
    case .后: 位 = .后
    }
    guard let 结果 = dog写回.移动(原文本, 从: 源行, 到目标: 目标行, 位置: 位)
    else { return }
    withAnimation { _ = 写入(结果.文本) }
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

  // MARK: - 从磁盘装载

  /// 优先用列表已经读到的全文: 点开一篇不再碰 iCloud, 不会再等一次下载。
  /// 没有全文(列表还没读到/读失败)才回退到读盘; 读盘放 GCD, 不占 Swift 并发池。
  private func 装载() async {
    let 名 = 日记.文件名
    let 已读 = 日记.全文
    let 已知文件 = 日记.文件
    let 列表修改日 = 日记.修改日
    let 起 = Date()
    let 结果 = await 日记读取.在后台 {
      () -> (值: dog解析.结果?, 错: String?, 文件: URL?, 来源: String) in
      if let 已读 {
        // 列表读完之后, 文件可能又被 Mac 那边改过; 修改时间没变才用内存里的快照。
        let 现修改日 = 已知文件.flatMap {
          (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate
        }
        if 列表修改日 == nil || 现修改日 == 列表修改日 {
          return (dog解析.解析(已读), nil, 已知文件, "缓存")
        }
      }
      guard let 目录 = 日记读取.目录() else {
        return (nil, "找不到 iCloud 日记目录。\n真机要先登录 iCloud 并打开 iCloud Drive。", nil, "磁盘")
      }
      let 文件 = 目录.appendingPathComponent(名 + ".dog")
      let 读起 = Date()
      guard let 文本 = try? String(contentsOf: 文件, encoding: .utf8) else {
        return (nil, "读不到 \(文件.lastPathComponent)。\n可能还没从 iCloud 下载下来。", 文件, "磁盘")
      }
      let 读毫秒 = 打点.毫秒(读起)
      if 读毫秒 >= 300 {
        let 状 =
          (try? 文件.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?
          .ubiquitousItemDownloadingStatus?.rawValue ?? "?"
        打点.记(String(format: "读磁盘 %@ 慢: %.0f ms, 状态=%@", 名, 读毫秒, 状))
      }
      return (dog解析.解析(文本), nil, 文件, "磁盘")
    }

    let 总毫秒 = 打点.毫秒(起)
    if let 值 = 结果.值 {
      文件url = 结果.文件
      应用(值)
      加载 = .完成
      打点.记(String(format: "打开 %@ %@ 总 %.0f ms", 名, 结果.来源, 总毫秒))
      if let 聚焦行, let 目标 = 按源行找(聚焦行, 在: 树) {
        if 聚焦进编辑 {
          开始编辑(目标.id)
        } else {
          展开祖先(of: 目标.id)
          高亮行id = 目标.id
          let 高亮 = 目标.id
          Task {
            try? await Task.sleep(for: .seconds(2))
            if 高亮行id == 高亮 { withAnimation { 高亮行id = nil } }
          }
        }
        待滚 = 目标.id
      }
    } else {
      加载 = .失败(结果.错 ?? "未知错误")
      打点.记(String(format: "打开 %@ 失败: %@ (总 %.0f ms)", 名, 结果.错 ?? "未知", 总毫秒))
    }
  }

  /// 把解析结果铺到界面上。
  /// 保留编辑 = 这次写回后还要接着编辑, 别清编辑态 (清了焦点就丢, 键盘会收起再弹出).
  private func 应用(_ 值: dog解析.结果, 保留编辑: Bool = false) {
    原文本 = 值.原文
    树 = 值.树
    折叠中 = 值.折叠
    if !保留编辑 {
      编辑前折叠 = false
      清编辑态(恢复折叠: false)
    }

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
    HStack(spacing: Theme.间距.s12) {
      快捷按钮("arrow.turn.down.right", "子", "新建儿子") { 新建节点(儿子: true) }
      快捷按钮("plus", "弟", "新建弟弟") { 新建节点(儿子: false) }
      符号按钮("arrow.left.to.line", "减少缩进") { 缩进当前(增加: false) }
      符号按钮("arrow.right.to.line", "增加缩进") { 缩进当前(增加: true) }
      ForEach([待办状态.待办, .持续, .完成, .暂缓], id: \.rawValue) { 状态 in
        状态按钮(状态)
      }

      Button("完成") { 完成编辑() }
        .font(.body.weight(.semibold))
        .lineLimit(1)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .padding(.leading, Theme.间距.s8)
    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    .frame(height: 快捷栏高)
    .background(.bar)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(Color(uiColor: .separator))
        .frame(height: 0.5)
    }
  }

  private func 快捷按钮(
    _ 图: String, _ 字: String, _ 名: String, _ 动: @escaping () -> Void
  ) -> some View {
    Button(action: 动) {
      HStack(spacing: 0) {
        Image(systemName: 图)
          .font(.system(size: 17, weight: .medium))
        Text(字)
          .font(.body)
          .lineLimit(1)
      }
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .accessibilityLabel(名)
  }

  private func 符号按钮(_ 图: String, _ 名: String, _ 动: @escaping () -> Void) -> some View {
    Button(action: 动) {
      Image(systemName: 图)
        .font(.system(size: 17, weight: .medium))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(名)
  }

  /// 键盘栏的四个状态按钮: 直接设置, 替换当前标记, 不追加.
  private func 状态按钮(_ 状态: 待办状态) -> some View {
    Button { 设编辑行待办(状态) } label: {
      Text(String(状态.符号))
        .font(.system(size: 18, weight: .semibold, design: .monospaced))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(状态 == .完成 ? "完成状态" : 状态.rawValue)
    .accessibilityHint("设置待办状态")
    .accessibilityIdentifier("待办状态-\(状态.rawValue)")
  }

  // MARK: - 底部控制项

  /// 底栏的五个控制。放在同一个 ToolbarItem 里, 系统和列表页一样合成一条玻璃胶囊。
  /// 选中态和列表页的四个状态符号一致: 主色 + 20% 圆角底。
  private var 控制组: some View {
    HStack(spacing: 0) {
      ForEach(树样式.allCases) { 项 in
        Button {
          样式 = 项
        } label: {
          小胶囊(项.名称, 选中: 样式 == 项)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(样式 == 项 ? .isSelected : [])
      }

      Button {
        文字同色.toggle()
      } label: {
        小胶囊("上色", 选中: 文字同色)
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(文字同色 ? .isSelected : [])

      Button {
        全部折叠(true)
      } label: {
        小图标("rectangle.compress.vertical")
      }
      .buttonStyle(.plain)
      .accessibilityLabel("收起")

      Button {
        全部折叠(false)
      } label: {
        小图标("rectangle.expand.vertical")
      }
      .buttonStyle(.plain)
      .accessibilityLabel("展开")
    }
  }

  private func 小胶囊(_ 名称: String, 选中: Bool) -> some View {
    Text(名称)
      .font(.body.weight(.medium))
      .foregroundStyle(选中 ? Theme.accent : Theme.底部胶囊)
      .padding(.horizontal, Theme.间距.s8)
      .frame(minWidth: 36, minHeight: 30)  // 和列表页的符号按钮同高
      .background {
        if 选中 {
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Theme.accent.opacity(0.20))
        }
      }
      .contentShape(Rectangle())
  }

  /// 收起/展开是动作, 不占选中态; 图标比两个字省宽度, 大字号下也不挤。
  private func 小图标(_ 图: String) -> some View {
    Image(systemName: 图)
      .font(.body.weight(.medium))
      .foregroundStyle(Theme.底部胶囊)
      .frame(minWidth: 36, minHeight: 30)
      .contentShape(Rectangle())
  }
}

/// 换编辑行时, 旧行输入框多留一帧用的快照。
private struct 换出编辑器 {
  let id: String
  let 文: String
  let 多行: Bool
}

// MARK: - 两种样式共用的行数据

private enum 树样式: CaseIterable, Identifiable {
  case 左轴
  case 列表

  init(名称: String) {
    self = 名称 == "列表" ? .列表 : .左轴
  }

  var id: Self { self }
  var 名称: String { self == .左轴 ? "脑图" : "列表" }
}

private struct 搜索项: Identifiable {
  let 节点: 脑图节点
  let 祖先: [String]
  let 路径: [String]

  var id: String { 节点.id }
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
    前导列宽 + CGFloat(层) * Theme.间距.s24 - Theme.脑图.主干偏移
  }

  /// 本行分隔线的左起点：一级从轴开始；其余让出圆角，接在主干拐弯后面
  var 分隔线起点: CGFloat {
    层 == 0 ? Theme.脑图.轴x + Theme.间距.s24 : 主干x + Theme.脑图.折角
  }
}

// MARK: - 链接点线 (iOS 18+)

/// 标记链接 run, 给 链接点线 找出来画线。
private struct 链接标: TextAttribute, Hashable {}

/// 自绘链接下面的点线: 系统 underline 的位置跟着字体固定, 这里能决定离文字多远。
@available(iOS 18.0, *)
private struct 链接点线: TextRenderer {
  let 颜色: Color

  func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
    for line in layout {
      for run in line {
        if run[链接标.self] != nil {
          let 框 = run.typographicBounds
          let y = 框.rect.maxY + 1  // 到字母下伸部以下再留 1pt, g 的尾巴不会压线
          var 线 = Path()
          线.move(to: CGPoint(x: 框.rect.minX, y: y))
          线.addLine(to: CGPoint(x: 框.rect.maxX, y: y))
          ctx.stroke(
            线, with: .color(颜色),
            style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [0.1, 2.8]))
        }
        ctx.draw(run)
      }
    }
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