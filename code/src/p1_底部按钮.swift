// ============================================================================
// 【底部按钮条】—— 全交给系统的 toolbar
// ============================================================================
// 从左到右：
//
//     🔍   ✎    +  -  |  x
//
// ✎ = 新建 (square.and.pencil)。后四个是筛选状态，符号和编辑态行首符一致：
// 待办 + / 持续 - / 暂缓 | / 完成 x。
//
// ── 筛选组是一个胶囊 ────────────────────────────────────────────────────
// iOS 26 的规则：**同一条边上相邻的条目会合并成一条玻璃背景**。
// 四个筛选故意装进同一个 ToolbarItem —— 它们是一组状态开关，应该长在
// 同一个胶囊里；也保证系统不会把其中一两个单独收进「···」。
// 动作按钮（搜索/新建）和筛选组之间插 `ToolbarSpacer`，分成两段。
//
// 换成单字符后不再溢出（18 Pro Max / iPhone 17 实测）。
// 千万别自己再画一个「···」菜单 —— 系统已经有一个了，重复做只会打架。
//
// ── 为什么用 ToolbarContent 而不是自己画 View ───────────────────────────
// 自己画 = 把"按钮该长什么样"冻结在我写代码的那天。
// 交给 toolbar = 玻璃材质、浮动方式、间距、点击反馈、溢出收纳，
// 全归系统管，跟着 iOS 版本自动更新。
// ============================================================================

import SwiftUI

struct Bar: ToolbarContent {

  /// 动作由外面（列表v）传进来。这叫"闭包参数" ——
  /// 相当于把"点了我该干嘛"当参数传，好测试也好复用。
  var 筛选: 待办状态? = nil
  var onSearch: () -> Void = {}
  var onNew: () -> Void = {}
  var on筛选: (待办状态?) -> Void = { _ in }

  // 四个筛选平铺。为什么不用 ForEach 循环：
  // `ForEach` 符合 `ToolbarContent` 是 iOS 27 SDK 才加的 API，
  // Xcode 26 / iOS 26 SDK 的 ToolbarContentBuilder 收不了，会编译报错。

  var body: some ToolbarContent {

    // 🏠 回首页 —— 排最前。现在已经在首页了，所以暂时什么都不做。
    //BarButton {
    //    Button {} label: { Image(systemName: "house.fill") }   // SF Symbols: 苹果自带图标库
    //}

    // 🔍 搜索
    底部搜索项(onSearch: onSearch)

    // 新建。用备忘录的写法, 把 + 让给"待办"筛选。
    BarButton {
      Button(action: onNew) {
        Image(systemName: "square.and.pencil").foregroundStyle(Color.white)
      }
      .accessibilityLabel("新建")
    }

    // 四个筛选状态共用一条玻璃胶囊 (同一个 ToolbarItem)。
    // 点选中的再点一次就取消; 全取消 = 全部, 所以不需要 [全部] 按钮。
    BarButton {
      HStack(spacing: 0) {
        符号按钮(.待办)
        符号按钮(.持续)
        符号按钮(.暂缓)
        符号按钮(.完成)
      }
    }
  }

  /// 点选中的再点一次 = 取消; 多选会互相顶掉。
  /// 选中 = 主色 + 圆角底, 常态 = 白色。
  private func 符号按钮(_ 项: 待办状态) -> some View {
    let 选中 = 筛选 == 项
    return Button {
      on筛选(选中 ? nil : 项)
    } label: {
      Text(String(项.符号))
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(选中 ? Theme.accent : Theme.底部胶囊)
        .frame(minWidth: 36, minHeight: 30)
        .background {
          if 选中 {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
              .fill(Theme.accent.opacity(0.20))
          }
        }
        .contentShape(Rectangle())
    }
    .accessibilityLabel("筛选\(项.rawValue)")
    .accessibilityAddTraits(选中 ? .isSelected : [])
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 底部栏的搜索项 —— 列表页和详情页共用
// ────────────────────────────────────────────────────────────────────────────
// `DefaultToolbarItem(kind: .search)` 是 iOS 26 给的系统搜索条目：
// 平时是一个放大镜按钮，点开才展开成输入框贴着键盘（备忘录那套）。
//
// 它必须在 `ToolbarItemGroup` 的外面 —— 它是 ToolbarContent，
// 而 Group 里只收普通 View，塞进去编译不过。
// （iOS 17~25 没这个 API，用手画的放大镜顶上。）
// ────────────────────────────────────────────────────────────────────────────
struct 底部搜索项: ToolbarContent {

  var onSearch: () -> Void = {}

  var body: some ToolbarContent {
    if #available(iOS 26.0, *) {
      DefaultToolbarItem(kind: .search, placement: .bottomBar)
      ToolbarSpacer(.fixed, placement: .bottomBar)
    } else {
      BarButton {
        Button(action: onSearch) { Image(systemName: "magnifyingglass") }
          .accessibilityLabel("搜索")
      }
    }
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 底部条上的一个按钮 = 按钮本体 + 后面跟一个分隔
// ────────────────────────────────────────────────────────────────────────────
// 为什么要包一层：分隔符（ToolbarSpacer）是 **iOS 26 才有的 API**，
// 而我们的最低支持版本是 iOS 17，所以得做版本判断。
// 包一层之后，调用处只写 `BarButton { 任意按钮 }`，不用每个按钮都抄一遍版本判断。
//
// 泛型 `<Label: View>` 就是"这个包装能装任意一种按钮"的意思。
// ────────────────────────────────────────────────────────────────────────────
private struct BarButton<Label: View>: ToolbarContent {

  @ViewBuilder var label: () -> Label

  var body: some ToolbarContent {
    // 白色只染底栏按钮, 别给整页 tint (会漏到详情页的系统控件)
    ToolbarItem(placement: .bottomBar) {
      label()
        .tint(Theme.底部胶囊)
    }
    if #available(iOS 26.0, *) {
      ToolbarSpacer(.fixed, placement: .bottomBar)
    }
  }
}

// ────────────────────────────────────────────────────────────────────────────
// 搜索框平时收成一个按钮 —— 列表页和详情页共用
// ────────────────────────────────────────────────────────────────────────────
// `.searchToolbarBehavior` 是 iOS 26 才加的 API。我们的最低支持版本是 iOS 17，
// 所以在老系统上不能直接调用它，得用 `if #available` 判断。
//
// `ViewModifier` 就是"一段可复用的修饰"：写一次，以后想给别的视图加同样的行为
// 就 `.modifier(MinimizedSearchField())`。这里包它纯粹是为了能塞进版本判断
// （`if #available` 不能直接写在修饰符链中间）。
// ────────────────────────────────────────────────────────────────────────────
struct MinimizedSearchField: ViewModifier {

  func body(content: Content) -> some View {
    if #available(iOS 26.0, *) {
      // minimize = 不用的时候把搜索框收成一个小按钮
      content.searchToolbarBehavior(.minimize)
    } else {
      content  // iOS 17~25 没这个 API，原样返回
    }
  }
}
