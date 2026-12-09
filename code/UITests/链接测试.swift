// ============================================================================
// 【链接验证】—— 两端 .dog 显示虚线, 点链接跳目标文件
// ============================================================================
// 跑法:
//   xcodebuild test -project Keyios.xcodeproj -scheme Keyios \
//     -destination 'platform=iOS Simulator,id=<UDID>' \
//     -only-testing:KeyiosUITests/链接测试
// ============================================================================

import XCTest

@MainActor
final class 链接测试: XCTestCase {

  private var app: XCUIApplication!
  private var 目录: URL!

  override func setUp() async throws {
    continueAfterFailure = false
    let 家 = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]
      ?? NSHomeDirectory()
    目录 = URL(fileURLWithPath: 家)
      .appendingPathComponent("tmp/keyios-链接-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: 目录, withIntermediateDirectories: true)

    try """
      10:12 看 裸链.dog
      10:13 看 [被链 笔记.dog]
      10:14 中间 裸链.dog 不算链接
      11:00 普通行
      12:00 缺 没了.dog
      09:00 带图标 裸链.dog done
      08:00 这是一段很长的文字用来测试多行节点换行以后文字和下面那条暗线之间的距离是不是太近了 裸链.dog
      07:00 这是一段很长的文字用来测试多行节点没有链接时文字和下面那条暗线之间的距离会不会太近
      """.write(
        to: 目录.appendingPathComponent("主.dog"), atomically: true, encoding: .utf8)
    try "08:00 裸链内部".write(
      to: 目录.appendingPathComponent("裸链.dog"), atomically: true, encoding: .utf8)
    try "09:00 被链内部".write(
      to: 目录.appendingPathComponent("被链_笔记.dog"), atomically: true, encoding: .utf8)

    app = XCUIApplication()
    app.launchEnvironment["KEYIOS_DIARY_DIR"] = 目录.path
    app.launchEnvironment["KEYIOS_RESET_PREFS"] = "1"
    app.launch()
  }

  override func tearDown() async throws {
    app?.terminate()
    if let 目录 { try? FileManager.default.removeItem(at: 目录) }
  }

  private func 进详情页() {
    // 目标文件自己也会出现在列表里, 用"看 裸链"只点 主.dog 这一篇
    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "看 裸链")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 30), "列表没出来")
    行.tap()
    XCTAssertTrue(
      app.navigationBars["主"].waitForExistence(timeout: 15), "主.dog 没打开")
    sleep(1)
    print("=== 详情页层级 ===\n\(app.debugDescription)")
    let 截图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    截图.name = "详情页链接虚线"
    截图.lifetime = .keepAlways
    add(截图)
  }

  /// 裸链接: 点文字跳目标文件。
  func test点裸链接() {
    进详情页()

    let 链接 = app.links["裸链.dog"].firstMatch
    XCTAssertTrue(链接.waitForExistence(timeout: 5), "没把 .dog 暴露成链接")
    链接.tap()
    sleep(2)

    let 截图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    截图.name = "点链接后"
    截图.lifetime = .keepAlways
    add(截图)

    XCTAssertTrue(
      app.navigationBars["裸链"].waitForExistence(timeout: 10),
      "没跳到裸链.dog")
    let 内部 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "裸链内部")
    ).firstMatch
    XCTAssertTrue(内部.waitForExistence(timeout: 10), "目标文件内容没出来")

    // 点链接不该顺带把本行切进编辑态
    app.navigationBars["裸链"].buttons["BackButton"].tap()
    XCTAssertTrue(app.navigationBars["主"].waitForExistence(timeout: 10), "没返回主")
    XCTAssertEqual(app.textFields.count, 0, "点链接不该进编辑态")
  }

  /// 链接组: 点组内文字跳目标文件 (空格按 _ 还原成磁盘名)。
  func test点链接组() {
    进详情页()

    let 组 = app.links.matching(
      NSPredicate(format: "label CONTAINS %@", "被链 笔记.dog")
    ).firstMatch
    XCTAssertTrue(组.waitForExistence(timeout: 5), "链接组没暴露成链接")
    组.tap()
    sleep(2)

    XCTAssertTrue(
      app.navigationBars["被链_笔记"].waitForExistence(timeout: 10),
      "没跳到被链_笔记.dog")
    let 内部 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "被链内部")
    ).firstMatch
    XCTAssertTrue(内部.waitForExistence(timeout: 10), "目标文件内容没出来")
  }

  /// 目标文件不存在: 弹提示, 不跳进一个错误页。
  func test目标文件不存在() {
    进详情页()

    let 链接 = app.links["没了.dog"].firstMatch
    XCTAssertTrue(链接.waitForExistence(timeout: 5), "缺少目标文件的链接没渲染")
    链接.tap()

    XCTAssertTrue(app.alerts["打不开链接"].waitForExistence(timeout: 5), "没弹提示")
    app.alerts["打不开链接"].buttons["好"].tap()
    XCTAssertTrue(app.navigationBars["主"].exists, "不该跳文件")
  }

  /// 链接行点非链接文字仍然进编辑 —— 不能因为带链接就失去编辑能力。
  func test链接行点别处进编辑() {
    进详情页()

    let 行 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "看 裸链.dog")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到链接行")
    行.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
    sleep(1)

    XCTAssertEqual(app.textFields.count, 1, "点非链接文字应该进编辑态")
    XCTAssertTrue(app.navigationBars["主"].exists, "不该跳文件")
  }

  /// 夹在正文中间的 .dog 不是链接: 点了进编辑, 不会跳文件。
  func test中间dog不算链接() {
    进详情页()

    let 行 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "不算链接")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到中间链接行")
    行.tap()
    sleep(1)

    XCTAssertEqual(app.textFields.count, 1, "点正文应该进编辑态")
    XCTAssertTrue(app.navigationBars["主"].exists, "不该跳文件")
  }
}
