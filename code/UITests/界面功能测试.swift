// ============================================================================
// 【界面功能】—— 列表搜索、详情收起/展开
// ============================================================================
// 跑法:
//   xcodebuild test -project Keyios.xcodeproj -scheme Keyios \
//     -destination 'platform=iOS Simulator,id=<UDID>' \
//     -only-testing:KeyiosUITests/界面功能测试
// ============================================================================

import XCTest

@MainActor
final class 界面功能测试: XCTestCase {

  private var app: XCUIApplication!
  private var 目录: URL!

  override func setUp() async throws {
    continueAfterFailure = false
    let 家 = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]
      ?? NSHomeDirectory()
    目录 = URL(fileURLWithPath: 家)
      .appendingPathComponent("tmp/keyios-界面-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: 目录, withIntermediateDirectories: true)
    try """
      10:12 搜索目标 ABC
        ABC 子节点
      """.write(
        to: 目录.appendingPathComponent("搜索.dog"),
        atomically: true, encoding: .utf8)
    try "10:13 另一篇 DEF".write(
      to: 目录.appendingPathComponent("另一篇.dog"),
      atomically: true, encoding: .utf8)
    try "10:14 todo 买牛奶".write(
      to: 目录.appendingPathComponent("甲.dog"), atomically: true, encoding: .utf8)
    try "10:15 ing 写代码".write(
      to: 目录.appendingPathComponent("乙.dog"), atomically: true, encoding: .utf8)
    try "10:16 hold 等一下".write(
      to: 目录.appendingPathComponent("丙.dog"), atomically: true, encoding: .utf8)
    try "10:17 done 干完了".write(
      to: 目录.appendingPathComponent("丁.dog"), atomically: true, encoding: .utf8)

    app = XCUIApplication()
    app.launchEnvironment["KEYIOS_DIARY_DIR"] = 目录.path
    app.launchEnvironment["KEYIOS_RESET_PREFS"] = "1"
    app.launch()
  }

  override func tearDown() async throws {
    app?.terminate()
    if let 目录 { try? FileManager.default.removeItem(at: 目录) }
  }

  func test列表搜索过滤() {
    let 目标 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "搜索目标")
    ).firstMatch
    XCTAssertTrue(目标.waitForExistence(timeout: 30), "列表没出来")

    // iOS 26 是系统 search toolbar item; 老系统是自己的放大镜按钮。
    let 英 = app.buttons["Search"].firstMatch
    let 中 = app.buttons["搜索"].firstMatch
    let 搜索 = 英.waitForExistence(timeout: 3) ? 英 : 中
    XCTAssertTrue(搜索.exists, "找不到搜索按钮")
    搜索.tap()

    let 框 = app.searchFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "搜索框没出来")
    框.typeText("ABC")

    XCTAssertTrue(目标.waitForExistence(timeout: 5), "搜索结果里没有目标行")
    let 另一篇 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "另一篇")
    ).firstMatch
    XCTAssertFalse(另一篇.waitForExistence(timeout: 2), "不匹配的行没被滤掉")
  }

  func test详情收起展开() {
    let 目标 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "搜索目标")
    ).firstMatch
    XCTAssertTrue(目标.waitForExistence(timeout: 30), "列表没出来")
    目标.tap()

    let 子 = app.staticTexts["ABC 子节点"].firstMatch
    XCTAssertTrue(子.waitForExistence(timeout: 15), "详情页没显示子节点")

    let 收起 = app.buttons["收起"].firstMatch
    XCTAssertTrue(收起.waitForExistence(timeout: 5), "找不到收起")
    收起.tap()
    XCTAssertFalse(子.waitForExistence(timeout: 2), "收起后子节点还在")

    let 展开 = app.buttons["展开"].firstMatch
    XCTAssertTrue(展开.waitForExistence(timeout: 5), "找不到展开")
    展开.tap()
    XCTAssertTrue(子.waitForExistence(timeout: 5), "展开后子节点没回来")
  }

  func test四个筛选() {
    let 待办项 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    let 持续项 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "写代码")
    ).firstMatch
    let 暂缓项 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "等一下")
    ).firstMatch
    let 完成项 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "干完了")
    ).firstMatch
    XCTAssertTrue(app.buttons["筛选待办"].waitForExistence(timeout: 30), "底栏没出来")

    // 点符号 = 进入该状态的跨文件汇总; 只出现该状态的条目, 按来源文件分组
    app.buttons["筛选待办"].firstMatch.tap()
    XCTAssertTrue(待办项.waitForExistence(timeout: 5), "待办汇总里没有买牛奶")
    XCTAssertTrue(app.staticTexts["甲"].waitForExistence(timeout: 3), "汇总没按来源文件分组")
    XCTAssertFalse(持续项.waitForExistence(timeout: 2), "待办汇总混进了持续")
    app.buttons["筛选待办"].firstMatch.tap()  // 再点 = 取消

    app.buttons["筛选持续"].firstMatch.tap()
    XCTAssertTrue(持续项.waitForExistence(timeout: 5), "持续汇总里没有写代码")
    XCTAssertFalse(待办项.waitForExistence(timeout: 2), "持续汇总混进了待办")
    app.buttons["筛选持续"].firstMatch.tap()

    app.buttons["筛选暂缓"].firstMatch.tap()
    XCTAssertTrue(暂缓项.waitForExistence(timeout: 5), "暂缓汇总里没有等一下")
    XCTAssertFalse(待办项.waitForExistence(timeout: 2), "暂缓汇总混进了待办")
    app.buttons["筛选暂缓"].firstMatch.tap()

    app.buttons["筛选完成"].firstMatch.tap()
    XCTAssertTrue(完成项.waitForExistence(timeout: 5), "完成汇总里没有干完了")
    XCTAssertFalse(持续项.waitForExistence(timeout: 2), "完成汇总混进了持续")
  }

  /// 汇总点一行: 回到原文定位, 只高亮, 不进编辑 (不能弹键盘)。
  func test汇总点行只定位不编辑() {
    let 筛选 = app.buttons["筛选待办"].firstMatch
    XCTAssertTrue(筛选.waitForExistence(timeout: 30), "底栏没出来")
    筛选.tap()

    let 项 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(项.waitForExistence(timeout: 5), "汇总里没有买牛奶")
    项.tap()

    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), "详情页没打开")
    let 节点 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(节点.waitForExistence(timeout: 5), "详情页没显示目标节点")
    XCTAssertFalse(app.textFields.firstMatch.waitForExistence(timeout: 2), "汇总跳转进了编辑态")
  }
}
