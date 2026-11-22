# cat 维护指南

面向要改数据、加语言包、发版的人。只想用库看 [cat使用指南.md](cat使用指南.md)。

## 1. 数据源

唯一手改的数据源是两个 YAML：

- `key.yaml` -- 他描述关键字和图标名之间的多对一关系, 关键字必须唯一

```yaml
# 格式: 关键词: 图标名
脑图: 脑图
mindmap: 脑图
mm: 脑图
```

- `macos.yaml` -- 这是一类yaml, 表明图标名和他的svg之间的一对一关系, 可能有很多, 例如还可以有: 
  - ios.yaml  
  - dark_theme.yaml 

```yaml
# 格式: 图标名: <svg ...>...</svg>
脑图: |
  <svg ...>...</svg>
```

为什么分开：同一图标在不同平台/主题下 SVG 可能不同，关键词表不变；一个图标一个 YAML 块，比散落的 SVG 文件好维护。

为什么关键词表是「一个关键词一行」：这种方向 key 天然唯一。反过来写 `图标: [词1, 词2]` 无法保证关键词唯一，是错误格式。

新增平台/主题：复制 `macos.yaml` 为 `ios.yaml` / `macos-dark.yaml`，`key.yaml` 不动。注意 build 目前只读 `macos.yaml`，加新主题时要在 `tools/build.py` 里加读取和输出逻辑。

## 2. 常见改动

### 加关键词（复用已有图标）

`key.yaml` 加一行 `新词: 已有图标名`，跑 build。

### 加图标

1. `macos.yaml` 加 `新图标名: |` + SVG。
2. `key.yaml` 至少加一个指向它的关键词。
3. 跑 build。图标没被任何关键词引用会报错。

### 改 SVG

只改 `macos.yaml` 对应块，跑 build。

## 3. 生成

```sh
python3 -m pip install pyyaml        # 只需一次
python3 openlib/cat/tools/build.py   # 在仓库根执行
```

生成并入库：

- `python/cat/_data.py` —— Python 数据
- `swift/Sources/Cat/Data.swift` —— Swift 数据
- `图标清单.md` —— 完整图标/关键词对照表

校验（任一失败直接报错）：

- 重复 key
- 值不是字符串（数字/布尔要加引号）
- `key.yaml` 引用了 `macos.yaml` 没有的图标
- `macos.yaml` 有图标没被任何关键词引用

生成物必须提交：pip 和 SPM 直接消费仓库，不会替我们跑 build。不要手改生成物。

## 4. 语言包

- Python
  - 包配置 `python/pyproject.toml`，模块 `python/cat/`
  - 手写 `__init__.py`，生成 `_data.py`
  - 公开名：`关键词`、`图标`
- Swift
  - 包描述 `Package.swift` 在**仓库根**，target 指 `openlib/cat/swift/Sources/Cat`
  - 手写 `Cat.swift`，生成 `Data.swift`
  - 公开名：`keywords`、`icons`、`icon(for:)`
- 其他语言
  - 目录名用纯拉丁（兼容 nuitka 等打包工具）
  - 写该语言的包描述和数据入口
  - 在 `tools/build.py` 加一个写出函数
  - 生成的数据文件同样入库

## 5. 发版

Python 和 Swift 都把 git tag 当版本源；SPM 不读 `Package.swift` 里的版本号。

1. 改 `python/pyproject.toml` 的 `version`。
2. 提交所有改动（含生成物）。
3. 打并推送 tag：

```sh
git tag v0.1.0
git push origin v0.1.0
```

4. 消费方即可用 `@v0.1.0` / `from: "0.1.0"`。

当前仓库还没有 tag，`cat` 也还没合并进默认分支；发布前消费方只能用本地 clone。打 tag 并合并后，才可用版本号或默认分支。

## 6. 不要做

- 不要手改 `_data.py` / `Data.swift` / `图标清单.md`。
- 不要改 Python 公开名 `关键词` / `图标`，也不要改 Swift 的 `keywords` / `icons` / `icon(for:)`；消费方已依赖，要改先协调。
- 不要漏提交生成物，否则 `pip install` / `swift build` 会坏。
- `样例代码和设计/` 不参与构建，不要被任何包引用。
