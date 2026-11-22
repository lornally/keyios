## f7_dog_link_test

### 测什么

f7_dog_link 模块的链接解析纯函数.

### 测试用例列表

| # | 前置条件 | 操作 | 预期 |
|---|---------|------|------|
| 1 | txt = "xxx.dog" | 有链接(txt) | True |
| 2 | txt = "普通文本" | 有链接(txt) | False |
| 3 | txt = "你的名字 xxx.dog" | 有链接(txt) | True |
| 4 | txt = "xxx.dog" | 链接目标(txt) | "xxx.dog" |
| 5 | txt = "你的名字 xxx.dog" | 链接目标(txt) | "xxx.dog" |
| 6 | txt = "xxx.dog" | 展示文本(txt) | "xxx" |
| 7 | txt = "你的名字 xxx.dog" | 展示文本(txt) | "你的名字" |
| 8 | txt = "普通文本" | 展示文本(txt) | "普通文本" |
| 9 | txt = "分支名 分支名.dog" | 链接目标(txt) | "分支名.dog" |
| 10 | txt = "分支名 分支名.dog" | 展示文本(txt) | "分支名" |
| 11 | txt = "路径/带斜线.dog" | 有链接(txt) | False (文件名不含路径分隔符) |
| 12 | txt = "my file.dog" | 有链接(txt) | True (展示名 + 链接, 空格分隔, 链接到 file.dog) |
| 13 | txt = "xxx.dog", current="/a/b/c.dog" | resolve_link(txt, current) | "/a/b/xxx.dog" |
| 14 | txt = "名字 sub.dog", current="/a/b/c.dog" | resolve_link(txt, current) | "/a/b/sub.dog" |
| 15 | txt = "带图标 done" | 有链接(txt) | False (图标关键词不是链接) |
| 16 | txt = "有.dog在中间 后面" | 有链接(txt) | False (.dog 不在端上) |
| 17 | txt = ".dog" | 有链接(txt) | False (没有文件名部分) |
| 18 | txt = "xxx.dog done" | 有链接(txt) | True (简洁格式 + 尾缀图标, 顺序不限) |
| 19 | txt = "xxx.dog done" | 展示文本(txt) | "xxx" (简洁格式: 展示名取文件名主干) |
| 20 | txt = "26-09-01_日记" | 展示文本(txt) | "日记" (root=文件名形态: 戳与正文粘在同一段) |
| 21 | txt = "xxx.dog 买牛奶" | 有链接 / 展示文本 | True / "买牛奶" (链接放头部也认, 11.9) |
| 22 | txt = "done 买牛奶" | 拆修饰符内容(txt) | ("买牛奶", [], ["done"]) (图标放头部也认) |
| 23 | txt = "买牛奶 22-08-08" | 展示文本 / 取时间戳 | "买牛奶" / "22-08-08" (时间戳放尾部也认) |
| 24 | txt = "22-08-08 11" | 展示文本 / 拆修饰符内容 | "" / ("", [], ["11"]) (用户例子: 戳+图标, 无正文) |
| 25 | txt = "买牛奶 xxx.dog 后面" | 有链接(txt) | False (链接夹在正文中间, 不在端上) |

### 括号链接组 (RD20 §2.4)

| # | 输入 | 操作 | 预期 |
|---|------|------|------|
| 1 | `前缀 展示名 [26-8-9 15:33 牛奶帝国 !! 00.dog] 11 ing` | 链接目标 | `26-8-9-15_33_牛奶帝国_!!_00.dog` (整组一个文件名) |
| 2 | `[26-08-19 日记.dog]` | 展示文本 | `日记` (整行只有这一个链接 → 回退用组内展示名) |
| 3 | `展示名 [26-08-19 日记.dog]` | 展示文本 | `展示名` (组是修饰符, 不贡献展示文本 — RD20 §2.4) |
| 4 | `[26-8-9 15:33 牛奶帝国 !! 00.dog]` | 拆修饰符内容 | display=`牛奶帝国`, icons=`["!!", "00"]` (括号里的图标照常识别; 文件名主干 `00` 也是图标) |
| 5 | `买牛奶 [笔记]` | 有链接 / 展示文本 | False / 原样 (用户自己的括号不是链接组) |
| 6 | `26-09-01_日记` | 展示文本 | `日记` (空格和_等价: 戳与正文粘在同一段) |
| 7 | `[done.dog]` | 拆修饰符内容 | `("done", ["done.dog"], [])` (组内 stem 只有一个词: 不是图标, 是展示名; RD20 §1.2) |

