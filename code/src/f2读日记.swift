import Foundation

// 从磁盘读日记表: 遍历目录 -> 每篇整篇解析成树 -> 取前 3 个一级节点当摘要。
//
// 目录在哪里, 见 `目录()`: 真机走 iCloud 容器; 模拟器直接读 Mac 上的那份,
// 免得开发时非要先给模拟器登录 iCloud。
enum 日记读取 {

  /// 和 macOS 版 Keydog 共用的 iCloud 容器 (见 学习/10.13.技术栈选择.md)。
  /// 双端同一个容器 = 同一份日记。
  static let 容器id = "iCloud.cn.isuyu.keydog"

  /// 日记都放在容器的这个子目录下
  static let 子路径 = "Documents/diary"

  // MARK: - 找目录

  /// 日记目录。找不到返回 nil (没登录 iCloud / 没开 iCloud Drive 时会这样)。
  static func 目录() -> URL? {
    #if targetEnvironment(simulator)
      // UI 测试显式指定目录时直接用它; 目录可以还不存在 (新建时会创建),
      // 这样才能测到"首次安装没有 diary 目录"的情况。
      if let 测试 = ProcessInfo.processInfo.environment["KEYIOS_DIARY_DIR"] {
        return URL(fileURLWithPath: 测试)
      }
      // 模拟器里 ubiquity 容器要先在模拟器设置里登录 iCloud 才有;
      // 开发时没必要, 因为模拟器进程能直接读宿主机上的 iCloud Drive 目录。
      // (2026-11-14 实测: 能读到 45 个 .dog 文件)
      if let 宿主 = 宿主目录(), FileManager.default.fileExists(atPath: 宿主.path) {
        return 宿主
      }
    #endif

    // 真机: 系统给的 ubiquity 容器。没登录 iCloud 时返回 nil。
    // 这个调用可能卡一下, 别在主线程调它 (所以读表整体放在后台任务里)。
    return FileManager.default.url(forUbiquityContainerIdentifier: 容器id)?
      .appendingPathComponent(子路径)
  }

  #if targetEnvironment(simulator)
    /// 宿主机 iCloud Drive 里对应容器的目录。
    /// 模拟器会注入 SIMULATOR_HOST_HOME=/Users/xxx (实测);
    /// getpwuid 在模拟器里返回 nil, 不能用。
    private static func 宿主目录() -> URL? {
      guard let 家 = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else {
        return nil
      }
      return URL(fileURLWithPath: 家)
        .appendingPathComponent("Library/Mobile Documents/iCloud~cn~isuyu~keydog")
        .appendingPathComponent(子路径)
    }
  #endif

  // MARK: - 读整张表

  /// 目录里的一个文件: 名字 + 修改时间。
  /// 文件名可能没有日期 (比如 "摩托车"), 列表分组就用修改时间兜底。
  struct 文件项: Sendable {
    let 名: String
    let 修改日: Date?
  }

  /// 读表过程中发生的事。界面收到一件就改一点, 不用等整张表读完。
  enum 读表事件: Sendable {
    /// 目录列完了: 这些文件可以马上画成一行行空壳 (只有名字/日期, 摘要待填)
    case 名单([文件项])
    /// 某一篇读完了: 把摘要和全文检索串填进那一行。
    /// 全文和文件一起带着, 详情页点开时直接解析, 不用再读一次 iCloud。
    case 读到一篇(
      名: String, 摘要: [String], 修改日: Date?, 搜索: String,
      全文: String?, 文件: URL?)
  }

  /// 同步阻塞的读盘放到 GCD 上。Swift 并发的线程池只有几根线程, 几十篇一起等
  /// iCloud 下载会把池子占满; 点开详情页的装载就得排队, 表现成"点开很久才出来"。
  /// GCD 会为阻塞调用补线程, 详情页自己的读能马上开始。
  static func 在后台<T: Sendable>(_ 做: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { 续 in
      DispatchQueue.global(qos: .userInitiated).async {
        续.resume(returning: 做())
      }
    }
  }

