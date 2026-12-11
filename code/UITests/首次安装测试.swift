// ============================================================================
// 【首次安装】—— 新设备上没有 diary 目录时, 点 + 要能建目录并落盘
// ============================================================================
// 跑法:
//   xcodebuild test -project Keyios.xcodeproj -scheme Keyios \
//     -destination 'platform=iOS Simulator,id=<UDID>' \
//     -only-testing:KeyiosUITests/首次安装测试
//
// 模拟器的 KEYIOS_DIARY_DIR 允许指向一个还不存在的目录。真机首装时
// iCloud 容器在, 但 Documents/diary 可能没建过, 走的是同一条新建路径。
// ============================================================================

import XCTest

@MainActor
final class 首次安装测试: XCTestCase {

  func test没有日记目录时点加号能新建并落盘() throws {
    continueAfterFailure = false
    let 目录 = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("keyios-首次安装-\(UUID().uuidString)")
    try? FileManager.default.removeItem(at: 目录)
    XCTAssertFalse(FileManager.default.fileExists(atPath: 目录.path))

    let app = XCUIApplication()
    app.launchEnvironment["KEYIOS_DIARY_DIR"] = 目录.path
    app.launchEnvironment["KEYIOS_RESET_PREFS"] = "1"
    app.launch()

    XCTAssertTrue(app.staticTexts["还没有日记"].waitForExistence(timeout: 30), "空状态没出来")
    let 加号 = app.buttons["新建"].firstMatch
    XCTAssertTrue(加号.waitForExistence(timeout: 5), "找不到新建按钮")
    加号.tap()

    // 新建后直接进详情编辑态
    let 输入 = app.textFields.firstMatch
    XCTAssertTrue(输入.waitForExistence(timeout: 15), "没进入新建编辑")
    输入.typeText("first run")
    app.buttons["完成"].firstMatch.tap()

    // 原本不存在的目录应该被建出来, 并且内容落盘
    let 文件们 = try FileManager.default.contentsOfDirectory(atPath: 目录.path)
      .filter { $0.hasSuffix(".dog") }
    XCTAssertEqual(文件们.count, 1, "没写到磁盘: \(文件们)")
    let 文本 = try String(
      contentsOf: 目录.appendingPathComponent(文件们[0]), encoding: .utf8)
    XCTAssertTrue(文本.contains("first run"), "内容没保存: \(文本)")
  }
}
