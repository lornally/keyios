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

  /// 汇总页打钩: 完成 ⇄ 待办, 原位改尾缀平词 (todo→done), 不新增第二种标记。
  /// 点完行留在当前汇总里并换成新状态图标; 退出筛选重进才按状态过滤。
  func test汇总打钩写回() throws {
    let 筛选待办 = app.buttons["筛选待办"].firstMatch
    XCTAssertTrue(筛选待办.waitForExistence(timeout: 30), "底栏没出来")
    筛选待办.tap()

    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "待办汇总里没有买牛奶")

    let 勾选 = app.buttons["汇总勾选-甲#0"].firstMatch
    XCTAssertTrue(勾选.waitForExistence(timeout: 5), "找不到汇总里的 checkbox")
    勾选.tap()

    // 写完 = 图标变完成, 但这一行还留在「待办」汇总里。
    XCTAssertTrue(等标签(勾选, "取消完成"), "打钩后图标没变成完成")
    let 文件 = 目录.appendingPathComponent("甲.dog")
    let 文本 = 读(文件)
    XCTAssertTrue(文本.contains("done"), "没原位写成 done: \(文本)")
    XCTAssertFalse(文本.contains("+ "), "不该新增行首符: \(文本)")
    sleep(1)  // 等重读落定; 旧实现会在这之后把行刷掉
    XCTAssertTrue(行.exists, "打钩后买牛奶不该从待办汇总消失")

    // 再点一下: 切回待办, 行仍在原地。
    勾选.tap()
    XCTAssertTrue(等标签(勾选, "标记完成"), "取消完成后图标没变回待办")
    let 回来 = 读(文件)
    XCTAssertTrue(回来.contains("todo"), "取消完成没写回 todo: \(回来)")
    XCTAssertTrue(行.exists, "取消完成后买牛奶不该消失")

    // 再切成完成, 退出筛选; 重开保证读到最新磁盘, 再进完成: 这时才按状态过滤。
    勾选.tap()
    XCTAssertTrue(等标签(勾选, "取消完成"), "第三次点击没变回完成")
    XCTAssertTrue(读(文件).contains("done"), "第三次点击没写回 done")
    筛选待办.tap()
    app.terminate()
    app.launch()
    XCTAssertTrue(app.buttons["筛选完成"].waitForExistence(timeout: 30), "底栏没出来")
    app.buttons["筛选完成"].firstMatch.tap()
    XCTAssertTrue(行.waitForExistence(timeout: 5), "完成汇总里没有买牛奶")

    // 在完成汇总里打钩 = 退回待办; 行同样留在原地, 不消失。
    let 完成勾选 = app.buttons["汇总勾选-甲#0"].firstMatch
    XCTAssertTrue(完成勾选.waitForExistence(timeout: 5), "找不到完成汇总里的 checkbox")
    完成勾选.tap()
    XCTAssertTrue(等标签(完成勾选, "标记完成"), "完成汇总里打钩后图标没变回待办")
    XCTAssertTrue(读(文件).contains("todo"), "完成汇总里取消完成没写回 todo")
    sleep(1)
    XCTAssertTrue(行.exists, "完成汇总里打钩后买牛奶不该消失")
  }

  /// 等控件标签变成指定值 (写回是 Task, 点完不能马上读)。
  private func 等标签(
    _ 元素: XCUIElement, _ 标签: String, timeout: TimeInterval = 5
  ) -> Bool {
    let 止 = Date().addingTimeInterval(timeout)
    repeat {
      if 元素.label == 标签 { return true }
      Thread.sleep(forTimeInterval: 0.05)
    } while Date() < 止
    return false
  }

  private func 读(_ 文件: URL) -> String {
    (try? String(contentsOf: 文件, encoding: .utf8)) ?? ""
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

  /// 从汇总进详情改了状态, 返回汇总要刷新: 行保留, 图标换成新状态;
  /// 再点框时用的是刷新后的状态和原文。
  func test汇总从详情返回刷新() {
    let 筛选 = app.buttons["筛选待办"].firstMatch
    XCTAssertTrue(筛选.waitForExistence(timeout: 30), "底栏没出来")
    筛选.tap()

    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "汇总里没有买牛奶")
    行.tap()
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), "详情页没打开")

    // 详情页进编辑, 用快捷栏把它设成完成。
    let 节点 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(节点.waitForExistence(timeout: 5), "详情页没显示目标节点")
    节点.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "没进编辑")
    let 设完成 = app.buttons["待办状态-完成"]
    XCTAssertTrue(设完成.waitForExistence(timeout: 5), "快捷栏没有完成")
    设完成.tap()
    app.buttons["完成"].firstMatch.tap()  // 提交编辑

    app.navigationBars.buttons.firstMatch.tap()  // 返回汇总
    let 勾选 = app.buttons["汇总勾选-甲#0"].firstMatch
    XCTAssertTrue(勾选.waitForExistence(timeout: 5), "返回后汇总里没有这一条")
    XCTAssertTrue(等标签(勾选, "取消完成"), "返回汇总后状态没刷新")
    XCTAssertTrue(行.waitForExistence(timeout: 5), "状态变了, 行不该从待办汇总消失")

    // 用刷新后的状态/原文再点: 退回待办。
    勾选.tap()
    XCTAssertTrue(等标签(勾选, "标记完成"), "刷新后点框没退回待办")
    XCTAssertTrue(
      读(目录.appendingPathComponent("甲.dog")).contains("todo"), "没写回 todo")
  }

  /// 整行增删后刷新: 不能把占用了旧行号的另一条错误地带进当前状态视图。
  func test汇总整行增删后不认错行() throws {
    try "10:00 别的事\n10:14 todo 结构牛奶\n10:30 ing 别的状态".write(
      to: 目录.appendingPathComponent("结构.dog"), atomically: true, encoding: .utf8)
    app.terminate()
    app.launch()

    let 筛选 = app.buttons["筛选待办"].firstMatch
    XCTAssertTrue(筛选.waitForExistence(timeout: 30), "底栏没出来")
    筛选.tap()

    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "结构牛奶")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "汇总里没有结构牛奶")
    let 勾选 = app.buttons["汇总勾选-结构#1"].firstMatch
    XCTAssertTrue(勾选.waitForExistence(timeout: 5), "找不到结构牛奶的 checkbox")
    勾选.tap()  // 变成完成, 行留在汇总
    XCTAssertTrue(等标签(勾选, "取消完成"), "打钩没生效")

    // 进详情, 删掉上面那一行 —— 结构牛奶的源行从 1 变 0, 「别的状态」占了旧行号 1。
    行.tap()
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), "详情页没打开")
    let 别的事 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "别的事")
    ).firstMatch
    XCTAssertTrue(别的事.waitForExistence(timeout: 5), "详情里没有别的事")
    别的事.swipeLeft()
    let 删 = app.buttons["删除"].firstMatch
    XCTAssertTrue(删.waitForExistence(timeout: 5), "左滑没出删除")
    删.tap()
    sleep(1)
    let 文件 = 目录.appendingPathComponent("结构.dog")
    let 文 = 读(文件)
    XCTAssertEqual(文, "10:14 done 结构牛奶\n10:30 ing 别的状态", "删完文件不对: \(文)")

    app.navigationBars.buttons.firstMatch.tap()  // 返回汇总
    // 没被结构改动的那条照常在。
    let 买牛奶 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(买牛奶.waitForExistence(timeout: 10), "没改动的行不该消失")
    // 旧行号现在被「别的状态」占了; 它没进过汇总, 也不该因为行号巧合被认进来。
    XCTAssertFalse(
      app.cells.buttons.matching(
        NSPredicate(format: "label CONTAINS %@", "别的状态")
      ).firstMatch.waitForExistence(timeout: 2),
      "占用了旧行号的条目被错误保留")
  }
}