  /// 遍历目录, 每个 .dog 整篇读进内存并解析 (日记都很小), 取前 3 个一级节点当摘要。
  ///
  /// 目录由调用方传进来: `url(forUbiquityContainerIdentifier:)` 在真机第一次
  /// 可能要等好几秒 (iCloud 先要把容器认出来), 一次启动只该问一遍。
  ///
  /// 事件 = 边读边报: 先报名单 (行先摆出来), 再一篇一篇报摘要。
  /// 界面因此像 Apple Notes 一样, 不用等全部读完才有东西看。
  ///
  /// 几十篇是一起读的, 不是一篇一篇排队: 第一次打开时每篇可能都要等 iCloud
  /// 下载, 排队的话几十次等待会相加; 一起发出去, 等的时间能叠在一起。
  static func 读表(
    目录: URL, 事件: (@Sendable (读表事件) -> Void)? = nil
  ) async -> [String: 日记] {
    // .skipsHiddenFiles 顺手排掉 .versions(版本目录)和 .DS_Store
    let 全部 =
      (try? FileManager.default.contentsOfDirectory(
        at: 目录, includingPropertiesForKeys: [.contentModificationDateKey],
        options: [.skipsHiddenFiles])) ?? []
    let 文件们 = 全部.filter { $0.pathExtension.lowercased() == "dog" }
    let 项们 = 文件们.map {
      文件项(
        名: $0.deletingPathExtension().lastPathComponent,
        修改日: 修改日(of: $0))
    }

    // 名单先给出去: 界面可以先把所有行摆出来, 摘要慢慢填
    事件?(.名单(项们))

    var 表: [String: 日记] = [:]
    表.reserveCapacity(文件们.count)

    // 子任务只负责"读一篇 -> 算摘要和检索串"; 往表里放仍在当前任务做, 不用加锁。
    await withTaskGroup(
      of: (名: String, 摘要: [String], 修改日: Date?, 搜索: String, 全文: String?, 文件: URL?).self
    ) { 组 in
      for (文件, 项) in zip(文件们, 项们) {
        组.addTask {
          // 读不出来(还没从 iCloud 下载下来/编码不对)也照样收录, 摘要空着 ——
          // 不然一篇没下载的日记会从列表里消失, 用户以为丢了。
          // 读盘放 GCD: 这一下可能要等 iCloud 下载, 不能占着 Swift 并发池。
          let 读起 = Date()
          let 文本 = await 日记读取.在后台 {
            try? String(contentsOf: 文件, encoding: .utf8)
          }
          打点.慢("读 \(项.名)", 读起)
          let 值 = 文本.map { dog解析.解析($0) }
          return (项.名, 值.map(摘要) ?? [], 项.修改日, 值.map(搜索) ?? "", 文本, 文件)
        }
      }

      // 谁先读完谁先报, 所以列表是一行一行填出来的
      for await (名, 摘要, 修改日, 搜索, 全文, 文件) in 组 {
        表[名] = 日记(
          文件名: 名, 摘要: 摘要, 修改日: 修改日, 搜索: 搜索, 全文: 全文, 文件: 文件)
        事件?(
          .读到一篇(
            名: 名, 摘要: 摘要, 修改日: 修改日, 搜索: 搜索, 全文: 全文, 文件: 文件))
      }
    }
    return 表
  }

  /// 文件的最后修改时间。iCloud 占位文件也有这份本地元数据。
  private static func 修改日(of 文件: URL) -> Date? {
    (try? 文件.resourceValues(forKeys: [.contentModificationDateKey]))?
      .contentModificationDate
  }

  // MARK: - 取摘要

  /// 前 3 个一级节点, 每条 = 「时间 正文 图标」。
  /// 树和详情页共用 dog解析 —— 原来这里另有一套只取头部的浅解析, 规则重复, 删了。
  static func 摘要(_ 文本: String) -> [String] {
    摘要(dog解析.解析(文本))
  }

  static func 摘要(_ 值: dog解析.结果) -> [String] {
    值.树.prefix(3).map { 节点 in
      [节点.时间, 节点.正文, 节点.图标]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
        .joined(separator: " ")
        .replacingOccurrences(of: "\n", with: " ")
    }
  }

  /// 全文检索串: 所有节点的时间/正文/图标/待办状态拼起来。
  /// 摘要里剥掉状态词 (P1), 所以筛选/搜索要在这里补回状态词、规范框词和平词。
  static func 搜索(_ 值: dog解析.结果) -> String {
    var 词: [String] = []
    func 收(_ 列: [脑图节点]) {
      for 节点 in 列 {
        词.append(
          [
            节点.时间, 节点.正文, 节点.图标, 节点.待办?.rawValue,
            节点.待办?.规范词, 节点.待办?.行动词,
          ]
          .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " "))
        收(节点.子)
      }
    }
    收(值.树)
    return 词.joined(separator: " ").replacingOccurrences(of: "\n", with: " ")
  }
}
