// ============================================================================
// 【写回验证】—— 改内容/折叠/插入, 落盘, 杀掉重开还在
// ============================================================================
// 用临时目录当日记目录 (KEYIOS_DIARY_DIR), 不碰真实 iCloud 数据。
// ============================================================================

import XCTest

@MainActor
final class 写回测试: XCTestCase {

  private var app: XCUIApplication!
  private var 目录: URL!

  override func setUp() async throws {
    continueAfterFailure = false
    let 家 = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]
      ?? NSHomeDirectory()
    目录 = URL(fileURLWithPath: 家)
      .appendingPathComponent("tmp/keyios-写回-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: 目录, withIntermediateDirectories: true)
    try "A\n  B\nC\n".write(
      to: 目录.appendingPathComponent("写回测试.dog"), atomically: true, encoding: .utf8)

    app = XCUIApplication()
    app.launchEnvironment["KEYIOS_DIARY_DIR"] = 目录.path
    app.launch()
  }

  override func tearDown() async throws {
    app?.terminate()
    if let 目录 { try? FileManager.default.removeItem(at: 目录) }
  }

  private func 进详情() {
    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "写回测试")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 30), "列表没出来")
    行.tap()
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15))
  }

  /// 改 B -> B2, 杀掉重开还在。
  func test改内容重开还在() {
    进详情()
    let B = app.staticTexts["B"].firstMatch
    XCTAssertTrue(B.waitForExistence(timeout: 5), "找不到 B")
    B.tap()
    let 框 = app.textFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "没进编辑")
    框.doubleTap()
    框.typeText("B2")
    app.buttons["完成"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["B2"].waitForExistence(timeout: 5), "改完没显示 B2")

    app.terminate()
    app.launch()
    进详情()
    XCTAssertTrue(app.staticTexts["B2"].waitForExistence(timeout: 5), "重开后 B2 没保存")
  }

  /// 改 A -> A2, 返回列表后摘要跟着变。
  func test列表摘要刷新() {
    进详情()
    let A = app.staticTexts["A"].firstMatch
    XCTAssertTrue(A.waitForExistence(timeout: 5), "找不到 A")
    A.tap()
    let 框 = app.textFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "没进编辑")
    框.doubleTap()
    框.typeText("A2")
    app.buttons["完成"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["A2"].waitForExistence(timeout: 5), "改完没显示 A2")

    app.navigationBars.buttons.firstMatch.tap()  // 返回
    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "A2")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 10), "返回列表后摘要没刷新")
  }

  /// 折叠 A, 重开还是折叠的。
  func test折叠重开还在() {
    进详情()
    let 泡 = app.otherElements["折叠"].firstMatch
    XCTAssertTrue(泡.waitForExistence(timeout: 5), "找不到折叠气泡")
    泡.tap()
    XCTAssertFalse(app.staticTexts["B"].waitForExistence(timeout: 3), "折叠后 B 还在")

    app.terminate()
    app.launch()
    进详情()
    XCTAssertFalse(app.staticTexts["B"].waitForExistence(timeout: 3), "重开后折叠没保存")
    XCTAssertTrue(app.otherElements["展开"].firstMatch.waitForExistence(timeout: 3))
  }

  /// 左滑删除 B, 重开不在了。
  func test滑动删除重开还在() {
    进详情()
    let B = app.staticTexts["B"].firstMatch
    XCTAssertTrue(B.waitForExistence(timeout: 5), "找不到 B")
    B.swipeLeft()
    let 删 = app.buttons["删除"].firstMatch
    XCTAssertTrue(删.waitForExistence(timeout: 5), "左滑没出删除")
    删.tap()
    XCTAssertFalse(B.waitForExistence(timeout: 3), "删除后 B 还在")

    app.terminate()
    app.launch()
    进详情()
    XCTAssertFalse(app.staticTexts["B"].waitForExistence(timeout: 3), "重开后 B 又回来了")
  }

  /// 右滑把 C 缩进到 A 下面, 文件里应有缩进。
  func test滑动缩进重开还在() {
    进详情()
    let C = app.staticTexts["C"].firstMatch
    XCTAssertTrue(C.waitForExistence(timeout: 5), "找不到 C")
    C.swipeRight()
    let 缩 = app.buttons["增加缩进"].firstMatch
    XCTAssertTrue(缩.waitForExistence(timeout: 5), "右滑没出增加缩进")
    缩.tap()
    sleep(1)

    let 文件 = 目录.appendingPathComponent("写回测试.dog")
    let 文本 = (try? String(contentsOf: 文件, encoding: .utf8)) ?? ""
    print("=== 文件 ===\n\(文本)")
    XCTAssertTrue(文本.contains("\n  C"), "C 没缩进")

    app.terminate()
    app.launch()
    进详情()
    XCTAssertTrue(app.staticTexts["C"].waitForExistence(timeout: 5), "重开后 C 不见了")
  }

  /// B 下面插一个儿子, 打字, 重开还在。
  func test插入儿子重开还在() {
    进详情()
    let B = app.staticTexts["B"].firstMatch
    XCTAssertTrue(B.waitForExistence(timeout: 5), "找不到 B")
    B.tap()
    let 加 = app.buttons["新建儿子"].firstMatch
    XCTAssertTrue(加.waitForExistence(timeout: 5), "找不到新建儿子")
    加.tap()

    let 框 = app.textFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "新节点没进编辑")
    框.typeText("X")
    app.buttons["完成"].firstMatch.tap()

    let 文件 = 目录.appendingPathComponent("写回测试.dog")
    let 文本 = (try? String(contentsOf: 文件, encoding: .utf8)) ?? ""
    print("=== 文件 ===\n\(文本)")
    XCTAssertTrue(文本.contains("X"), "新节点没写进文件")

    app.terminate()
    app.launch()
    进详情()
    let X = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "X")
    ).firstMatch
    XCTAssertTrue(X.waitForExistence(timeout: 5), "重开后新节点没保存")
  }
}
