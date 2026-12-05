# cat 使用指南

面向要接入这个库的人。要改数据、加语言包、发版，看 [cat维护指南.md](cat维护指南.md)。

## 1. 这是什么

cat 是 脑图 / md / 编辑器 / 待办 / 日记 / 便签 这类文本工具共用的「关键词 → 图标」词汇表。

他把[关键词-图标]这个映射拆成了2份数据：

- 关键词 → 图标名，如 `mm` → `脑图`
- 图标名 → SVG，如 `脑图` → `<svg ...>`

调用方可以实现的功能: 

1. 调用方可以自行展示这些图标(svg格式), 
2. 也可以使用关键词映射, 根据关键词展示图标.

当前数据：490 个关键词，199 个图标（含 16 个数字编号、81 个小数徽标、26 个字母徽标）。完整对照见 [图标清单.md](图标清单.md)。

## 2. Python

包在 `openlib/cat/python`，`#subdirectory` 不能少。

```sh
# 直接拉取
pip install "git+https://github.com/lornally/keyios.git#subdirectory=openlib/cat/python"

# 锁版本
pip install "git+https://github.com/lornally/keyios.git@v26.12.5+1#subdirectory=openlib/cat/python"

# SSH
pip install "git+ssh://git@github.com/lornally/keyios.git#subdirectory=openlib/cat/python"

# 本地开发（改 YAML 并重跑 build 后立即生效）
git clone git@github.com:lornally/keyios.git ~/keyios
pip install -e ~/keyios/openlib/cat/python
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

包描述在**仓库根**的 `Package.swift`，product 名 `Cat`。本地路径按 clone 到 `/Users/xxx/keyios` 举例，`package:` 要对应 clone 目录名。

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/lornally/keyios.git", .exact("26.12.5+1")),
    // 本地开发：.package(path: "/Users/xxx/keyios")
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

iOS 目标编译时 `icons` 自动取 `ios.yaml`，macOS 取 `macos.yaml`，调用方不用传平台。

SPM 只认三段 semver，所以 tag 形如 `v26.12.5+1`（`+1` 是构建号）。锁版本用 `.exact`；`from:` 在同一天有多个构建时只会选到第一个。

## 4. Ruby

```ruby
# Gemfile
gem "cat", git: "https://github.com/lornally/keyios.git", glob: "openlib/cat/ruby/*.gemspec"
# 本地开发：gem "cat", path: "/Users/xxx/keyios/openlib/cat/ruby"
```

```ruby
require "cat"

Cat::KEYWORDS["mm"]   # "脑图"
Cat::ICONS["脑图"]     # "<svg ...>"
Cat.svg("mm")         # 关键词 → SVG
```

## 5. 更多语言

* 敬请期待, 您也可以根据  [cat维护指南.md](cat维护指南.md)自行添加

## 6. 关键字的匹配建议（纯建议，消费方斟酌实现）

- 分隔符 = 空白 / `_` / 行首尾；关键词必须是独立 token（`牛奶done` 不匹配，`牛奶 done` 匹配）。
- 以“框”结尾且在关键词表中 = 框词（可交互状态框）；其余 = 图标。
- 整段文本只有一个词时，这个词不认作图标/框词（当正文）；时间戳/链接不受此限。
- `1.1`-`9.9` 是普通图标条目（小数编号徽标）。
- 双写字母 `aa`-`zz` = 字母徽标 a-z（例外：`mmm` = 字母 m，`mm` 保留给脑图）；双写数字 `00`-`99` = 数字徽标 0-9。

