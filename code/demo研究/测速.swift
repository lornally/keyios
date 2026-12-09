import Foundation

// ============================================================================
// 【真机速度探针 demo】—— 一次把"打开详情页"路上的每一步单独计时
// ============================================================================
// 2026-12-09 用它在 iPhone 12 Pro Max 上抓到: 本地 .dog 读 0.1 ms; 未下载的
// 4 KB 文件读一次 1864 ms。所以"点开很慢"要等的是 iCloud 按需下载, 不是解析,
// 也不是 5G 带宽。
//
// 这不是生产代码, 在 src 外面, 不参与编译。要再用一次:
//
//   1. 把本文件拷进 code/src/。
//   2. p0根.swift 的 .task 临时改成:
//        .task {
//          if 测速.开启 { await 测速.跑() } else { await 装载() }
//        }
//      并在 scenePhase 的 onChange 里加上 `!测速.开启` 的判断。
//   3. ./部署/iphone.sh --debug
//   4. 看输出:
//        xcrun devicectl device process launch --device <UDID> --terminate-existing \
//          --console -e '{"KEYIOS_测速":"1","KEYIOS_测速外部":"1"}' cn.isuyu.keyios
//
//      外部冷读要现在 Mac 的 iCloud 容器里放一个文件:
//        ~/Library/Mobile Documents/iCloud~cn~isuyu~keydog/Documents/测速冷读.dog
//      手机会把它当"没下载"从 iCloud 拉, 正好测冷读。用完记得删。
//
//      KEYIOS_测速逐出=1 会额外做"新建文件 -> 等上传 -> 逐出 -> 再读"的实验。
//      上传可能要超过 30 秒, 而且 app 被杀时文件可能留在 iCloud, 用完检查一下。
// ============================================================================

enum 测速 {

  static var 开启: Bool {
    ProcessInfo.processInfo.environment["KEYIOS_测速"] == "1"
  }

  private static var 逐出: Bool {
    ProcessInfo.processInfo.environment["KEYIOS_测速逐出"] == "1"
  }

  private static var 外部冷读: Bool {
    ProcessInfo.processInfo.environment["KEYIOS_测速外部"] == "1"
  }

  static func 跑() async {
    await 日记读取.在后台 { 同步跑() }
  }

  private static func 记(_ 文: String) {
    print("[测速] " + 文)
    fflush(stdout)
  }

  private static func 毫秒(_ 起: Date) -> String {
    String(format: "%.1f ms", Date().timeIntervalSince(起) * 1000)
  }

  private static func 同步跑() {
    记("开始")
    let 管理器 = FileManager.default
    记("ubiquityIdentityToken: \(管理器.ubiquityIdentityToken == nil ? "nil" : "有")")
    网络测试()

    var 起 = Date()
    let 容器 = 管理器.url(forUbiquityContainerIdentifier: 日记读取.容器id)
    记("url(forUbiquityContainerIdentifier:) #1: \(毫秒(起)) -> \(容器?.path ?? "nil")")
    起 = Date()
    _ = 管理器.url(forUbiquityContainerIdentifier: 日记读取.容器id)
    记("url #2: \(毫秒(起))")
    guard let 容器 else { return }

    let 目录 = 容器.appendingPathComponent(日记读取.子路径)
    起 = Date()
    let 全部 =
      (try? 管理器.contentsOfDirectory(
        at: 目录, includingPropertiesForKeys: [.contentModificationDateKey],
        options: [.skipsHiddenFiles])) ?? []
    记("列目录: \(毫秒(起)), \(全部.count) 项")
    let 文件们 = 全部.filter { $0.pathExtension.lowercased() == "dog" }
    记(".dog: \(文件们.count) 篇")

    let 键: Set<URLResourceKey> = [
      .contentModificationDateKey, .ubiquitousItemDownloadingStatusKey,
      .ubiquitousItemIsUploadedKey, .fileSizeKey,
    ]
    let 样本 = Array(文件们.prefix(5)) + (文件们.count > 5 ? [文件们[文件们.count - 1]] : [])
    var 总读 = 0.0
    var 总解析 = 0.0
    for 文件 in 样本 {
      let 名 = 文件.lastPathComponent
      起 = Date()
      let 值 = try? 文件.resourceValues(forKeys: 键)
      let 状 = 值?.ubiquitousItemDownloadingStatus?.rawValue ?? "?"
      记("\(名): stat \(毫秒(起)), 状态=\(状), 本地大小=\(值?.fileSize ?? -1)")

      起 = Date()
      let 文本 = try? String(contentsOf: 文件, encoding: .utf8)
      let 读 = Date().timeIntervalSince(起)
      总读 += 读
      记("  读: \(String(format: "%.1f ms", 读 * 1000)) 成功=\(文本 != nil) 字数=\(文本?.count ?? -1)")

      if let 文本 {
        起 = Date()
        let 结果 = dog解析.解析(文本)
        let 解 = Date().timeIntervalSince(起)
        总解析 += 解
        记("  解析: \(String(format: "%.1f ms", 解 * 1000)) 顶层=\(结果.树.count)")
      }
    }
    记(
      "样本读合计: \(String(format: "%.1f ms", 总读 * 1000)), 解析合计: \(String(format: "%.1f ms", 总解析 * 1000))"
    )

    var 未上传: [String] = []
    var 非Current: [String] = []
    for 文件 in 文件们 {
      let 值 = try? 文件.resourceValues(
        forKeys: [.ubiquitousItemIsUploadedKey, .ubiquitousItemDownloadingStatusKey])
      if 值?.ubiquitousItemIsUploaded != true {
        未上传.append(文件.lastPathComponent)
      }
      if 值?.ubiquitousItemDownloadingStatus != .current {
        非Current.append(文件.lastPathComponent)
      }
    }
    记("未上传: \(未上传.count) 篇 \(未上传.prefix(3))")
    记("非 Current(未下载全): \(非Current.count) 篇 \(非Current.prefix(3))")

    if 外部冷读 { 外部冷读试验(容器: 容器) }
    if 逐出 { 逐出试验(容器: 容器) }
    记("结束")
  }

