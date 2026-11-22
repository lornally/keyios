# cat 维护指南

面向要改数据、加语言包、发版的人。只想用库看 [cat使用指南.md](cat使用指南.md)。

## 1. 数据源

手改的数据源是两类 YAML。

### 1.1 key.yaml

关键词 → 图标名，多对一；关键词必须唯一。

```yaml
# 格式: 关键词: 图标名
脑图: 脑图
mindmap: 脑图
mm: 脑图
```

### 1.2 主题 yaml

图标名 → SVG，一对一；每个平台/主题一个文件。目前有：

- `macos.yaml` —— 基础主题，Python/Swift/Ruby 数据都从它生成。
- `ios.yaml` —— 样例，目前内容与 `macos.yaml` 相同，按需替换。

还可以加 `macos-dark.yaml` 等。

```yaml
# 格式: 图标名: |
#   <svg ...>...</svg>
脑图: |
  <svg ...>...</svg>
```

### 1.3 设计理由

1. 为什么不维护成很多 svg 文件：
   - 无法用中文给 svg 文件命名；英文的 snake/bbq/camel 都唠叨，不利于表达含义。
   - 多个主题/平台共用同一个 svg 会让维护变复杂；每个主题/平台一个 yaml 更清晰。
2. 为什么关键词表不写成 `图标名: [关键词1, 关键词2]`：
   - 这种写法无法保证关键词唯一。关键词不唯一时，它对应的 svg 会变成随机选择。

### 1.4 新增平台/主题（以 ios.yaml 为样例）

```sh
cp openlib/cat/macos.yaml openlib/cat/ios.yaml
# 然后把 ios.yaml 首行改成:
# iOS 平台的图标: 图标名 → SVG.
```

1. `key.yaml` 不动。
2. 跑 build。build 自动读取所有 `*.yaml`（除 `key.yaml`），校验每个主题都完整覆盖 `key.yaml` 的图标名。
3. 目前 Python/Swift/Ruby 数据只从 `macos.yaml` 生成；其它主题只做覆盖校验。要发布某主题的数据包，在 `tools/build.py` 加对应输出。

## 2. 数据维护

### 2.1 加关键词（复用已有图标）

给 `key.yaml` 加一行：

```yaml
# 格式: 关键词: 图标名
脑图: 脑图
mindmap: 脑图
mm: 脑图

# 给脑图这个图标新增关键词
思维导图: 脑图
```

### 2.2 加图标

以新增 `新图标` 为例。

1. `key.yaml` 加一个关键词：

   ```yaml
   新词: 新图标
   ```

2. 每个主题 yaml（`macos.yaml`、`ios.yaml`...）都加同名图标。SVG 不要写 `font-family`，见 2.3：

   ```yaml
   新图标: |
     <svg ...>...</svg>
   ```

3. 跑 build。图标没被任何关键词引用会报错。

### 2.3 改 SVG

- 不要写字体指定（`font-family` / `font-face` / `font:`）：不能假定用户系统有该字体。文字只保留 `font-size` / `fill`，让渲染器用默认字体。
- 改对应主题 yaml 的块，跑 build；build 会直接拒绝带字体指定的 SVG。

## 3. 语言包维护

### 3.1 已有语言包

- Python
  - 包配置 `python/pyproject.toml`，模块 `python/cat/`
  - 手写 `__init__.py`，生成 `_data.py`
  - 公开名：`关键词`、`图标`
- Swift
  - 包描述 `Package.swift` 在**仓库根**，target 指 `openlib/cat/swift/Sources/Cat`
  - 手写 `Cat.swift`，生成 `Data.swift`
  - 公开名：`keywords`、`icons`、`icon(for:)`
- Ruby
  - 包描述 `ruby/cat.gemspec`
  - 手写 `ruby/lib/cat.rb`，生成 `ruby/lib/cat/data.rb`
  - 公开名：`Cat::KEYWORDS`、`Cat::ICONS`、`Cat.svg`

### 3.2 开发新的语言包（以 ruby 为样例）

现成样例 `ruby/`：

```text
ruby/
├── cat.gemspec          # 包描述
└── lib/
    ├── cat.rb           # 手写入口
    └── cat/
        └── data.rb      # build 生成
```

照抄这四步：

1. 新建 `xxx/`，目录名用纯拉丁（避免被打包工具坑）。
2. 写该语言的包描述和数据入口，公开名固定（参考 `ruby/lib/cat.rb`）。
3. 在 `tools/build.py` 加 `写xxx(关键词表, 图标表)`，并在 `__main__` 调用。
4. 跑 build，提交生成的数据文件。

## 4. 生成

```sh
python3 -m pip install pyyaml        # 只需一次
python3 openlib/cat/tools/build.py   # 在仓库根执行
```

生成并入库：

- `python/cat/_data.py` —— Python 数据
- `swift/Sources/Cat/Data.swift` —— Swift 数据
- `ruby/lib/cat/data.rb` —— Ruby 数据
- `图标清单.md` —— 完整图标/关键词对照表

校验（任一失败直接报错）：

- 重复 key
- 值不是字符串（数字/布尔要加引号）
- 主题 yaml 缺 `key.yaml` 里的图标
- 主题 yaml 有多余图标（没被任何关键词引用）
- SVG 里指定了字体（`font-family` / `font-face` / `font:`）

生成物必须提交：pip / SPM / Bundler 直接消费仓库，不会替我们跑 build。不要手改生成物。

## 5. 发版

Python、Ruby 的包版本写在各自配置里；SPM 只认 git tag，不读 `Package.swift` 的版本号。

下面以 `0.1.0` → `0.1.1` 为例。

1. 改版本号：

   ```toml
   # python/pyproject.toml
   version = "0.1.1"
   ```

   ```ruby
   # ruby/cat.gemspec
   spec.version = "0.1.1"
   ```

2. 提交所有改动（含生成物）。

3. 打 tag 前先看现有 tag：

   ```sh
   git tag                      # 本地 tag
   git ls-remote --tags origin  # 远程 tag
   git fetch --tags             # 同步

   # v0.1.1 已存在就换下一个版本号，如 v0.1.2
   ```

4. 打并推送 tag：

   ```sh
   git tag v0.1.1
   git push origin v0.1.1
   ```

5. 消费方锁这个版本：

   ```sh
   pip install "git+https://github.com/lornally/keyios.git@v0.1.1#subdirectory=openlib/cat/python"
   ```

   ```swift
   .package(url: "https://github.com/lornally/keyios.git", from: "0.1.1")
   ```

   ```ruby
   # Gemfile
   gem "cat", git: "https://github.com/lornally/keyios.git", tag: "v0.1.1", glob: "openlib/cat/ruby/*.gemspec"
   ```

## 6. 不要做

- 不要手改 `_data.py` / `Data.swift` / `data.rb` / `图标清单.md`。
- 不要改 Python 公开名 `关键词` / `图标`，不要改 Swift 的 `keywords` / `icons` / `icon(for:)`，不要改 Ruby 的 `Cat::KEYWORDS` / `Cat::ICONS` / `Cat.svg`；因为消费方已依赖。
- 不要在 SVG 里写字体指定（`font-family` / `font-face` / `font:`）；不能假定用户系统有该字体。
- `key.yaml` 和主题 yaml 的增删改要公告。
- 生成的 Python/Swift/Ruby 代码要提交，别人实际依赖的是这些生成代码。
- 中文名的目录/文件名不参与编译，不要被代码引用。

## 7. 改动总流程

1. 改 YAML，见第 2 节。
2. 跑 build，见第 4 节。
3. 发版，见第 5 节。
