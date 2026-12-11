// ============================================================================
// 【模拟器手势验证】—— XCUITest 往模拟器里注入真实触摸事件
// ============================================================================
// 为什么需要这个 target:
//   simctl 只能装 app / 截图 / 启动, 不能注入触摸。想验证拖动、滑动、长按,
//   必须用 XCUITest —— 它在模拟器内部合成触摸, 走的是系统手势识别器,
//   和手指操作同一条路径, 不是绕过 UI 直接改数据。
//
// 跑法:
//   xcodebuild test -project Keyios.xcodeproj -scheme Keyios \
//     -destination 'platform=iOS Simulator,id=<UDID>' \
//     -only-testing:KeyiosUITests/交互测试
//
// 用例:
//   test拖动和滑动 —— 进详情页, 上滑/下滑, 再把"首页列表信息精简"
//   长按拖进"10:12 待办"(合法目标; 拖进自己的子树会被正确拒绝)。
//   在目标上方停留 3 秒, 方便宿主机 simctl 截图看落点反馈;
//   结束后对比两行的位置, 打印拖放有没有生效。
// ============================================================================

import XCTest

@MainActor
final class 交互测试: XCTestCase {

  private var app: XCUIApplication!
  private var 目录: URL!

  override func setUp() async throws {
    continueAfterFailure = false
    // 用临时目录, 别让手势测试改到真实 iCloud 日记。
    let 家 = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]
      ?? NSHomeDirectory()
    目录 = URL(fileURLWithPath: 家)
      .appendingPathComponent("tmp/keyios-交互-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: 目录, withIntermediateDirectories: true)
    try """
      10:12 要做的事情
        上一行
        建个规则
        摘要里面如果位置不够
        首页列表信息精简
      10:13 买菜 todo
      """.write(
        to: 目录.appendingPathComponent("交互测试.dog"), atomically: true, encoding: .utf8)

    app = XCUIApplication()
    app.launchEnvironment["KEYIOS_DIARY_DIR"] = 目录.path
    app.launchEnvironment["KEYIOS_RESET_PREFS"] = "1"
    app.launch()
  }

  override func tearDown() async throws {
    app?.terminate()
    if let 目录 { try? FileManager.default.removeItem(at: 目录) }
  }

  /// 进详情页: 等列表出来 -> 点摘要含"要做的事情"的那篇 -> 等导航栏。
  /// 注意不能点 cells.firstMatch: 那是分组标题的 cell, 点不动。
  /// 日记行的 cell 里包着一个按钮, 所以用 cells.buttons 定位。
  private func 进详情页() -> XCUIElementQuery {
    let 目标行 = app.cells.buttons.matching(
      NSPredicate(format: "label CONTAINS %@", "要做的事情")
    ).firstMatch
    XCTAssertTrue(目标行.waitForExistence(timeout: 30), "列表 30 秒没出来")
    print("=== 列表页层级 ===\n\(app.debugDescription)")
    目标行.tap()
    sleep(3)
    print("=== 点击后层级 ===\n\(app.debugDescription)")
    let 截图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    截图.name = "点击第一行后"
    截图.lifetime = .keepAlways
    add(截图)
    XCTAssertTrue(
      app.navigationBars.firstMatch.waitForExistence(timeout: 15), "详情页没出来")
    sleep(1)
    return app.cells
  }

  /// 点行文字进入单行编辑: 应该只有当前行变成 TextField, 其他行保持展示。
  func test进入单行编辑() {
    _ = 进详情页()
    let 目标 = app.cells.staticTexts.firstMatch
    XCTAssertTrue(目标.waitForExistence(timeout: 5), "找不到要编辑的行")
    目标.tap()
    sleep(2)
    print("=== 编辑态层级 ===\n\(app.debugDescription)")
    XCTAssertEqual(app.textFields.count, 1, "应该只有当前行是 TextField")

    let 截图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    截图.name = "单行编辑"
    截图.lifetime = .keepAlways
    add(截图)
  }

