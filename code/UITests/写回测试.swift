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
    app.launchEnvironment["KEYIOS_RESET_PREFS"] = "1"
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

  private func 读文件() -> String {
    let 文件 = 目录.appendingPathComponent("写回测试.dog")
    return (try? String(contentsOf: 文件, encoding: .utf8)) ?? ""
  }

  private func 换文件(_ 内容: String) {
    let 文件 = 目录.appendingPathComponent("写回测试.dog")
    try? 内容.write(to: 文件, atomically: true, encoding: .utf8)
    app.terminate()
    app.launch()
  }

  private func 今天文件名() -> String {
    let 历 = Calendar.current
    let 日 = Date()
    return String(
      format: "%02d-%02d-%02d_日记",
      历.component(.year, from: 日) % 100,
      历.component(.month, from: 日),
      历.component(.day, from: 日))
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

  /// 详情页底栏的按钮: 行里也有同名的"列表"待办按钮, 用 y 坐标取底部那个。
  private func 底栏(_ 名称: String) -> XCUIElement? {
    app.buttons.matching(NSPredicate(format: "label == %@", 名称))
      .allElementsBoundByIndex.first { $0.frame.minY > 500 }
  }

  /// 样式和上色记住上次选择。
  func test样式和上色记住() {
    进详情()
    XCTAssertTrue(app.staticTexts["A"].waitForExistence(timeout: 10), "详情内容没出来")
    guard let 列表 = 底栏("列表"), let 上色 = 底栏("上色") else {
      XCTFail("找不到底栏按钮")
      return
    }
    列表.tap()
    上色.tap()
    XCTAssertTrue(列表.isSelected, "列表样式没选中")
    XCTAssertFalse(上色.isSelected, "上色没关")

    app.terminate()
    app.launchEnvironment["KEYIOS_RESET_PREFS"] = "0"
    app.launch()
    进详情()
    XCTAssertTrue(app.staticTexts["A"].waitForExistence(timeout: 10), "重开后详情没出来")
    guard let 列表2 = 底栏("列表"), let 上色2 = 底栏("上色") else {
      XCTFail("重开后找不到底栏按钮")
      return
    }
    XCTAssertTrue(列表2.isSelected, "重开后样式没记住")
    XCTAssertFalse(上色2.isSelected, "重开后上色没记住")
  }

  /// 详情页搜索: 出结果, 点结果清搜索并回到节点。
  func test详情搜索跳回节点() {
    进详情()
    // 等详情内容出来, 别在推入动画里点到列表页残留的搜索钮。
    XCTAssertTrue(app.staticTexts["A"].waitForExistence(timeout: 10), "详情内容没出来")
    // 和列表页一样: 平时是底栏的放大镜按钮, 点开才是输入框。
    let 英 = app.buttons["Search"].firstMatch
    let 中 = app.buttons["搜索"].firstMatch
    let 按钮 = 英.waitForExistence(timeout: 3) ? 英 : 中
    XCTAssertTrue(按钮.exists, "详情页没有搜索按钮")
    按钮.tap()

    let 搜 = app.searchFields.firstMatch
    XCTAssertTrue(搜.waitForExistence(timeout: 5), "详情页搜索框没出来")
    搜.typeText("B")

    let 结果 = app.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "B")
    ).firstMatch
    XCTAssertTrue(结果.waitForExistence(timeout: 5), "没有搜索结果")
    结果.tap()
    XCTAssertTrue(app.staticTexts["B"].waitForExistence(timeout: 5), "点结果没回到节点")
  }

  /// 底部待办筛选: 跨文件汇总, 只出现有 todo 的条目; 再点回到日记列表。
  func test底部筛选() {
    let 带 = 目录.appendingPathComponent("带待办.dog")
    try? "todo 买牛奶\n".write(to: 带, atomically: true, encoding: .utf8)
    app.terminate()
    app.launch()

    let 写回行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "写回测试")
    ).firstMatch
    XCTAssertTrue(写回行.waitForExistence(timeout: 30), "列表没出来")

    app.buttons["筛选待办"].firstMatch.tap()
    let 买牛奶 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "买牛奶")
    ).firstMatch
    XCTAssertTrue(买牛奶.waitForExistence(timeout: 5), "待办汇总里没有买牛奶")
    XCTAssertTrue(app.staticTexts["带待办"].waitForExistence(timeout: 3), "汇总没按来源文件分组")
    // 没有待办条目的日记不该出现在汇总里
    XCTAssertFalse(app.staticTexts["写回测试"].waitForExistence(timeout: 2), "空日记进了汇总")

    app.buttons["筛选待办"].firstMatch.tap()  // 再点一次 = 取消
    XCTAssertTrue(写回行.waitForExistence(timeout: 5), "再点待办没回到日记列表")
  }

  /// 左滑删除 -> 回收站 -> 恢复, 文件回来了。
  func test回收站恢复() {
    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "写回测试")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 30), "列表没出来")
    行.swipeLeft()
    let 删 = app.buttons["删除"].firstMatch
    XCTAssertTrue(删.waitForExistence(timeout: 5), "左滑没出删除")
    删.tap()
    let 确认 = app.alerts.firstMatch
    XCTAssertTrue(确认.waitForExistence(timeout: 5), "没弹确认")
    确认.buttons["删除"].tap()
    XCTAssertFalse(行.waitForExistence(timeout: 5), "删完行还在")

    print("=== 列表按钮 ===")
    print(app.buttons.allElementsBoundByIndex.map(\.label))
    // 回收站已经挪到右上角气泡, 不再在底栏 ··· 里。
    let 回收 = app.buttons["回收站"].firstMatch
    XCTAssertTrue(回收.waitForExistence(timeout: 5), "右上角没有回收站气泡")
    回收.tap()

    let 恢复 = app.buttons["恢复"].firstMatch
    XCTAssertTrue(恢复.waitForExistence(timeout: 5), "回收站里没有恢复")
    恢复.tap()
    let 关闭 = app.buttons["关闭"].firstMatch
    XCTAssertTrue(关闭.waitForExistence(timeout: 5), "找不到关闭")
    关闭.tap()

    XCTAssertTrue(行.waitForExistence(timeout: 10), "恢复后列表没回来")
    let 文件 = 目录.appendingPathComponent("写回测试.dog")
    XCTAssertTrue(FileManager.default.fileExists(atPath: 文件.path), "文件没恢复")
  }

  /// 列表左滑删整篇 .dog, 确认后文件没了。
  func test列表滑动删除文件() {
    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "写回测试")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 30), "列表没出来")
    行.swipeLeft()
    let 删 = app.buttons["删除"].firstMatch
    XCTAssertTrue(删.waitForExistence(timeout: 5), "左滑没出删除")
    删.tap()

    let 确认 = app.alerts.firstMatch
    XCTAssertTrue(确认.waitForExistence(timeout: 5), "没弹确认")
    确认.buttons["删除"].tap()

    XCTAssertFalse(行.waitForExistence(timeout: 5), "删完行还在")
    let 文件 = 目录.appendingPathComponent("写回测试.dog")
    XCTAssertFalse(FileManager.default.fileExists(atPath: 文件.path), "文件没删掉")
  }

  /// 本周块不要"本周"标题。
  func test列表没有本周标题() {
    let 行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "写回测试")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 30), "列表没出来")
    XCTAssertFalse(app.staticTexts["本周"].exists, "本周标题还在")
  }

  /// 空目录: 不报错, 给内置样例, + 能直接新建今天。
  func test空目录给样例和新建() {
    try? FileManager.default.removeItem(at: 目录.appendingPathComponent("写回测试.dog"))
    app.terminate()
    app.launch()

    XCTAssertTrue(
      app.staticTexts["还没有日记"].waitForExistence(timeout: 30), "空目录没显示样例")
    XCTAssertTrue(
      app.staticTexts.matching(
        NSPredicate(format: "label CONTAINS %@", "买菜")
      ).firstMatch.waitForExistence(timeout: 5),
      "样例没显示")

    app.buttons["新建"].firstMatch.tap()
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), "新建没进详情")
    let 框 = app.textFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "新便签没进编辑")
    框.typeText("NEW")
    app.buttons["完成"].firstMatch.tap()
    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(
      app.cells.buttons.matching(
        NSPredicate(format: "label CONTAINS %@", "今天")
      ).firstMatch.waitForExistence(timeout: 10),
      "新建后列表没刷新")
  }

  /// 列表 + 新建: 今天的日记很长时, 也要滚到末尾的新节点并聚焦。
  func test加号新建滚到新节点() {
    let 名 = 今天文件名()
    let 长文 = (0..<40).map { "节点\($0)" }.joined(separator: "\n") + "\n"
    try? 长文.write(
      to: 目录.appendingPathComponent(名 + ".dog"), atomically: true, encoding: .utf8)
    try? FileManager.default.removeItem(at: 目录.appendingPathComponent("写回测试.dog"))
    app.terminate()
    app.launch()

    app.buttons["新建"].firstMatch.tap()
    let 框 = app.textFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 15), "新节点没进编辑")
    XCTAssertTrue(框.isHittable, "新节点没滚进可视区")
    框.typeText("NEW")
    app.buttons["完成"].firstMatch.tap()

    let 文件 = 目录.appendingPathComponent(名 + ".dog")
    let 文本 = (try? String(contentsOf: 文件, encoding: .utf8)) ?? ""
    XCTAssertTrue(文本.contains("NEW"), "新节点没写进文件")
  }

  /// 列表 + 新建今天的便签: 建文件/追加节点, 直接进编辑, 列表刷新。
  func test加号新建今天重开还在() {
    app.buttons["新建"].firstMatch.tap()
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15), "没进详情")
    let 框 = app.textFields.firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "新便签没进编辑")
    框.typeText("NEW")
    app.buttons["完成"].firstMatch.tap()

    let 文件们 =
      (try? FileManager.default.contentsOfDirectory(
        at: 目录, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "dog" } ?? []
    guard let 今天 = 文件们.first(where: { $0.lastPathComponent != "写回测试.dog" }) else {
      return XCTFail("没建今天的 .dog")
    }
    XCTAssertTrue(今天.lastPathComponent.contains("_日记"))
    let 文本 = (try? String(contentsOf: 今天, encoding: .utf8)) ?? ""
    print("=== 今天的文件 ===\n\(文本)")
    XCTAssertTrue(文本.contains("NEW"), "新便签没写进文件")

    app.navigationBars.buttons.firstMatch.tap()  // 返回列表
    let 今天行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "今天")
    ).firstMatch
    XCTAssertTrue(今天行.waitForExistence(timeout: 10), "返回列表后今天没刷新出来")

    app.terminate()
    app.launch()
    XCTAssertTrue(
      app.cells.buttons.matching(
        NSPredicate(format: "label CONTAINS %@", "今天")
      ).firstMatch.waitForExistence(timeout: 30),
      "重开后今天的日记不在了")
  }

  /// 进编辑临时展开折叠节点, 不动文件; 退出后恢复。
  func test编辑临时展开不改文件() {
    换文件("●A\n  B\nC\n")
    进详情()
    XCTAssertFalse(app.staticTexts["B"].waitForExistence(timeout: 1), "折叠时 B 不该显示")
    let A = app.staticTexts["A"].firstMatch
    XCTAssertTrue(A.waitForExistence(timeout: 5), "找不到 A")
    // 点文字左侧, 别点到行尾的 +N 折叠徽
    A.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
    XCTAssertTrue(app.staticTexts["B"].waitForExistence(timeout: 3), "进编辑要临时展开 B")
    XCTAssertTrue(读文件().hasPrefix("●A"), "进编辑不该改文件")
    app.buttons["完成"].firstMatch.tap()
    XCTAssertFalse(app.staticTexts["B"].waitForExistence(timeout: 3), "退出编辑要恢复折叠")
    XCTAssertTrue(读文件().hasPrefix("●A"))
  }

  /// 编辑态缩进当前行: 写回, 还在编辑, 能接着改字。
  func test编辑态缩进保持编辑() {
    进详情()
    let C = app.staticTexts["C"].firstMatch
    XCTAssertTrue(C.waitForExistence(timeout: 5), "找不到 C")
    C.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "没进编辑")
    let 缩 = app.buttons["增加缩进"].firstMatch
    XCTAssertTrue(缩.waitForExistence(timeout: 5), "找不到增加缩进")
    缩.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "缩进后退出编辑了")
    XCTAssertTrue(读文件().contains("\n  C"), "缩进没写回")

    let 框 = app.textFields.firstMatch
    框.doubleTap()
    框.typeText("C2")
    app.buttons["完成"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["C2"].waitForExistence(timeout: 5))
  }

  /// 编辑态藏起折叠入口: 编辑行必须展开, 折叠等退出再做。
  func test编辑态没有折叠入口() {
    进详情()
    let C = app.staticTexts["C"].firstMatch
    XCTAssertTrue(C.waitForExistence(timeout: 5), "找不到 C")
    C.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "没进编辑")
    XCTAssertFalse(app.otherElements["折叠"].exists, "编辑态不该有折叠气泡")
    XCTAssertFalse(app.otherElements["展开"].exists, "编辑态不该有折叠气泡")
    app.buttons["完成"].firstMatch.tap()
    XCTAssertTrue(
      app.otherElements["折叠"].firstMatch.waitForExistence(timeout: 5),
      "退出编辑后折叠入口回来")
  }
}
