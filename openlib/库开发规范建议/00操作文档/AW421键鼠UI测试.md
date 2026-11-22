

### 3.1 交互类 bug (导航/选中/编辑/操作)

#### 入口

键盘按键或鼠标操作. 不允许直接调用 dispatch 或 execute 作为入口.

**为什么这极其重要** (2026-05-09 补充): 直接调内部函数绕过了 Qt 信号链路 — 测试的是函数逻辑而非用户场景. demo 用真实 Qt 信号能发现的 OS 层问题 (如 `removePath()` 静默失败), 直接调 handler 的回归测试一个都发现不了. 回归测试本应比 demo 暴露更多问题, 直接调 handler 让这个关系颠倒了: 回归不如 demo, 形同虚设. 详见 AP CS-02.

**5.9 审计**: 22 个回归测试中仅 3 个 (006/015/022) 正确使用 QTest 作为入口. 其余 18 个均存在直接调用内部函数的问题 (已在各 md 头部添加警示). 涉及的直接调用包括: `set_selected()` (6 文件), `paste_node()`/`copy_node()` (1 文件), `move_node()` (1 文件), `_handle_file_changed()` (2 文件), `enter_edit()`/`exit_edit()` (3 文件) 等.

#### 示例

方向键导航跳转错误, 多选删除后焦点丢失, 编辑态快捷键误触发.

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

| 错误                 | 原因                              | 正确做法                             |
| -------------------- | --------------------------------- | ------------------------------------ |
| keyPress 发给 view   | QShortcut 在 win 上, 不在 view 上 | keyPress 发给 win                    |
| 没有 activateWindow  | QShortcut 要求 window active      | win.show() 后调 win.activateWindow() |
| 没有 processEvents   | 事件还在队列里没处理              | 每次操作后 app.processEvents()       |
| mouseClick 发给 view | 鼠标事件要发给 viewport           | view.viewport()                      |
| 屏幕边界测试假红     | offscreen 默认 800×800, Win 默认 1200×800, 窗口比屏幕大 | mock `Win.screen()` 返回 1920×1080 geometry |

### 6.5 offscreen 屏幕尺寸 (2026-05-30)

offscreen 虚拟屏幕固定 800×800, Win 默认 `resize(1200, 800)`. 窗口比屏幕大.

**后果**: 依赖屏幕边界判断的逻辑 (如 `show_and_offset` 检测 `new_x + width > screen.right()` 后回退到原点) 在测试中永远走 fallback 分支, 测试假红.

**解法**: 对涉及屏幕边界的测试, mock `Win.screen()` 返回足够大的 geometry:

```python
from unittest.mock import patch
from PySide6.QtCore import QRect

def _big_screen(self):
    class _S:
        def availableGeometry(self):
            return QRect(0, 0, 1920, 1080)
    return _S()

with patch.object(Win, 'screen', _big_screen):
    # 测试代码
```

**为什么不用 configfile 设置屏幕大小**: Qt6 offscreen 支持 `QT_QPA_PLATFORM=offscreen:configfile=xxx.json` 配置多屏幕. 简单场景 (QApplication + 单 QGraphicsView) 正常工作, 但 PySide6 在完整 App 场景 (多 Win 含 QGraphicsView) 下 segfault (exit -11). 替代方案: mock `Win.screen()` + mock `_find_screen_by_name()` + 小窗口尺寸. 详见 062 回归测试.

**为什么不 resize 窗口到小尺寸**: 改变窗口尺寸影响布局/视口计算的拟真度, 可能掩盖真实 bug.

### 6.6 QMenu + QWidgetAction 的 hover 测试 (2026-06-29)

#### 三个坑

1. **QWidget 子类的 stylesheet background 不渲染**: Qt 规则 — 继承 QWidget 的类如果要用 stylesheet 设置背景色, 必须重写 `paintEvent`, 否则背景色不显示. 文字颜色不受影响.

2. **键盘导航不触发 enterEvent**: 用户按上下键在菜单中移动时, widget 的 `enterEvent`/`leaveEvent` 不会触发. 必须监听 `menu.hovered` 信号.

3. **offscreen 渲染测试不能验证背景色**: `widget.render(pixmap)` 和 `widget.grab()` 在 offscreen 下读到的像素和真实屏幕不一致 — stylesheet background 在 offscreen 下能渲染, 在真实屏幕上不能.

#### 正确实现

```python
class TwoColumnMenuRow(QWidget):
    def __init__(self, ...):
        super().__init__()
        self.setAttribute(Qt.WidgetAttribute.WA_Hover, True)  # 鼠标 enterEvent 必需
        self._hovered = False

    def paintEvent(self, event):
        """必须有, 否则背景色不渲染"""
        painter = QPainter(self)
        if self._hovered:
            painter.fillRect(self.rect(), QColor("#0a64d6"))
        super().paintEvent(event)

    def _update_style(self):
        """文字颜色用 stylesheet, 背景色用 paintEvent"""
        if self._hovered:
            self.setStyleSheet("QLabel { color: white; }")
        else:
            self.setStyleSheet("QLabel#name { color: #111; } QLabel#folder { color: #777; }")
        self.repaint()

    def set_hover(self, hovered):
        """通道1: 键盘导航 (由 menu.hovered 信号调用)"""
        if self._hovered != hovered:
            self._hovered = hovered
            self._update_style()

    def enterEvent(self, event):
        """通道2: 鼠标悬停"""
        if not self._hovered:
            self._hovered = True
            self._update_style()
        super().enterEvent(event)

    def leaveEvent(self, event):
        if self._hovered:
            self._hovered = False
            self._update_style()
        super().leaveEvent(event)

# 在 populate_menu 里连接信号
rows = []
for ... :
    action = QWidgetAction(menu)
    row = TwoColumnMenuRow(...)
    action.setDefaultWidget(row)
    menu.addAction(action)
    rows.append(row)

def on_hovered(action):
    for r in rows:
        r.set_hover(False)
    w = action.defaultWidget()
    if w:
        w.set_hover(True)

menu.hovered.connect(on_hovered)
```

#### 自动化测试方法

背景色无法用 offscreen 像素测试验证, 用**静态检查 + 集成测试**组合:

```python
# 1. 静态检查: TwoColumnMenuRow 必须有 paintEvent
import ast
tree = ast.parse(open(filepath).read())
for node in ast.walk(tree):
    if isinstance(node, ast.ClassDef) and node.name == 'TwoColumnMenuRow':
        methods = [n.name for n in node.body if isinstance(n, ast.FunctionDef)]
        assert 'paintEvent' in methods, "缺少 paintEvent, 背景色不会渲染"

# 2. 集成测试: 键盘和鼠标都能触发 hover 状态和文字变色
QTest.keyClick(menu, Qt.Key.Key_Down)
app.processEvents()
assert widget._hovered == True
assert widget.left.palette().color(widget.left.foregroundRole()).name() == "#ffffff"
```

详见 `demo/test_comprehensive.py` 和 `demo/menu_two_column_hover.md`.

