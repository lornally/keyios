# 回归测试规范
* 回归的意思是发生过错误的测试, 不是什么测试都要放到回归.

**问题**: 测试入口不是 QTest 键鼠模拟用户操作，而是直接调用内部函数。Qt 信号链路被绕过，测试的是函数逻辑而非用户场景，和单元测试没有区别。

**为什么这很严重**: 回归测试本应比 demo 暴露**更多**问题 (覆盖完整用户工作流 + Qt 事件循环)，但直接调内部函数让回归测试还不如 demo — demo 用真实 QFileSystemWatcher 信号能发现的 OS 层问题 (如 `removePath()` 静默失败)，回归测试发现不了。这意味着未来重构时回归测试形同虚设，代码正确性约束失效。详见 [AP形式综合论](../../参考文档/AP形式综合论.md) CS-02。

**修正参照**:

- 原则: [A8.1 §3.1](../../参考文档/A8.1架构设计-回归测试.md) — 交互类 bug 必须用键盘按键或鼠标操作作为入口
- 键鼠模板: [A8.1 §6.2/§6.3](../../参考文档/A8.1架构设计-回归测试.md)
- 正确示例: [022root改名后新建节点.py](022root改名后新建节点.py) (交互类), [015鼠标点选被连线拦截.py](015鼠标点选被连线拦截.py) (鼠标类)
- 格式要求: [AP §5.6.3](../../参考文档/AP形式综合论.md) — 用户场景 + 操作 + 预期 案例表

修bug时, 

1. 先修回归测试文档, 
2. 再改回归测试脚本保证测试的可信度, 
3. 最后改代码, 
4. 而不是先分析代码改好了再写测试, 此时的测试很可能是没用的.
5. **修完后同步文档**:
   - 回归测试 md 补充因果链 (触发条件 / 禁止动作 / 失败症状 / 最小验证 / 升级条件)
   - 涉及关键设计决策的, 同步对应 `code/xxx.md` (原因 / 为什么这样 / 为什么不那么做)
   - 跨多个模块或暴露架构隐患的, 在 `readme.md` 当前进度速查表 + 项目 log 中记录

写回归测试时, 

1. 要贴进用户操作, 尽量模拟用户的实际输入, 而不是直接调用接口.

有难度的测试, 

1. 先建demo, 
2. 搞定demo再改代码







### 1.3.2 原则落地案例 CS-02（AP-05, AP-03, A8.1 §3.1）：5.9 root改名冻屏 bug 排查与测试原则违反（2026-05-09）

#### 背景

root 改名后新建节点并编辑时界面冻结。根因是 `App.__init__` 漏注册初始 tab 的文件监控，且 `_handle_file_changed` 缺少 mtime guard 和 reentrancy guard。

#### 排查过程中暴露的三个测试原则问题

**问题 1: 测试超时过长掩盖问题**

`run_all_tests.py` 的 timeout 设为 5s，两个测试文件各含 `time.sleep(1.1)` → 运行缓慢（~3s 和 ~2.2s），但未触发 timeout。长 sleep 无意义 — `time.sleep(0.02)` 足够 processEvents 处理完队列事件。5s 超时让低效测试长期不被发现。

**纠正**: timeout 收紧为 2s；`time.sleep(1.1)` → `time.sleep(0.02)`。

**问题 2: 猜测 offscreen 有问题而不做 demo 验证**

初始排查时怀疑 offscreen 模式下文件改名不触发 FSEvents，几乎放弃 offscreen 测试路径。实际 offscreen 与 FSEvents 无关 — `QFileSystemWatcher` 用的是 kqueue，不受 QPA 平台影响。

**纠正**: 写 `demo/watch_demo.py` 用真实 QFileSystemWatcher 信号验证行为，发现真正问题是 removePath 静默失败和自身写入触发 fileChanged。

**问题 3: 回归测试直接调内部函数而非模拟用户操作 — 回归不如 demo，形同虚设**

