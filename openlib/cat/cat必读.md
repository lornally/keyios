### 1. 目标
icon和关键字的关系库
cat(本目录) 是 脑图/md/编辑器/待办/日记/便签 这类工具共用的图标词汇表，YAML 是标准，Python/Swift 是编译产物，文本里的关键词就是图标的触发器。

### 2. 使用

#### 2.1 python

不用手动 clone: pip 会自己拉仓库. 包在 `openlib/cat/python`, `#subdirectory=openlib/cat/python` 不能少.
`@v0.1.0` 锁版本 (仓库需要打过 tag); 不写就是默认分支最新.

```sh
# HTTPS (推荐, 不用配 ssh key)
pip install "git+https://github.com/lornally/keyios.git#subdirectory=openlib/cat/python"
# 锁版本 / 或 SSH
pip install "git+https://github.com/lornally/keyios.git@v0.1.0#subdirectory=openlib/cat/python"
pip install "git+ssh://git@github.com/lornally/keyios.git#subdirectory=openlib/cat/python"
# 本地开发 (改数据立即生效)
cd ~ # 在你自己的目录clone这个项目
git clone git@github.com:lornally/keyios.git 
pip install -e ~/keyios/openlib/cat/python
```

代码中:

```py
from cat import 关键词, 图标            # 关键词 → 图标名; 图标名 → SVG
svgdic = {' ' + kw: 图标[name] for kw, name in 关键词.items()}   # 前导空格是 token 匹配的约定
```

不安装、裸 clone 也能用: `PYTHONPATH=/Users/xxx/keyios/openlib/cat/python` (把 `/Users/xxx` 换成你的家目录; 不推荐, 没有版本管理).

#### 2.2 swift

不用手动 clone: SPM 会自己拉仓库. 仓库根有 `Package.swift`;
`from:` 需要仓库打过 semver tag, 没 tag 就用 `.branch("main")`.
下面本地路径按 clone 到 `/Users/xxx/keyios` 举例, 把 `/Users/xxx` 换成你的家目录.

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/lornally/keyios.git", from: "0.1.0"),
    // 或跟随分支: .package(url: "https://github.com/lornally/keyios.git", branch: "main")
    // 或本地(已 clone 到 /Users/xxx/keyios): .package(path: "/Users/xxx/keyios")   // 仓库根有 Package.swift
],
targets: [
    .executableTarget(
        name: "MyApp",
        dependencies: [.product(name: "Cat", package: "keyios")]   // package 是仓库名
    ),
]
```

代码中:

```swift
import Cat

let svg = icon(for: "脑图")   // String?
let allKeywords = keywords    // [String: String] 关键词 → 图标名
let allIcons = icons          // [String: String] 图标名 → SVG
```



### 2.3 匹配规则建议 -- 只是建议, 不代表要完全遵守

- 分隔符 = 空白 / `_` / 行首尾; 关键词必须是独立 token (`牛奶done` 不匹配, `牛奶 done` 匹配).
- 以"框"结尾且在 `key.yaml` 中 = 框词 (可交互状态框); 其余 = 图标.
- 整段文本只有一个词时, 这个词不认作图标/框词 (当正文); 时间戳/链接不受此限.
- `1.1`-`9.9` 是普通图标条目 (小数编号徽标).

## 3 库开发

#### 3.1 设计

* key.yaml 这里可以增删关键字

```yaml
# key.yaml 
# 格式: 关键词 : 图标名
脑图: 脑图
mindmap: 脑图
mm: 脑图
```

* macos.yaml  
  * macos使用的图标, 他需要提供key.yaml里面的所有图标名对应的svg
  * 如果需要增加图标, 则需要修改本文件
  * 如果要为ios(或者你自己的xxxtheme)单独做一套, 则需要新建ios.yaml或者xxxtheme.yaml

```yaml
# macos.yaml 
# 格式: 图标名 : SVG
脑图: |
  <svg ...>...</svg>
方格旗右杆: |
  <svg ...>...</svg>
```



### 3.2 语言包开发

- python
  -  pip 包配置: `pyproject.toml` 
  - 调用方使用生成的 `cat/_data.py`
  - 相关文件: cat/python
- `swift
  -  调用方使用生成的 `Data.swift`;
  -  包描述 `Package.swift` 在**仓库根**, target 指到 `openlib/cat/swift/Sources/Cat`.
  - 相关文件: cat/swift
