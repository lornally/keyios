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

### 1.1 设计理由

1. 为什么不维护成很多svg文件：

   1. 这样会导致无法使用中文给svg文件命名. 英文的snake/bbq/camel都非常唠叨, 不利于含义表达.

   1. 这样会导致多个theme/平台的维护变复杂, 大家都用同一个svg就会导致这个svg的维护复杂, 不如每个theme/平台一个yaml简洁清晰.

2. 为什么关键词表不写成: `图标名: [关键词1, 关键词2]`：

   * 因为这种写法无法保证关键词唯一. 会导致他对应的svg图标成为一个随机选择.

### 1.2 新增平台/主题：

1. 复制 `macos.yaml` 为 `ios.yaml` / `macos-dark.yaml`，`key.yaml` 不动。
2. 在 `tools/build.py` 里加此yaml的读取和输出逻辑。
3. 特别注意, 这个yaml要完全覆盖key.yaml中的图标词范畴.

## 2. 数据维护

> 参考: 5. 改动流程

### 2.1 加关键词（复用已有图标）

1. 给key.yaml加一行

```yaml
# 格式: 关键词: 图标名
脑图: 脑图
mindmap: 脑图
mm: 脑图

#  这里给脑图这个图标, 新增了思维导图这个关键词
思维导图: 脑图
```

### 加图标

1. `macos.yaml` 加 `新图标名: |` + SVG。
2. `key.yaml` 至少加一个指向它的关键词。
3. 跑 build。图标没被任何关键词引用会报错。

### 改 SVG

只改 `macos.yaml` 对应块，跑 build。

## 3. 语言包维护

### 4.1 已有的语言包

- Python
  - 包配置 `python/pyproject.toml`，模块 `python/cat/`
  - 手写 `__init__.py`，生成 `_data.py`
  - 公开名：`关键词`、`图标`
- Swift
  - 包描述 `Package.swift` 在**仓库根**，target 指 `openlib/cat/swift/Sources/Cat`
  - 手写 `Cat.swift`，生成 `Data.swift`
  - 公开名：`keywords`、`icons`、`icon(for:)`

### 4.2 开发新的语言包

- 目录名用纯拉丁（避免被打包工具坑）
- 写该语言的包描述和数据入口
- 在 `tools/build.py` 加一个写出函数
- 生成的数据文件同样入库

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



## 5. 发版

Python 和 Swift 都把 git tag 当版本源；SPM 不读 `Package.swift` 里的版本号。

1. 改 `python/pyproject.toml` 的 `version`。
2. 提交所有改动（含生成物）。
3. 打并推送 tag：

```sh
# 查看当前tag,  这样是所有的tag吗 ?? 
git tag 
# 打一个新的tag.
git tag v0.1.0
git push origin v0.1.0
```

4. 消费方即可用 `@v0.1.0` / `from: "0.1.0"` 锁版本。

## 6. 不要做

- 不要手改 `_data.py` / `Data.swift` / `图标清单.md`。
- 不要手改/删:  Python 公开名 `关键词` / `图标`， Swift 的 `keywords` / `icons` / `icon(for:)`；这些都是生成内容.
- key.yaml和平台/theme.yaml 的增删改要加公告.
- 生成的python/swift....语言代码也要在库中被提交, 因为别人实际依赖的是这些生成的代码.
- 中文名的目录/文件名不参与编译, 不要被代码引用

## 7. 改动总流程分3步

```sh
# 1. 修改yaml等, 参见: 段落2-常见修改, 短缩4-语言包维护

# 2. 编译, 参见: 段落3, 生成
python3 openlib/cat/tools/build.py   # 在仓库根执行
# 3. 发布, 参见: 段落5, 发版
git tag v0.1.0
git push origin v0.1.0
```



