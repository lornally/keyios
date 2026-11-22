# Ruff 格式化配置说明

## 背景

2026年 ruff 升级到 0.15+ 后，Cmd+S 保存时开始破坏本项目的紧凑代码风格。
根本原因: ruff VSCode 扩展接管了格式化和 import 排序，旧配置全部失效。

## 当前方案 (2026-05-21)

**保存时跑 ruff format + lint fix + isort，三者统一，保存即最终格式。**

### 关键约定: 尾随逗号控制分行

ruff format 判断是否保持多行的唯一信号是**尾随逗号**(trailing comma):
- 有尾随逗号 → 永远保持多行展开
- 没有尾随逗号 + 行长够 → 压成一行

```python
# 没有尾随逗号 → 会被压成一行
with patch("module.func", return_value=("", "")):

# 有尾随逗号 → 保持多行
with patch(
    "module.func",
    return_value=("", ""),
):
```

**规则: 想保持多行就加尾随逗号。** 这是唯一的控制手段。

### ruff format 会做的事(接受即可)

1. 函数内 import 后插空行 — 符合 PEP 8，清晰
2. 分号拆成多行 — `a(); b()` → 两行
3. 顶层函数/类前 2 个空行

### .vscode/settings.json

```jsonc
"[python]": {
    "editor.formatOnSave": true,
    "editor.defaultFormatter": "charliermarsh.ruff",
    "editor.codeActionsOnSave": {
        "source.organizeImports": "always",  // ruff isort
        "source.fixAll": "always"            // ruff lint autofix
    }
}
```

执行顺序: organizeImports → fixAll → format。三者不冲突。

## pyproject.toml 配置结构 (ruff 0.15+)

```toml
[tool.ruff]
line-length = 320          # lint + format 共用
indent-width = 4
preview = true

[tool.ruff.lint]           # ← 必须放这里，顶层已废弃
fixable = ["F401", "I001"]
ignore = ["E", "W", ...]
select = [...]

[tool.ruff.lint.isort]     # ← ruff 内置 isort，不读 [tool.isort]
force-single-line = false  # 保持 from x import a, b, c 紧凑写法
force-sort-within-sections = true
lines-after-imports = 2    # 匹配 ruff format(顶层函数前要2空行)
split-on-trailing-comma = false

[tool.ruff.format]
quote-style = "preserve"
skip-magic-trailing-comma = false  # 尾随逗号=保持多行
```

### 关键: lines-after-imports 必须为 2

isort 和 format 对"import 后空几行"有各自的要求:
- ruff format: 顶层函数前必须 2 空行 (PEP 8)
- isort lines-after-imports: 控制 import 块后空几行

如果设为 1，isort 删空行 → format 加回来 → 每次保存都变，死循环。
设为 2 才能和 format 一致，保存幂等。

## 踩坑记录

### 坑1: `[tool.isort]` 被忽略

**现象**: import 被乱排序或拆成每行一个。
**原因**: ruff 扩展接管了 `source.organizeImports`，走 ruff 内置 isort，
只读 `[tool.ruff.lint.isort]`，完全不看独立 isort 的 `[tool.isort]` 段。
**修复**: 在 `[tool.ruff.lint.isort]` 配置等效选项。

### 坑2: lint 配置顶层已废弃

**现象**: deprecation warning，行为可能不一致。
**原因**: ruff 0.4+ 拆分 lint/format 子系统，`fixable`/`ignore`/`select` 必须在 `[tool.ruff.lint]`。
**修复**: 移到 `[tool.ruff.lint]`。

### 坑3: `skip-magic-trailing-comma = true` 摧毁多行

**现象**: 刻意分行的参数被压成一行。
**原因**: true = 忽略尾随逗号信号 = 只要行长够就压。line-length=320 几乎所有行都够。
**修复**: 设为 false。用尾随逗号控制哪些保持多行。

### 坑4: `[tool.ruff.format]` 里不能写 `line-length`

**现象**: schema validation error。
**原因**: line-length 全局共享，只能写在 `[tool.ruff]` 顶层，format 自动继承。
**修复**: 只在顶层写。

### 坑5: `force-single-line = true` 含义反直觉

**现象**: 设了之后 import 反而变多行。
**原因**: 意思是"每个 name 独占一行"，即 `from x import a, b, c` 拆成三条 `from x import a`。
不是"保持原来的单行写法"。
**修复**: 设为 false。配合 line-length=320，紧凑 import 自然保持一行。

### 坑6: isort 和 format 对空行数不一致会死循环

**现象**: 每次保存都改文件(import 后空行数反复变)。
**原因**: isort `lines-after-imports=1` 删空行，format 要求顶层函数前 2 空行又加回来。
**修复**: `lines-after-imports = 2`，和 format 保持一致。
