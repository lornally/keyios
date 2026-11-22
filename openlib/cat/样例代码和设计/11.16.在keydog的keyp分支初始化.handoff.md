# cat 交接

## 这是什么

icon 关键词标准: `key.yaml` (关键词 → 图标名, key 唯一) + 主题 yaml (`macos.yaml` / `ios.yaml` / ...: 图标名 → SVG).
各语言目录把它包装成该语言的原生包, 消费方用自己语言的工具链引入.

现有消费方: keyp 的 `code/s9svgtxt.py` (`from cat import 关键词, 图标`).

## 目录

- `key.yaml` + 主题 yaml (`macos.yaml`, `ios.yaml`, ...) —— **唯一手改的数据源**. 值必须是字符串 (数字/布尔要加引号). 所有主题都要完整覆盖 `key.yaml` 的图标名.
- `tools/build.py` —— YAML → `python/cat/_data.py` + `swift/Sources/Cat/Data.swift` + `ruby/lib/cat/data.rb` + `图标清单.md`. 需要 `pyyaml`.
- `python/` —— pip 包: `pyproject.toml` + `cat/__init__.py` (手写) + `cat/_data.py` (生成).
  本地: `pip install <本目录>/python`; 从 git: `pip install "git+https://github.com/lornally/keyios.git@v0.1.0#subdirectory=openlib/cat/python"`.
  然后 `from cat import 关键词, 图标`. `build/`、`*.egg-info/`、`__pycache__/` 不入库.
- `swift/Sources/Cat/` —— SPM 源码: `Cat.swift` (手写) + `Data.swift` (生成); 包描述 `Package.swift` 在**仓库根** (mios/keyios 根, target 指 `openlib/cat/swift/Sources/Cat`).
  用法: `.package(url: "https://github.com/lornally/keyios.git", from: "0.1.0")`, `import Cat`, 用 `keywords` / `icons` / `icon(for:)`.
- `ruby/` —— gem: `cat.gemspec` + `lib/cat.rb` (手写) + `lib/cat/data.rb` (生成).
  用法: `require "cat"`, 用 `Cat::KEYWORDS` / `Cat::ICONS` / `Cat.svg`.
- `样例代码和设计/` —— 设计稿/样例, 文件名故意中文, 不参与构建, 不要被任何包引用.
- `cat使用指南.md` / `cat维护指南.md` —— 使用与维护文档.
- `图标清单.md` —— build 生成的完整图标/关键词对照表.

## 改数据后的唯一流程

```sh
python3 tools/build.py
```

校验 (任一失败直接报错): 重复 key、非字符串值、主题 yaml 缺 key.yaml 的图标、主题 yaml 有多余图标.
然后提交: `key.yaml` + 所有主题 yaml + `python/cat/_data.py` + `swift/Sources/Cat/Data.swift` + `ruby/lib/cat/data.rb` + `图标清单.md`.

## 生成物要不要入库

**要**. `python/`、`swift/`、`ruby/` 的源码与生成物都要入库:
- 手写部分: pyproject / `__init__.py` / Package.swift / Cat.swift / cat.gemspec / `lib/cat.rb`.
- 生成部分: `_data.py` / `Data.swift` / `data.rb` / `图标清单.md` —— 也必须提交, 因为 pip / SPM / Bundler 直接消费仓库,
  不会替我们运行 `tools/build.py`. 不入库会导致安装/构建直接坏掉.
- 不要入库: `build/`、`*.egg-info/`、`__pycache__/`、`*.gem`. 见 `python/.gitignore` / `ruby/.gitignore`.

## 不要做

- 不要手改 `_data.py` / `Data.swift` / `data.rb` / `图标清单.md`.
- 不要改 Python 模块名 `cat` 或公开名 (`关键词` / `图标`), 不要改 Swift 的 `keywords` / `icons` / `icon(for:)`,
  也不要改 Ruby 的 `Cat::KEYWORDS` / `Cat::ICONS` / `Cat.svg`; 消费方已依赖. 要改先协调.
- 新增语言: 目录名纯拉丁; 手写该语言的包描述; 在 `tools/build.py` 加一个写出函数; 生成的数据文件同样入库.

## 现状

- 471 个关键词, 173 个图标 (含 81 个 `1.1`-`9.9` 小数徽标).
- 数据来自原 keyp 的 `s9svgtxt.py`.
- Swift 包已用 `swift build` 验证编译通过.
- Ruby 包已用 `ruby -c` / `require "cat"` / `gem build` 验证通过.
- 主题 yaml 已用 build 的覆盖校验 (`macos.yaml` + `ios.yaml`).

## 消费方联动

- keyp 的 pysidenv 是 editable 安装: 改 YAML 并重跑 `tools/build.py` 后立即生效.
- keyp 的打包 venv 是拷贝安装: cat 更新后需要重新 `pip install <本目录>/python`.
