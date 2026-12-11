import Foundation

// ============================================================================
// 【新建今天的便签】—— 列表页 `+` 用
// ============================================================================
// 今天已有 .dog: 在最后一条一级节点之后追加一条 (HH:mm 前缀)。
// 今天没有: 建一个只有这一行的 .dog。
// 返回文件名和新节点行号, 详情页据此直接进编辑。
// ============================================================================

enum 新建便签 {

  struct 错误: Error { let 说明: String }

  static func 今天() async throws -> (文件名: String, 行: Int, 文件: URL, 文本: String) {
    try await Task.detached(priority: .userInitiated) {
      try 现在()
    }.value
  }

  private static func 现在() throws -> (文件名: String, 行: Int, 文件: URL, 文本: String) {
    guard let 目录 = 日记读取.目录() else {
      throw 错误(说明: "找不到 iCloud 日记目录。")
    }
    // 首次安装时 diary 目录还不存在（Mac 版没在这台设备上建过），写入前先建。
    try FileManager.default.createDirectory(at: 目录, withIntermediateDirectories: true)
    let 名 = 今天文件名()
    let 文件 = 目录.appendingPathComponent(名 + ".dog")
    let 时间 = 当前时间()

    guard FileManager.default.fileExists(atPath: 文件.path) else {
      try dog写回.写(时间, 到: 文件)
      return (名, 0, 文件, 时间)
    }

    guard let 原文 = try? String(contentsOf: 文件, encoding: .utf8) else {
      throw 错误(说明: "读不到今天的日记, 可能还没从 iCloud 下载下来。")
    }
    let 结果: (文本: String, 行: Int)
    if let 最后 = dog解析.解析(原文).树.last, let 行 = 最后.源行 {
      guard let 插 = dog写回.插入(原文, 目标行: 行, 当儿子: false, 内容: 时间)
      else { throw 错误(说明: "今天这篇里插不进新节点。") }
      结果 = 插
    } else {
      guard let 插 = dog写回.插入首行(原文, 内容: 时间) else {
        throw 错误(说明: "今天这篇里插不进第一行。")
      }
      结果 = 插
    }
    try dog写回.写(结果.文本, 到: 文件)
    return (名, 结果.行, 文件, 结果.文本)
  }

  private static func 今天文件名(_ 日: Date = Date(), 历: Calendar = .current) -> String {
    String(
      format: "%02d-%02d-%02d_日记",
      历.component(.year, from: 日) % 100,
      历.component(.month, from: 日),
      历.component(.day, from: 日))
  }

  private static func 当前时间() -> String {
    let 格式 = DateFormatter()
    格式.dateFormat = "HH:mm"
    return 格式.string(from: Date())
  }
}