  private static func 网络测试() {
    let 起 = Date()
    let 信号 = DispatchSemaphore(value: 0)
    var 结果 = "超时"
    let 配置 = URLSessionConfiguration.ephemeral
    配置.timeoutIntervalForRequest = 15
    let 会话 = URLSession(configuration: 配置)
    let 任务 = 会话.dataTask(
      with: URL(string: "https://captive.apple.com/hotspot-detect.html")!
    ) { _, 响应, 错 in
      if let 错 {
        结果 = "失败: \(错.localizedDescription)"
      } else if let 响应 = 响应 as? HTTPURLResponse {
        结果 = "HTTP \(响应.statusCode)"
      } else {
        结果 = "无响应"
      }
      信号.signal()
    }
    任务.resume()
    _ = 信号.wait(timeout: .now() + 20)
    记("网络: \(结果), 用时 \(毫秒(起))")
  }

  /// Mac 那边新建的文件, 在 iPhone 上按需下载要多久。
  private static func 外部冷读试验(容器: URL) {
    let 文件 = 容器.appendingPathComponent("Documents/测速冷读.dog")
    记("等外部文件: \(文件.path)")
    for 秒 in 0..<120 {
      let 值 = try? 文件.resourceValues(
        forKeys: [.ubiquitousItemDownloadingStatusKey, .fileSizeKey])
      if let 值 {
        记(
          "  出现于 \(秒)s: 状态=\(值.ubiquitousItemDownloadingStatus?.rawValue ?? "?"), 大小=\(值.fileSize ?? -1)"
        )
        let 起 = Date()
        let 文本 = try? String(contentsOf: 文件, encoding: .utf8)
        记("  外部冷读: \(毫秒(起)) 成功=\(文本 != nil) 字数=\(文本?.count ?? -1)")
        let 后 = try? 文件.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        记("  读后=\(后?.ubiquitousItemDownloadingStatus?.rawValue ?? "?")")
        return
      }
      if 秒 % 10 == 0 { 记("  还没看到 (\(秒)s)") }
      Thread.sleep(forTimeInterval: 1)
    }
    记("  等不到外部测试文件")
  }

  private static func 逐出试验(容器: URL) {
    let 管理器 = FileManager.default
    let 文件 = 容器.appendingPathComponent("Documents/测速逐出.dog")
    记("逐出试验: 写 \(文件.path)")
    do {
      try "11:11 测速逐出\n".write(to: 文件, atomically: true, encoding: .utf8)
    } catch {
      记("  写失败: \(error)")
      return
    }
    var 上传 = false
    for 秒 in 0..<120 {
      let 值 = try? 文件.resourceValues(forKeys: [
        .ubiquitousItemIsUploadedKey, .ubiquitousItemIsUploadingKey,
        .ubiquitousItemUploadingErrorKey,
      ])
      if 秒 % 10 == 0 {
        记(
          "  等上传 \(秒)s: 已传=\(值?.ubiquitousItemIsUploaded ?? false) 上传中=\(值?.ubiquitousItemIsUploading ?? false) 错误=\(String(describing: 值?.ubiquitousItemUploadingError))"
        )
      }
      if 值?.ubiquitousItemIsUploaded == true {
        上传 = true
        break
      }
      Thread.sleep(forTimeInterval: 1)
    }
    记("  已上传: \(上传)")
    guard 上传 else {
      记("  没上传, 跳过逐出")
      try? 管理器.removeItem(at: 文件)
      return
    }

    do {
      try 管理器.evictUbiquitousItem(at: 文件)
      记("  evict 成功")
    } catch {
      记("  evict 失败: \(error)")
      try? 管理器.removeItem(at: 文件)
      return
    }
    Thread.sleep(forTimeInterval: 1)
    let 值 = try? 文件.resourceValues(
      forKeys: [.ubiquitousItemDownloadingStatusKey, .fileSizeKey])
    记(
      "  逐出后状态=\(值?.ubiquitousItemDownloadingStatus?.rawValue ?? "?"), 本地大小=\(值?.fileSize ?? -1)"
    )

    let 起 = Date()
    let 文本 = try? String(contentsOf: 文件, encoding: .utf8)
    记(
      "  逐出后读: \(String(format: "%.1f ms", Date().timeIntervalSince(起) * 1000)) 成功=\(文本 != nil) 字数=\(文本?.count ?? -1)"
    )
    try? 管理器.removeItem(at: 文件)
    记("  试验文件已删")
  }
}