第一次写的回归测试 022 直接调用 `_handle_file_changed`、`_handle_external_modify` 等内部 handler，违反了 A8.1 §3.1 "交互类 bug 必须用键盘按键或鼠标操作作为入口"。直接调用绕过了 Qt 信号链路（FSEvents → fileChanged → on_file_changed → _handle_file_changed），测试的是函数逻辑而非用户场景。

**为什么这个问题的后果比表面看起来严重得多**:

`demo/watch_demo.py` 用真实的 `QFileSystemWatcher` + macOS FSEvents 验证文件监视器行为，发现了三个关键事实:

1. `removePath()` 对不存在的文件返回 `False` 且静默失败
2. 自己的写入会触发 `fileChanged` 信号
3. `addPath` 不触发同步回调

这三个事实，**回归测试 022 的第一个版本（直接调 handler）一个都发现不了**。因为直接调用 `_handle_file_changed(tab, path)` 根本不经过 `QFileSystemWatcher.removePath()` → `QFileSystemWatcher.addPath()` → macOS FSEvents → `fileChanged` 信号这条真实链路。

**这是回归测试和 demo 关系的根本颠倒**:

- demo 是探索性验证，环境简单，只验证"某个假设是否成立"
- 回归测试是持久约束，覆盖完整用户工作流，**应当比 demo 暴露更多问题**
- 直接调 handler 的回归测试，比 demo 暴露的问题还少 → 回归测试形同虚设
- 未来任何人重构文件监控代码后，跑这种回归测试全绿，但真实用户操作可能已经挂掉

**现有回归测试的普遍问题** (2026-05-09 审计):
22 个回归测试中仅 3 个 (006/015/022) 正确使用 QTest 模拟用户操作。其余 18 个全部存在直接调用内部函数的问题，已在其 .md 文档头部添加警示标记。涉及的直接调用包括: `set_selected()` (6 文件), `enter_edit()`/`exit_edit()` (3 文件), `paste_node()`/`copy_node()` (1 文件), `move_node()` (1 文件), `_handle_file_changed()` (2 文件), `switch_tab()` (3 文件), `view.scale()` (2 文件) 等。

**纠正**: 重写回归测试 022 为 QTest key/mouse 操作（mouseClick 选 root → Space 进编辑 → Ctrl+A + keyClicks 改名 → Return 退出 → Tab 新建 → 编辑 → Cmd+S 保存 → 验证不冻屏）。18 个待修正的回归测试需要逐项改造为 QTest 键鼠入口。

#### 因果链

- **触发条件**: AI 写回归测试时图省事直接调内部函数；AI 怀疑平台问题时不写 demo 验证；测试 sleep 过长但 timeout 宽松；测试文档格式长期未按 AP §5.6.3 维护导致退化
- **禁止动作**: 回归测试禁止直接调用 dispatch/execute/internal handler；禁止凭猜测下"某机制不行"的结论而不写验证代码；禁止在测试中用 >0.1s 的 sleep；禁止在测试 md 中描述实现细节或函数内部流程
- **失败症状**: 回归测试假绿（测的是函数逻辑而非用户场景）；回归测试暴露的问题比 demo 还少（本末倒置）；猜测式分析浪费上下文且不产生确定性结果；测试缓慢拖慢调试迭代；测试文档退化导致新 AI 无法快速理解测试覆盖范围
- **为什么回归不如 demo 是致命问题**: demo 用真实 Qt 信号验证行为，能发现 OS 层问题（如 `removePath()` 静默失败）；直接调 handler 的回归测试绕过信号链路，发现不了这些问题。未来重构时跑回归全绿，但真实用户操作可能已挂掉 — 回归测试失去了"约束代码正确性"的根本作用
- **最小验证**: 回归测试用 QTest keyPress/mouseClick 作为入口；怀疑平台问题时写最小 demo 脚本复现；`time.sleep()` 不超过 0.05s；测试 md 包含"前置条件/操作键/预期状态"案例表
- **升级条件**: 每个新回归测试必须用 QTest 模拟用户操作（交互类 bug）；每个"为什么不行"的结论必须有 demo 验证支撑；全量测试 2s timeout 强制执行；测试文档格式按 AP §5.6.3 维护，格式退化视为 bug