### 导出拆分 (RD12 导出)

| # | 输入 | 文件名主干 | 正文其余 | 尾缀图标 |
|---|------|-----------|---------|---------|
| 1 | `26-09-12-15:23 有个展示名 你的名字 !! xx` | `你的名字` | `26-09-12-15:23 有个展示名` | `!!` `xx` |
| 2 | `26-09-12-15:23 你的名字 !! xx` | `你的名字` | `26-09-12-15:23` | `!!` `xx` |
| 3 | `xxx ooo` | `ooo` | `xxx` | — |
| 4 | ` 已办框` (只剩前缀) | `已办框` | - | - |

### 视觉回归 (s8icon_test): icon_keywords 反映 icons_update 逻辑

`t2_support.icon_keywords` 模拟 `icons_update`: 完整文本 → 前缀图标 + 尾缀图标 (两端都认).

| # | 输入 | 预期 icon_keywords | 说明 |
|---|------|-------------------|------|
| 1 | `26-08-20 todo框 买牛奶` | `["todo框"]` | 时间戳+框词共存, 前缀图标可见 |
| 2 | `todo框 26-08-20 买牛奶` | `["todo框"]` | 框词在前也能识别 |
| 3 | `done 买牛奶` | `["done"]` | 前缀普通图标 |
| 4 | `买牛奶 done` | `["done"]` | 尾缀普通图标 |

### bookmark 并入 security_scope.json (2026-08-09)

| # | 前置条件 | 操作 | 预期 |
|---|---------|------|------|
| 21 | 目标存在, s9bookmark.存凭证(child) 后重命名 | resolve_link_with_bookmark 反复 3 次 | 每次追踪到新文件名 (凭证化 + re-key 老凭证) |
| 22 | 目标存在, store 为空 | resolve_link_with_bookmark 一次 | 返回目标路径, **store 不被改动** (resolve 纯读, 不在 resolve 建/刷新 bookmark) |
| 23 | 目标存在, s9bookmark.存凭证(child) | 检查 security_scope.json | 存凭证 存的 scoped 凭证能被普通 resolve 解析回原路径 |
| 24 | 测试环境 | _isolate_bookmarks() | scope store 指向 link_bm_test_ 临时目录, 绝不碰生产 ~/.keydog/security_scope.json |

### 父链接区写回: 父在形前的顺序契约 (R2 §1)

父链接同步直接改磁盘文本, 若把补全的父区附在文件最尾, 会推到既有形区之后 → 形父顺序颠倒 → 解析错乱.

| # | 前置条件 | 操作 | 预期 |
|---|---------|------|------|
| 25 | 文件 `A\n 子\n形\nspine` | add_parent_ref(总览.dog) | 父区插在形区前, 含总览.dog |
| 26 | 文件 `A\n父\n旧.dog\n形\nspine` | add_parent_ref(新.dog) | 父区含新旧两个父, 不混入形区内容, 形区保留 |
| 27 | 文件 `A\n父\n旧.dog\n形\nspine` | remove_parent_ref(旧.dog) | 只剩 `A\n形\nspine`, 父区不残留垃圾 |

### 运行方式

```
cd code && python -m pytest f7_dog_link_test.py -v
```

### 阶段备注

阶段 6.x, 与 f7_dog_link.py 配对.
