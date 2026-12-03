import Foundation

// ============================================================================
// 【删日记】—— 列表页滑动删除用
// ============================================================================

enum 日记删除 {

  struct 错误: Error { let 说明: String }

  static func 删(名: String) async throws {
    try await Task.detached(priority: .userInitiated) {
      guard let 目录 = 日记读取.目录() else {
        throw 错误(说明: "找不到 iCloud 日记目录。")
      }
      let 文件 = 目录.appendingPathComponent(名 + ".dog")
      guard FileManager.default.fileExists(atPath: 文件.path) else {
        throw 错误(说明: "文件已经不在了。")
      }
      try FileManager.default.removeItem(at: 文件)
    }.value
  }
}