## 1. 目的

回归测试验证的是用户操作的完整链路, 不是单个函数的逻辑. 单个函数的逻辑由 code/ 下的 *_test.md 覆盖.

**如果回归测试直接调内部函数**, 它测的是函数逻辑而非用户场景, 和单元测试没有区别, 失去了回归测试的意义. 回归测试必须验证"用户做了某操作 → 系统正确响应"的完整链路.

## 2. 红绿循环 (TDD)

#### 核心原则

先写会失败的测试, 再修代码, 最后验证测试通过.

流程:
1. **红**: 写测试, 复现 bug, 跑一下确认测试失败
2. **绿**: 修代码, 跑测试确认通过
3. **重构**: 如果需要, 优化代码 (测试保持通过)

#### 为什么

测试先失败这一步证明测试真的在测你想测的东西, 不是在测你已经知道的正确行为. 跳过这步, 测试的可信度打折扣.

## 3. 测试入口分类

### 3.1 交互类 bug (导航/选中/编辑/操作)

#### 入口

键盘按键或鼠标操作. 不允许直接调用 dispatch 或 execute 作为入口.

**为什么这极其重要** (2026-05-09 补充): 直接调内部函数绕过了 Qt 信号链路 — 测试的是函数逻辑而非用户场景. demo 用真实 Qt 信号能发现的 OS 层问题 (如 `removePath()` 静默失败), 直接调 handler 的回归测试一个都发现不了. 回归测试本应比 demo 暴露更多问题, 直接调 handler 让这个关系颠倒了: 回归不如 demo, 形同虚设. 详见 AP CS-02.

**5.9 审计**: 22 个回归测试中仅 3 个 (006/015/022) 正确使用 QTest 作为入口. 其余 18 个均存在直接调用内部函数的问题 (已在各 md 头部添加警示). 涉及的直接调用包括: `set_selected()` (6 文件), `paste_node()`/`copy_node()` (1 文件), `move_node()` (1 文件), `_handle_file_changed()` (2 文件), `enter_edit()`/`exit_edit()` (3 文件) 等.

#### 示例

方向键导航跳转错误, 多选删除后焦点丢失, 编辑态快捷键误触发.

### 3.2 启动状态类 bug (视口位置/初始颜色/布局)

#### 入口

直接验证启动后的状态 (viewport 坐标, node 颜色, scene 布局).

**注意**: 即使是启动状态类 bug, App/tab 的创建和文件加载仍应使用正常的 App 构造流程 (App(blood, filepath=...)), 只是验证阶段可以直接读状态. 不应用 `Tab()` 直接构造绕过 App/Win/Panel 层级.

#### 示例

视口默认在右下角 (应该居中), 连线颜色都是蓝色 (应该每个一层子 node 不同颜色).

#### 理由

这类 bug 没有键鼠操作可以作为入口, 直接验证状态更合适.

## 4. 文件结构

```sh
回归测试/
  000规范.md          ← 本文件
  001视口居中.md      ← 测试用例描述
  001视口居中.py      ← 测试脚本
```

编号三位数, 按发现顺序递增.

## 5. md 文件内容

| 章节 | 内容 |
| ---- | ---- |
| 测试目标 | 验证什么链路 |
| 测试用例 | 表格: 操作 → 期望结果 |

## 6. Qt 键鼠测试正确做法

### 6.1 核心原则

**键盘事件必须发给有焦点的 widget, 且 window 必须是 active 状态.**

QShortcut 挂在 win 上, 触发条件:
1. win 是 active window (win.activateWindow())
2. 焦点不在编辑态 node 上 (编辑态天然隔离 QShortcut)

### 6.2 键盘测试模板

