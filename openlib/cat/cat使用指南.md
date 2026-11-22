# cat 使用指南

面向要接入这个库的人。要改数据、加语言包、发版，看 [cat维护指南.md](cat维护指南.md)。

## 1. 这是什么

cat 是 脑图 / md / 编辑器 / 待办 / 日记 / 便签 这类文本工具共用的「关键词 → 图标」词汇表。

它不做渲染，只提供两份数据：

- 关键词 → 图标名，如 `mm` → `脑图`
- 图标名 → SVG，如 `脑图` → `<svg ...>`

YAML 是标准，Python / Swift 包是生成产物。消费方自己把文本切成 token，命中关键词后取 SVG。

当前数据：471 个关键词，173 个图标（含 16 个数字编号、81 个小数徽标）。完整对照见 [图标清单.md](图标清单.md)。

## 2. Python

包在 `openlib/cat/python`，`#subdirectory` 不能少。

**当前还没发布**：仓库没有 tag，`cat` 也还没合并进默认分支。现在接入用本地 clone；下面的 git 方式在发布后可用。

```sh
# 当前可用：本地 clone + editable（改 YAML 并重跑 build 后立即生效）
git clone git@github.com:lornally/keyios.git ~/keyios
pip install -e ~/keyios/openlib/cat/python

# 发布后可用：pip 直接拉仓库
pip install "git+https://github.com/lornally/keyios.git#subdirectory=openlib/cat/python"
pip install "git+https://github.com/lornally/keyios.git@v0.1.0#subdirectory=openlib/cat/python"  # 锁版本
pip install "git+ssh://git@github.com/lornally/keyios.git#subdirectory=openlib/cat/python"    # SSH
```

```py
from cat import 关键词, 图标

关键词["mm"]        # "脑图"
图标["脑图"]        # "<svg ...>"

def svg_of(word):
    name = 关键词.get(word)
    return 图标.get(name) if name else None
```

不安装、裸 clone 也能用：`PYTHONPATH=~/keyios/openlib/cat/python`（不推荐，没有版本管理）。

## 3. Swift

包描述在**仓库根**的 `Package.swift`，product 名 `Cat`。当前还没发布，先用本地路径；发布后再改成 URL。下面按 clone 到 `/Users/xxx/keyios` 举例，`package:` 要对应 clone 目录名。

```swift
// Package.swift
dependencies: [
    .package(path: "/Users/xxx/keyios"),   // 当前可用
    // 发布后：.package(url: "https://github.com/lornally/keyios.git", from: "0.1.0")
    // 或跟分支：.package(url: "https://github.com/lornally/keyios.git", branch: "main")
],
targets: [
    .executableTarget(
        name: "MyApp",
        dependencies: [.product(name: "Cat", package: "keyios")]
    ),
]
```

```swift
import Cat

keywords["mm"]                       // "脑图"
icons["脑图"]                         // "<svg ...>"
keywords["mm"].flatMap { icons[$0] }  // 关键词 → SVG
icon(for: "脑图")                     // 按图标名取 SVG，不按关键词
```

## 4. 匹配规则（建议，消费方自己实现）

- 分隔符 = 空白 / `_` / 行首尾；关键词必须是独立 token（`牛奶done` 不匹配，`牛奶 done` 匹配）。
- 以“框”结尾且在关键词表中 = 框词（可交互状态框）；其余 = 图标。
- 整段文本只有一个词时，这个词不认作图标/框词（当正文）；时间戳/链接不受此限。
- `1.1`-`9.9` 是普通图标条目（小数编号徽标）。

## 5. 常用图标说明

| 图标名 | 含义 |
| --- | --- |
| 上升 | 上升箭头 |
| 灵感灯泡 | 灯泡 |
| 惊叹之心 | 感叹号 |
| 问号 | 问号 |
| 刀叉 | 餐饮 |
| 红叉 | 无背景手写批改叉, 与对钩同色 |
| 垃圾桶 | 无盖无纹路的单线开口废纸篓 |
| 改装 | 单线扳手, 可改装/可换件 |
| 微调 | 单线三滑杆, 可微调参数 |
| 直系 | 直系祖先 |
| 旁系 | 旁系 |
| 旁系后代 | 旁系的后代 |
| 分叉 | 分岔路 |
| 对钩 | 完成勾 |
| 方格旗右杆 | 终点旗 |
| 蘑菇云 | 爆炸 |
| 交叉剑 | 战斗 |
| 击杀 | 击杀 |
| 稻穗 | 收获 |
| todo | 待办 |
| ing | 进行中 |
| 沙漏 | 待定 |
| ai | AI/思考 |
| 脑图 | 中心节点 + 左右子树（双边脑图） |
| 睡眠 | 暂缓 |
| 骰子 | 随机 |
| 路 | 通路 |
| 红旗 | 标记 |
| 北斗 | 注释 |
| 星星 | 星标 |
| 本子 | 文档 |
| 毛选 | 手册 |
| 苏联 | 备注 |
| 棋谱 | 棋谱 |
| 未办框 / 已办框 / 进行框 / 暂缓框 / 待定框 | 可交互状态框 |
| no0-no9, no81-no86 | 数字编号 |
| 1.1-9.9 | 小数编号徽标, 彩色圆 + 数字文本 |

完整清单（图标名 ↔ 全部触发关键词）见 [图标清单.md](图标清单.md)。