  /// 左二待办框: 点一下循环一次状态, 每下都写回 .dog。
  func test待办框循环和落盘() throws {
    _ = 进详情页()
    let 文件 = 目录.appendingPathComponent("交互测试.dog")

    let 行 = app.cells.containing(
      NSPredicate(format: "label CONTAINS %@", "要做的事情")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到要做的事情")
    var 框 = 行.buttons["列表"].firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "找不到待办框")

    let 期望 = [("待办", "+"), ("持续", "-"), ("暂缓", "|"), ("完成", "x")]
    for (状态, 符) in 期望 {
      框.tap()
      XCTAssertTrue(行.buttons[状态].waitForExistence(timeout: 5), "点完应该是\(状态)")
      if 状态 == "待办" {
        let 图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        图.name = "待办框-待办"
        图.lifetime = .keepAlways
        add(图)
      }
      let 文本 = try String(contentsOf: 文件, encoding: .utf8)
      XCTAssertTrue(文本.contains("\(符) 10:12 要做的事情"), "\(状态)没写回: \(文本)")
      框 = 行.buttons[状态].firstMatch
    }

    // 第五下: 完成 → 列表, 行首符号删掉。
    框.tap()
    XCTAssertTrue(行.buttons["列表"].waitForExistence(timeout: 5), "第五下应回到列表")
    let 文本 = try String(contentsOf: 文件, encoding: .utf8)
    for 符 in ["+", "-", "|", "x"] {
      XCTAssertFalse(文本.contains("\(符) 10:12 要做的事情"), "列表状态不该残留 \(符): \(文本)")
    }
    XCTAssertTrue(文本.hasPrefix("10:12 要做的事情\n"), "没还原成正文: \(文本)")

    // 列表样式也要有左二待办框。
    框 = 行.buttons["列表"].firstMatch
    框.tap()
    XCTAssertTrue(行.buttons["待办"].waitForExistence(timeout: 5))
    let 样式 = app.buttons.matching(
      NSPredicate(format: "label == %@", "列表")
    ).allElementsBoundByIndex.first { $0.frame.minY > 500 }
    XCTAssertNotNil(样式, "找不到底部的列表样式按钮")
    样式?.tap()
    XCTAssertTrue(行.buttons["待办"].waitForExistence(timeout: 5), "列表样式丢了待办框")
    let 图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    图.name = "待办框-列表样式"
    图.lifetime = .keepAlways
    add(图)

    // 重开 app: 状态从磁盘读回来。
    app.terminate()
    app.launch()
    _ = 进详情页()
    let 重开行 = app.cells.containing(
      NSPredicate(format: "label CONTAINS %@", "要做的事情")
    ).firstMatch
    XCTAssertTrue(
      重开行.buttons["待办"].waitForExistence(timeout: 5), "重开后待办状态丢了")
  }