```python
os.environ['QT_QPA_PLATFORM'] = 'offscreen'
from PySide6.QtTest import QTest
from PySide6.QtCore import Qt

# 构造 app 环境
from c0_app import App
from f2_dog_io import load_dog

blood = load_dog('resource/help.dog')
app = App(blood)

# 关键: show + activateWindow + processEvents
app.win.show()
app.win.activateWindow()
app.qapp.processEvents()

# 等待 window 激活 (offscreen 下可能需要)
QTest.qWaitForWindowActive(app.win)

# 发键盘事件给 win (QShortcut 在 win 上)
QTest.keyPress(app.win, Qt.Key.Key_Left)
app.qapp.processEvents()

# 验证结果
assert app.tab.selected == {expected_id}
```

### 6.3 鼠标测试模板

```python
view = app.win.panel.view

# 点击 scene 中的 node: 用 node 中心的 scene 坐标转换为 view 坐标
node = app.tab.nodes[node_id]
scene_center = node.mapToScene(node.boundingRect().center())
view_pos = view.mapFromScene(scene_center)
QTest.mouseClick(view.viewport(), Qt.MouseButton.LeftButton, pos=view_pos)
app.qapp.processEvents()
```

注意:
- mouseClick 必须发给 view.viewport(), 发给 view 本身不触发
- 坐标用 node 中心, view.mapFromScene() 直接得到 viewport 坐标, 不需要再转换

### 6.4 常见错误

| 错误 | 原因 | 正确做法 |
| ---- | ---- | -------- |
| keyPress 发给 view | QShortcut 在 win 上, 不在 view 上 | keyPress 发给 win |
| 没有 activateWindow | QShortcut 要求 window active | win.show() 后调 win.activateWindow() |
| 没有 processEvents | 事件还在队列里没处理 | 每次操作后 app.processEvents() |
| mouseClick 发给 view | 鼠标事件要发给 viewport | view.viewport() |

## 7. 编辑态 bug 调试方法

编辑态 bug 特别难排查，因为涉及焦点、QShortcut、信号断开等多个机制。

### 7.1 典型症状

1. **按键无响应**: 编辑态按某个键完全没反应（既不退出编辑也不触发其他操作）
2. **焦点丢失**: 编辑态突然失去焦点，但 `tab.editing` 还是有值
3. **重复触发**: 退出编辑时触发了两次 `exit_edit`，导致崩溃

### 7.2 调试步骤

**第 1 步: 确认事件流**

在这些地方加 print，看事件是否到达：

```python
# c1_win_menu.py 的 QShortcut 回调
def _collapse(win):
    print(f"[QShortcut] Esc, editing={win.tab.editing}")
    ...

# c4_node.py 的 keyPressEvent
def keyPressEvent(self, event):
    print(f"[Node.keyPress] key={event.key()}, _editing={self._editing}")
    ...

# c4_node.py 的 focusOutEvent
def focusOutEvent(self, event):
    print(f"[Node.focusOut] _editing={self._editing}")
    ...
```

**第 2 步: 检查状态一致性**

在怀疑的地方打印状态：

```python
print(f"tab.editing={tab.editing}, nod._editing={nod._editing}, hasFocus={nod.hasFocus()}")
```

如果 `tab.editing` 和 `nod._editing` 不一致，说明状态分散了。

**第 3 步: 对比正常按键**

如果 Esc 不工作但 Return 工作，对比两者的事件流差异：

- Esc: QShortcut 拦截 → 不传递到 node
- Return: QShortcut 拦截 → 继续传递到 node

这说明 Qt 对不同按键的处理不同。

**第 4 步: 建 demo 验证 Qt 行为**

如果怀疑是 Qt 特性，建最小 demo 验证：

```python
# demo_esc_shortcut.py
from PySide6.QtWidgets import QApplication, QMainWindow, QTextEdit
from PySide6.QtGui import QShortcut, QKeySequence

app = QApplication([])
win = QMainWindow()
edit = QTextEdit()
win.setCentralWidget(edit)

# Esc 的 QShortcut，回调什么都不做
sc = QShortcut(QKeySequence("Escape"), win)
sc.activated.connect(lambda: print("[QShortcut] Esc"))

# 在 edit 里按 Esc，看是否触发 keyPressEvent
class MyEdit(QTextEdit):
    def keyPressEvent(self, event):
        print(f"[Edit.keyPress] key={event.key()}")
        super().keyPressEvent(event)

edit = MyEdit()
win.setCentralWidget(edit)
win.show()
edit.setFocus()
app.exec()
```