- 开发其他语言, 比如ruby
  - 类似范式, 添加ruby目录
  - 生成你需要的数据文件.
  - 写好对应的配置
  - `tools/build.py`(或者你提供的其他脚本) 生成数据文件

### 3.3 生成

```sh
# 改了 YAML 后跑 `` (需 pyyaml), 重新生成 `python/cat/_data.py` 和 `swift/Sources/Cat/Data.swift`. 两个数据文件入库, 消费方运行时不依赖 YAML .

python3 tools/build.py 
# 如果没装pyyaml, 那么要安装

# 打semver


```







### 4 设计理由

1. svg放一个文件, 是因为未来各个平台的svg可能不同, 甚至于不同的theme, svg都可能不同, 如果是散落的文件, 整体的维护就会非常痛苦, 所以我宁肯冗余他, 比如咱们的svg就是macos.yaml
   1. 由此, 关键字yaml和svgyaml要分开的.
2. 之前的改良格式是错误的:

```yaml
# 改良的格式是错的, svg:[key1, key2...]
脑图: [脑图, mindmap, mm]
# 不能保证keywords的唯一性

# 这个初始格式才是正确的格式:
脑图: 脑图
mindmap: 脑图
mm: 脑图
# 这个能保证key的唯一性. 
```



### 图标清单

| 图标名 | 含义 | 触发关键词示例 |
| ------ | ---- | -------------- |
| 上升 | 上升箭头 | ^^, 升, 上升, 进阶 |
| 灵感灯泡 | 灯泡 | 000, 灯, 灵感, 灯泡 |
| 惊叹之心 | 感叹号 | !!, 惊叹, 感叹 |
| 问号 | 问号 | ??, 问号, 疑问 |
| 刀叉 | 餐饮 | xx, 刀叉, 餐饮 |
| 红叉 | 无背景手写批改叉, 与对钩同色 | 错 |
| 垃圾桶 | 无盖无纹路的单线开口废纸篓 | 废除, 废弃 |
| 改装 | 单线扳手, 可改装/可换件 | 改装, 可以改装, fix, mod, kit, 可改 |
| 微调 | 单线三滑杆, 可微调参数 | 微调, 可以微调, turn, tune, adj, 可调 |
| 直系 | 直系祖先 | 祖先, 直系 |
| 旁系 | 旁系 | 兄弟, 旁系, 叔叔, 叔伯, 伯伯, 叔, 伯, 舅舅, 舅, 姨, 姑 |
| 旁系后代 | 旁系的后代 | 旁系后代, 家族后代, 侄子, 侄女, 侄, 外甥 |
| 分叉 | 分岔路 | .., 歧路, 分叉, 选择 |
| 对钩 | 完成勾 | 钩, 对, ok, oo, vv |
| 方格旗右杆 | 终点旗 | done, dd, 完成, 终点 |
| 蘑菇云 | 爆炸 | 爆, 爆炸, 核弹 |
| 交叉剑 | 战斗 | XX, 击败, 胜利, 剑 |
| 击杀 | 击杀 | ##, 击杀, 杀 |
| 稻穗 | 收获 | 收获, 稻穗, 成功, 终局 |
| todo | 待办 | todo, 待办, 计划 |
| ing | 进行中 | ing, 进行, 进行中 |
| 沙漏 | 待定 | 待定, __, == |
| ai | AI/思考 | AI, ai, 脑, 思考 |
| 脑图 | 中心节点 + 左右子树 (双边脑图) | 脑图, mm, mindmap |
| 睡眠 | 暂缓 | 暂缓, hold, 睡眠 |
| 骰子 | 随机 | 骰子 |
| 路 | 通路 | 路, 通路, \|\|, 管道 |
| 红旗 | 标记 | %%, 说明 |
| 北斗 | 注释 | 注释, // |
| 星星 | 星标 | **, 星, 收藏 |
| 本子 | 文档 | 文档, 笔记, doc, note |
| 毛选 | 手册 | 手册, 毛选 |
| 苏联 | 备注 | 备注, 苏联 |
| 棋谱 | 棋谱 | 棋谱 |
| no0-no9, no81-no86 | 数字编号 | 00-99, 81-86 |
| 1.1-9.9 | 小数编号徽标, 彩色圆 + 数字文本 | 1.1-9.9 (共 81 个) |
