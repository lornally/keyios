import Foundation

// ============================================================================
// 【回收站】—— 列表左滑删除的日记先放这里, 可恢复
// ============================================================================
// 位置: 日记目录/.回收站/<UUID>/<原名>.dog
// 点 . 开头所以列表读不到; 不做[清空], 只有恢复。
// ============================================================================

struct 回收项: Identifiable, Sendable {
  let 名: String
  let 文件夹: URL
  let 文件: URL
  let 日期: Date?

  var id: URL { 文件夹 }
}

enum 日记回收站 {

  struct 错误: Error { let 说明: String }

  static func 项们() async -> [回收项] {
    await Task.detached(priority: .userInitiated) { 现在项们() }.value
  }

  static func 恢复(_ 项: 回收项) async throws {
    try await Task.detached(priority: .userInitiated) {
      guard let 目录 = 日记读取.目录() else {
        throw 错误(说明: "找不到 iCloud 日记目录。")
      }
      let 目标 = 目录.appendingPathComponent(项.名 + ".dog")
      guard !FileManager.default.fileExists(atPath: 目标.path) else {
        throw 错误(说明: "原位置已有同名的日记, 先处理它。")
      }
      try FileManager.default.moveItem(at: 项.文件, to: 目标)
      try? FileManager.default.removeItem(at: 项.文件夹)
    }.value
  }

  private static func 现在项们() -> [回收项] {
    guard let 目录 = 日记读取.目录() else { return [] }
    let 回收 = 目录.appendingPathComponent(".回收站", isDirectory: true)
    let 夹们 =
      (try? FileManager.default.contentsOfDirectory(
        at: 回收, includingPropertiesForKeys: [.isDirectoryKey],
        options: [.skipsHiddenFiles])) ?? []

    return 夹们.compactMap { 夹 in
      guard (try? 夹.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
      else { return nil }
      let 文件们 =
        (try? FileManager.default.contentsOfDirectory(
          at: 夹, includingPropertiesForKeys: [.contentModificationDateKey],
          options: [])) ?? []
      guard let 文件 = 文件们.first(where: { $0.pathExtension.lowercased() == "dog" })
      else { return nil }
      let 日期 = (try? 文件.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate
      return 回收项(
        名: 文件.deletingPathExtension().lastPathComponent,
        文件夹: 夹,
        文件: 文件,
        日期: 日期)
    }
    .sorted { ($0.日期 ?? .distantPast) > ($1.日期 ?? .distantPast) }
  }
}