运行后按 Esc，如果只打印 `[QShortcut]` 不打印 `[Edit.keyPress]`，说明 Qt 确实特殊处理了 Esc。

### 7.3 常见陷阱

1. **过度防御掩盖问题**: `if xxx is None: return` 让错误静默，删掉它让错误暴露
2. **测试绕过真实路径**: `sendEvent` 绕过 QShortcut，改用 `QTest.keyPress(win, ...)`
3. **信号断开顺序错误**: 先 `clearFocus()` 再断信号，导致 `focusOutEvent` 里信号已断，改为先断信号再 `clearFocus()`
4. **状态分散**: node 问 tab 的状态，tab 问 node 的状态，循环依赖导致不同步

### 7.4 解决方案模板

1. **状态单一来源**: node 持有 UI 状态 (`_editing`), tab 持有业务状态 (`editing` id)
2. **QShortcut 回调处理编辑态**: 不要让回调什么都不做，编辑态时调 `exit_edit`
3. **信号断开顺序**: 先断信号，再改状态，最后 `clearFocus()`
4. **删掉过度防御**: 让错误暴露，快速定位问题

## 8. 运行

**全量测试入口**: `code/run_all_tests.py` — 一键跑所有单元测试 + 回归测试，每个文件 subprocess 隔离运行。修 bug 后必须跑全量确认无回归。

```bash
cd {project}/{ai}
python3 code/run_all_tests.py

# 单独运行回归测试
python3 回归测试/001视口居中.py
```

## 9. 案例: 022 root改名后新建节点 (2026-05-09)

### 9.1 错误版本 (违反 §3.1)

第一次写的回归测试直接调用内部函数:

```python
# ❌ 错误: 直接调内部 handler, 绕过了 Qt 信号链路
_handle_file_changed(hub, tab, str(old_path))
# 断言 dirty 状态...
```

**为什么错**: 这个测试测的是 `_handle_file_changed` 的函数逻辑, 不是"用户改名 root → 新建节点 → 编辑 → 保存"的完整链路. FSEvents → fileChanged → on_file_changed 的信号链被绕过了, 测试假绿.

### 9.2 正确版本 (遵循 §3.1)

```python
# ✅ 正确: QTest 模拟用户操作
def test_root改名后新建节点保存不冻屏():
    # 打开 dog 文件
    app_inst = App(blood, filepath=filepath)
    # 鼠标点选 root → Space 进编辑 → Ctrl+A 全选 → 输入新名 → Return 退出
    QTest.mouseClick(view.viewport(), Qt.MouseButton.LeftButton, pos=root_pos)
    QTest.keyClick(view.viewport(), Qt.Key.Key_Space)
    QTest.keyClick(widget, Qt.Key.Key_A, Qt.KeyboardModifier.ControlModifier)
    QTest.keyClicks(widget, "newname")
    QTest.keyClick(widget, Qt.Key.Key_Return)
    # Tab 新建子节点 → 编辑 → Cmd+S 保存
    QTest.keyClick(widget, Qt.Key.Key_Tab)
    ...
    QTest.keyClick(win, Qt.Key.Key_S, Qt.KeyboardModifier.ControlModifier)
    # 验证: 不冻屏, root 名正确, filepath 正确
```

### 9.3 教训

| 错误 | 后果 | 正确做法 |
|------|------|---------|
| 回归测试直接调 `_handle_file_changed` | 绕过 Qt 信号链路, 测试假绿 | QTest keyPress/mouseClick 模拟用户操作 |
| 测"handler 函数的逻辑" | 和单元测试重复, 没测到真正 bug | 测"用户做了某操作 → 系统正确响应"的完整链路 |
| handler 函数直测放在回归测试 | 违反了分层: 单元测试测函数, 回归测试测场景 | guard 逻辑放 `f3_file_watch_test.py` (单元测试), 用户链路放 022 (回归测试) |

