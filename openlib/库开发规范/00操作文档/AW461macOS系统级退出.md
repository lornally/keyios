## 案例: 056 多窗口退出保存 (5h debug, 2026-05-30)

### bug 描述

打开多个窗口 → Cmd+Q 退出 → 再次打开 → 只恢复了一个窗口.

### 因果链

1. bug: 多窗口 Cmd+Q 退出后只恢复一个窗口
2. 第一次误判: 以为是 _remove_win 保存时机问题, 加 _state_saved flag 掩盖
3. 为什么误判: offscreen + QTest.keyClick 能触发 QShortcut → quit_app, 测试全绿
4. 真实根因: macOS Cmd+Q 不走 QShortcut, 走系统级 app quit → closeEvent 链
5. 为什么 Cmd+Q 不走 QShortcut: quit_act 只 win.addAction, 没加到 menu 里, 没设 QuitRole
6. 修复: file_menu.addAction(quit_act) + setMenuRole(QuitRole)

### 为什么浪费 5 小时

| 错误 | 正确做法 |
| ---- | -------- |
| 直接调函数测试, 不模拟用户操作 | 用 QTest 模拟键鼠, 用 subprocess+kill 模拟退出 |
| patch 生产路径做测试 | backup → 生产路径测试 → restore |
| 没有先写 demo 复现 bug | 先 demo 复现, 再修 bug |
| offscreen 测试全绿就以为没问题 | macOS 系统级行为必须用 demo 在真实 GUI 验证 |
| 用 flag 掩盖问题而不找根因 | 每次修复前问: 为什么这条路径没被走到? |

### 关键认知

- offscreen + QTest.keyClick 对 QShortcut 的触发不区分 action 在 win 还是 menu 上
- macOS 系统级快捷键 (Cmd+Q/H/M) 只认 menu 里的 action + 正确的 MenuRole
- 这类 bug 只能靠 demo 在真实 GUI 下发现, 回归测试无法覆盖
- 详见 demo/quit_action_trace_demo.md

### macOS 退出路径总结

| 退出方式 | 实际路径 | 如何测试 |
| -------- | -------- | -------- |
| Cmd+Q (系统级) | QuitRole action → triggered → quit_app | demo 手动验证 |
| SIGTERM (kill/Dock退出) | signal handler → quit_app | subprocess + kill |
| 点 X 关最后一个 win | closeEvent → _on_win_close_ok → 保存 | offscreen + win.close() |
| 点 X 关非最后一个 win | closeEvent → _on_win_close_ok → 不保存 | offscreen + win.close() |

### QuitRole 注册要求

macOS 上 Cmd+Q 只在以下条件满足时触发 QAction.triggered:
1. action 加到了 menubar 的 menu 里 (file_menu.addAction)
2. 设置了 setMenuRole(QAction.MenuRole.QuitRole)

如果只 win.addAction:
- offscreen 下 QTest.keyClick 仍能触发 (假绿)
- 真实 macOS 上 Cmd+Q 绕过 triggered, 直接走 closeEvent 链

## 案例: 空工作区点 Dock 弹 help (2026-11-19)

### 路径

| 操作 | 实际路径 |
| ---- | -------- |
| Dock 点击 / Finder 双击已运行 app (无窗口) | NSApplication `applicationShouldHandleReopen:hasVisibleWindows:` → QCocoaApplicationDelegate → `handleApplicationStateChanged(ApplicationActive, forcePropagation=true)` → `QEvent.ApplicationActivate` |
| Cmd+Tab 切到空工作区的 app | 普通激活 (无 reopen) → 状态变 Active → `QEvent.ApplicationActivate`, 同一分支处理 |

### 反常识

- app 已经是 Active、只是没有窗口时, Qt 仍会发 ApplicationActivate: delegate 的 forcePropagation 参数为 true (PySide6 6.11 反汇编 + 连续调用实测). 所以不需要自定义 NSApplicationDelegate.
- 处理只能在 qapp 的事件过滤器上收 ApplicationActivate: 没有窗口可激活, 等不到窗口激活事件.

### 验证

- offscreen: `postEvent(QEvent.ApplicationActivate)` 可测处理分支 (回归 009).
- 真实 Dock 点击只能人肉验证: 无窗口时点 Dock 应弹 help.dog, 再点一次不重复开.
