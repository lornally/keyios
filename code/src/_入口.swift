import SwiftUI  // 为啥要引入? 因为 App / Scene / WindowGroup 这些都是 SwiftUI 给的

@main  // "程序入口在这" —— 整个 app 只能有一个; 文件名无所谓, 苹果只认这个标记
struct KeyiosApp: App {  // App 是个协议(protocol), 这里表示 KeyiosApp 遵守它
  // 这个花括号是结构体的定义体

  init() {
    // UI 测试用: 每次启动回到默认样式/上色, 免得上一个用例污染下一个。
    if ProcessInfo.processInfo.environment["KEYIOS_RESET_PREFS"] == "1" {
      UserDefaults.standard.removeObject(forKey: "脑图样式")
      UserDefaults.standard.removeObject(forKey: "文字同色")
    }
    // UI 测试用: 详情页写回时若退出编辑态, 键盘会收起再弹回.
    // 设了 KEYIOS_EDIT_LOG 就把编辑态切换记进文件, 不设则什么都不做.
    if let 路径 = ProcessInfo.processInfo.environment["KEYIOS_EDIT_LOG"] {
      FileManager.default.createFile(atPath: 路径, contents: nil)
    }
  }

  var body: some Scene {  // body 是 App 协议要求实现的计算属性, 相当于"必须重写的抽象成员"
    // 这个花括号是计算属性的 getter 方法体, 返回值类型是 some Scene
    // some Scene = "某种 Scene", 具体是哪种不用写出来

    WindowGroup {  // WindowGroup 是 SwiftUI 提供的场景类型, 这里创建它的一个匿名实例
      // 这个花括号是尾随闭包, 也就是 WindowGroup 初始化器的 content 参数

      根V()  // 先从 iCloud 目录读出日记表, 再交给列表页
      // 深色在 project.yml 的 INFOPLIST_KEY_UIUserInterfaceStyle 里声明,
      // 启动画面开始就是深色, 页面里不用再各写一遍 .preferredColorScheme(.dark)。
      // 闭包和 body 都只有一条表达式, Swift 允许省略 return, 直接把它当返回值
    }
  }
}

/// UI 测试钩子: 记编辑态切换. 没设 KEYIOS_EDIT_LOG 时什么都不做。
enum 测试编辑日志 {
  private static let 路径 = ProcessInfo.processInfo.environment["KEYIOS_EDIT_LOG"]

  static func 记(_ 行: String) {
    guard let 路径, let 句柄 = FileHandle(forWritingAtPath: 路径) else { return }
    句柄.seekToEndOfFile()
    句柄.write(Data("\(行)\n".utf8))
    try? 句柄.close()
  }
}

// ============================================================================
// 几件可能想知道的事
// ============================================================================
//
// 1. 启动时要做的"读 iCloud"在哪？
//    在 p0根.swift。它先把日记表读出来，再交给 列表v 显示。
//
// 2. 为什么没有 Info.plist？
//    project.yml 里开了 `GENERATE_INFOPLIST_FILE: YES`，Xcode 按构建设置现生成。
//    iCloud 能力写在 src/Keyios.entitlements 里，由 project.yml 引用。
//
// 3. 界面代码在哪？（文件名规则：`pN` = 第 N 页, `fN` = 函数, `_` 开头 = 入口）
//    src/p0根.swift       —— 启动时读日记表，读完交给列表页
//    src/p1列表.swift      —— 日记列表页（唯一做完的页）
//    src/p1列表单行.swift  —— 列表里的"一行"长什么样
//    src/p1_底部按钮.swift —— 底部那条浮动按钮栏
//    src/p2脑图.swift      —— 脑图页（占位）
//    src/f5新建便签.swift  —— 列表 + 新建今天的便签
//    src/f1文件名.swift    —— 文件名缩减（纯函数，无界面）
//    src/f2读日记.swift    —— 遍历 iCloud 目录读日记表（纯函数，无界面）
//    src/d1日记表.swift    —— 日记的数据结构（内存里长什么样）
//    src/t1样例测试数据.swift —— 假数据，只给 #Preview 用
//    src/Theme.swift       —— 配色
// ============================================================================