**核心判断**: 回归测试和单元测试的区别不在测试文件的目录位置, 而在**测试入口**. 回归测试的入口是用户操作 (QTest), 单元测试的入口是函数调用. 入口决定测试的是"场景"还是"逻辑".

## 10. 跨 panel / 多 view 焦点测试 (2026-05-12)

### 10.1 问题背景

跨 panel 共享 Blood 时, 编辑态 node 无法接收键盘输入. 根因: widget 焦点在错误的 view 上, 键盘事件走错了 scene.

Qt Graphics View 的键盘事件传递链:
```
QTest.keyClick(focusWidget, key)
  → focusWidget (PanelView/QGraphicsView)
  → view.scene()
  → scene.focusItem() (编辑态 Node)
  → Node.keyPressEvent()
```

如果 focusWidget 是 panel A 的 view, 但编辑态 node 在 panel B 的 scene 中, 键盘事件永远到不了 node.

### 10.2 offscreen 下的正确测试方法

offscreen 模式完全可以测试焦点问题. 关键是**不要手动给 panel B 的 view 设焦点** — 这样才能暴露 "add_panel 后 view 焦点未转移" 的 bug.

```python
os.environ['QT_QPA_PLATFORM'] = 'offscreen'

# 构造 app
app_inst = App(blood, filepath=filepath)
win = app_inst.win
win.show()
win.activateWindow()
app_inst.qapp.processEvents()
QTest.qWaitForWindowActive(win)

# 新建 panel (不点击 panel B 的 view!)
from c1_win import add_panel
add_panel(win)
app_inst.qapp.processEvents()

panel_b = win._panels[1]
tab_b = panel_b.active_tab
view_b = panel_b.view

# 关键断言: add_panel 后 view_b 是否有焦点
# (修复前这里是 False, 修复后应为 True 或 Tab 后变 True)

# Tab 添加节点
QTest.keyClick(win, Qt.Key.Key_Tab)
app_inst.qapp.processEvents()

# 验证焦点链
assert tab_b.editing is not None
editing_node = tab_b.nodes[tab_b.editing]
assert editing_node.hasFocus()
assert tab_b.scene.focusItem() is editing_node
assert view_b.hasFocus()  # 关键: view 必须有 widget 焦点

# 验证输入能到达 node
focused = app_inst.qapp.focusWidget()
assert focused is view_b  # focusWidget 必须是 panel B 的 view
QTest.keyClicks(focused, "abc")
app_inst.qapp.processEvents()
assert "abc" in editing_node.toPlainText()

# 验证 Return 能退出
QTest.keyClick(focused, Qt.Key.Key_Return)
app_inst.qapp.processEvents()
assert tab_b.editing is None
```

### 10.3 焦点测试要点

| 要点 | 说明 |
|------|------|
| 不要手动 setFocus | 测试应暴露 "代码是否正确设置焦点", 手动 setFocus 会掩盖 bug |
| 检查 focusWidget 是哪个 view | 多 panel 时 focusWidget 可能是错误的 view |
| 检查 scene.focusItem | node 在 scene 层面有焦点不等于能收到键盘事件 |
| 检查 view.hasFocus | view 必须有 widget 焦点, 键盘事件才能到达其 scene |
| 发事件给 focusWidget | `QTest.keyClick(app.qapp.focusWidget(), key)` 是正确做法 |
| 不用 offscreen 以外的 platform | offscreen 完全能测焦点, 不需要真实窗口 |

### 10.4 常见焦点 bug 模式

| 场景 | 症状 | 根因 |
|------|------|------|
| add_panel 后直接编辑 | 光标闪烁但无法输入 | 新 panel 的 view 没有 widget 焦点 |
| rebuild_tab 后编辑 | 输入丢失 | rebuild 过程中焦点被转移到其他 widget |
| 跨 panel notify 后 | 编辑态 node 失去焦点 | 被动方 rebuild 触发了焦点变化 |

修复模式: 在 `enter_edit_mode` 中, `nod.setFocus()` 前先确保 node 所在 panel 的 view 持有 widget 焦点.