  /// 平词 todo 也显示成左二待办框; 点击原位换平词, 不写成行首符。
  func test平词也是待办框() throws {
    _ = 进详情页()
    let 文件 = 目录.appendingPathComponent("交互测试.dog")

    let 行 = app.cells.containing(
      NSPredicate(format: "label CONTAINS %@", "买菜")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到买菜")
    var 框 = 行.buttons["待办"].firstMatch
    XCTAssertTrue(框.waitForExistence(timeout: 5), "平词没有落成待办框")

    for (状态, 词) in [("持续", "ing"), ("暂缓", "hold"), ("完成", "done")] {
      框.tap()
      XCTAssertTrue(行.buttons[状态].waitForExistence(timeout: 5), "点完应该是\(状态)")
      let 文本 = try String(contentsOf: 文件, encoding: .utf8)
      XCTAssertTrue(文本.contains("10:13 买菜 \(词)"), "平词没原位写回: \(文本)")
      XCTAssertFalse(文本.contains("+ 10:13 买菜"), "不该转成行首符: \(文本)")
      框 = 行.buttons[状态].firstMatch
    }

    // 第四下: 完成 → 列表, 平词删掉。
    框.tap()
    XCTAssertTrue(行.buttons["列表"].waitForExistence(timeout: 5))
    let 文本 = try String(contentsOf: 文件, encoding: .utf8)
    XCTAssertTrue(文本.hasSuffix("\n10:13 买菜"), "没还原成正文: \(文本)")
  }

  /// 键盘快捷栏四个状态按钮: 直接替换, 不追加。
  func test快捷栏设待办() throws {
    _ = 进详情页()
    let 文件 = 目录.appendingPathComponent("交互测试.dog")
    let 行文本 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "要做的事情")
    ).firstMatch
    XCTAssertTrue(行文本.waitForExistence(timeout: 5))
    行文本.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "没进编辑")

    let 持续 = app.buttons["待办状态-持续"]
    XCTAssertTrue(持续.waitForExistence(timeout: 5), "快捷栏没有持续")
    持续.tap()
    var 盘 = try String(contentsOf: 文件, encoding: .utf8)
    XCTAssertTrue(盘.contains("- 10:12 要做的事情"), 盘)
    let 图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    图.name = "快捷栏状态按钮"
    图.lifetime = .keepAlways
    add(图)

    let 待办 = app.buttons["待办状态-待办"]
    待办.tap()
    待办.tap()
    盘 = try String(contentsOf: 文件, encoding: .utf8)
    XCTAssertEqual(
      盘.components(separatedBy: "+ 10:12 要做的事情").count - 1, 1,
      "连点不能追加: \(盘)")

    app.buttons["待办状态-暂缓"].tap()
    盘 = try String(contentsOf: 文件, encoding: .utf8)
    XCTAssertTrue(盘.contains("| 10:12 要做的事情"), 盘)

    app.buttons["待办状态-完成"].tap()
    盘 = try String(contentsOf: 文件, encoding: .utf8)
    XCTAssertTrue(盘.contains("x 10:12 要做的事情"), 盘)
  }

  /// 编辑行不能被键盘上方的快捷栏盖住: 长文档滚到底, 编辑最后一行, 行底要高于快捷栏。
  func test编辑行不被快捷栏盖住() throws {
    // 加长文档, 让最后一行只能停在列表底部。
    let 文件 = 目录.appendingPathComponent("交互测试.dog")
    var 文 = try String(contentsOf: 文件, encoding: .utf8)
    for i in 1...20 { 文 += "\n第\(i)行" }
    try 文.write(to: 文件, atomically: true, encoding: .utf8)
    app.terminate()
    app.launch()

    _ = 进详情页()
    let 行 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "第20行")
    ).firstMatch
    var 次数 = 0
    while !行.isHittable, 次数 < 10 {
      app.swipeUp()
      次数 += 1
    }
    XCTAssertTrue(行.isHittable, "滚不到最后一行")
    app.swipeUp()  // 再滑一下到底, 别让最后一行卡在屏幕边缘
    sleep(1)

    行.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "没进编辑")
    sleep(1)
    XCTAssertTrue(app.keyboards.firstMatch.exists, "键盘没弹出")
    let 行底 = app.textFields.firstMatch.frame.maxY
    let 栏顶 = app.buttons["完成"].frame.minY
    XCTAssertLessThanOrEqual(行底, 栏顶, "编辑行底 \(行底) 被快捷栏顶 \(栏顶) 盖住")
  }

  /// 快捷栏按钮不能让键盘弹动: 写回时退出编辑态 = 焦点置 nil = 键盘收起再弹回。
  /// 键盘动画是系统画的, 测试进程看不到; 这里盯着根因 —— 编辑态在快捷操作里不能断。
  func test快捷栏不退出编辑() throws {
    let 日志 = 目录.appendingPathComponent("edit.log")
    app.terminate()
    app.launchEnvironment["KEYIOS_EDIT_LOG"] = 日志.path
    app.launch()

    _ = 进详情页()
    let 行文本 = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "要做的事情")
    ).firstMatch
    XCTAssertTrue(行文本.waitForExistence(timeout: 5))
    行文本.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "没进编辑")
    sleep(1)

    let 弹前 = (try? String(contentsOf: 日志, encoding: .utf8)) ?? ""
    XCTAssertTrue(弹前.contains("编辑 n"), "探针没记到进编辑: \(弹前)")

    // 状态按钮 = 同一行重解析; 新建弟弟 = 插新行, 节点 id 变了; 增加缩进 = 整行搬家。
    for 名 in ["待办状态-持续", "新建弟弟", "增加缩进"] {
      let 按钮 = app.buttons[名]
      XCTAssertTrue(按钮.waitForExistence(timeout: 5), "找不到 \(名)")
      按钮.tap()
      sleep(1)
      let 现 = (try? String(contentsOf: 日志, encoding: .utf8)) ?? ""
      XCTAssertEqual(
        现.components(separatedBy: "无编辑").count,
        弹前.components(separatedBy: "无编辑").count,
        "\(名): 写回时退出了编辑态, 键盘会收起再弹回\n\(现)")
    }
  }

  /// 右滑滑出系统按钮, 点[增加缩进] = 缩进一格 (缩进写回文件)。
  func test右滑缩进() {
    _ = 进详情页()
    let 行 = app.staticTexts["建个规则"].firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到要缩进的行")
    行.swipeRight()
    let 按钮 = app.buttons["增加缩进"].firstMatch
    XCTAssertTrue(按钮.waitForExistence(timeout: 3), "右滑没有滑出[增加缩进]")
    按钮.tap()
    sleep(1)
    let 文件 = 目录.appendingPathComponent("交互测试.dog")
    let 文本 = (try? String(contentsOf: 文件, encoding: .utf8)) ?? ""
    print("=== 文件 ===\n\(文本)")
    XCTAssertTrue(文本.contains("\n    建个规则"), "缩进没写回")
  }

  /// 左滑滑出系统按钮, 点[删除] = 删除这一行。
  func test左滑删除() {
    _ = 进详情页()
    let 行 = app.staticTexts.matching(
      NSPredicate(format: "label BEGINSWITH %@", "摘要里面如果位置不够")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到要删除的行")
    行.swipeLeft()
    let 删除 = app.buttons["删除"].firstMatch
    XCTAssertTrue(删除.waitForExistence(timeout: 3), "左滑没有滑出[删除]")
    删除.tap()
    sleep(1)
    XCTAssertFalse(行.exists, "点[删除]应该删除这一行")
  }

  /// 长左滑 = 全滑, 应该不点按钮直接删除。
  func test长左滑直接删除() {
    _ = 进详情页()
    let 行 = app.staticTexts.matching(
      NSPredicate(format: "label BEGINSWITH %@", "摘要里面如果位置不够")
    ).firstMatch
    XCTAssertTrue(行.waitForExistence(timeout: 5), "找不到要删除的行")
    let 起点 = 行.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    let 终点 = 起点.withOffset(CGVector(dx: -360, dy: 0))
    起点.press(forDuration: 0.05, thenDragTo: 终点)
    sleep(2)
    let 截图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    截图.name = "长左滑后"
    截图.lifetime = .keepAlways
    add(截图)
    XCTAssertFalse(行.exists, "长左滑应该不点按钮直接删除")
  }

  /// 上下滑动 + 长按拖动, 全程打印可访问性层级, 便于失败时定位。
  func test拖动和滑动() {
    let 行 = 进详情页()

    print("=== 详情页行数: \(行.count) ===")
    print("=== 拖前层级 ===\n\(app.debugDescription)")

    // 1. 上下滑动: 系统手势, 先确认触摸注入这条链路是通的
    app.swipeUp()
    sleep(1)
    app.swipeDown()
    sleep(1)

    // 2. 长按拖动: 合法的一对 —— 把"首页列表信息精简"拖进"10:12 待办"当儿子。
    //    不能拖到自己的子树里 (app 会拒绝, 那是正确行为, 不是 bug)。
    //    press 1.2 秒触发 .onDrag 长按起拖; 最后停留 3 秒,
    //    宿主机在这 3 秒里截图就能看到落点反馈。
    let 起点 = app.staticTexts["首页列表信息精简"].firstMatch
    // 目标用 cell 而不是文字: 第一行由"10:12"和"待办"两个 StaticText 拼成,
    // cell 的中心才是整行中心 (落在中间 = 当儿子)。
    let 终点 = 行.element(boundBy: 0)
    // 目标第一行是 "10:12  要做的事情"; 两个空格, 用 BEGINSWITH 避开空格差异
    let 目标文字 = app.staticTexts.matching(
      NSPredicate(format: "label BEGINSWITH %@", "10:12")
    ).firstMatch
    XCTAssertTrue(起点.waitForExistence(timeout: 5), "找不到起点行")
    XCTAssertTrue(终点.waitForExistence(timeout: 5), "找不到目标行")
    XCTAssertTrue(目标文字.waitForExistence(timeout: 5), "找不到目标行文字")

    let 拖前 = (起: 起点.frame.minY, 到: 目标文字.frame.minY)
    print("拖前: 起点 y=\(拖前.起), 目标 y=\(拖前.到)")

    起点.press(
      forDuration: 1.2,
      thenDragTo: 终点,
      withVelocity: .slow,
      thenHoldForDuration: 3)
    sleep(2)

    let 拖后 = (起: 起点.frame.minY, 到: 目标文字.frame.minY)
    print("拖后: 起点 y=\(拖后.起), 目标 y=\(拖后.到)")
    print(
      abs(拖后.起 - 拖后.到) < 120
        ? "✅ 节点已移进目标行 (起点贴到目标行下方)"
        : "❌ 树没有变化 —— 拖放没有生效")

    print("=== 拖后层级 ===\n\(app.debugDescription)")

    let 截图 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    截图.name = "拖后"
    截图.lifetime = .keepAlways
    add(截图)
  }
}
