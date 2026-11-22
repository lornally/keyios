"""
f7_dog_link: 子链接解析 + 两端修饰符内容解析 + 展示文本. 纯函数, 不依赖 Qt.
修饰符 = 时间戳/图标/框词/链接, 两端都认, 任意顺序 (RD20 §1).
"""

import logging
import os
import re

from f7_stamp import 拆修饰符, 是框词, 是图标
import s9bookmark
from s9bookmark import 找新位置

from f2_dog_io import PARENT_SEPARATOR, split_tail, tail_text, 摘块, 还块
from s9text import x2_, 分词, 是链接, 是链接组, 链接转内存


_log = logging.getLogger("keydog.parents")


def 取框词图标(tokens):
    """[(kind,tok)] → 框词/图标关键词 (读序, 括号组内的也算)."""
    return [ic for kind, tok in tokens if (info := 修饰符内容(kind, tok)) for ic in info[1]]


def 取框词图标分侧(head, display, tail):
    """两端修饰符 → (前缀图标, 尾缀图标).

    无正文时第一个链接的展示词充当正文 (RD20 §2.4): 这个链接组的组内图标按组内两侧分;
    其余修饰符的图标跟着所在端.
    """
    来源 = next((tok for kind, tok in head + tail if kind == "链"), None) if not display else None
    前缀, 尾缀 = [], []
    for 是前缀, tokens in ((True, head), (False, tail)):
        for kind, tok in tokens:
            if tok == 来源 and 组内内容(tok):
                inner = tok[1:-1]
                stem = inner[:-4] if inner.endswith(".dog") else inner
                h, _, t = 拆修饰符(stem)
                前缀 += 取框词图标(h)
                尾缀 += 取框词图标(t)
            else:
                (前缀 if 是前缀 else 尾缀).extend(取框词图标([(kind, tok)]))
    return 前缀, 尾缀


def 展示文本(txt):
    """锚文本 = 剥掉两端所有修饰符 (时间戳/图标/框词/链接). 整行只有链接时取链接展示名/文件名主干."""
    return 拆修饰符内容(txt)[0]


def 组内内容(tok):
    """`[26-8-19 日记 00.dog]` → (磁盘文件名, 组内展示名, 组内框词/图标); 非链接组则 None.

    组按同一套两端修饰符规则解析 (RD20 §2.4), 但**不贡献展示文本** — 组是修饰符, 展示的是它前面的展示名;
    组内展示名只给"整行只有这一个链接"当简洁格式回退. 组里前缀位置的框词不渲染 (RD20 §4: 点了写不了源状态).
    """
    if not 是链接组(tok):
        return None
    inner = tok[1:-1]
    stem = inner[:-4] if inner.endswith(".dog") else inner  # 解析去掉 .dog: 尾部数字才认得出戳/图标
    head, display, tail = 拆修饰符(stem)
    display, _, icons = _内容([(k, t) for k, t in head if k != "框"] + tail, display)
    return x2_(inner), display, icons


def 修饰符内容(kind, tok):
    """(kind, token) → (链接磁盘名, 框词/图标们, 组内展示名); 非修饰符返回 None (RD20 §2)."""
    if kind == "链":
        if 是链接(tok):
            return tok, [], None
        group = 组内内容(tok)
        if group:
            disk, group_display, group_icons = group
            return disk, group_icons, group_display
        return None
    if kind in ("框", "图"):
        return "", [tok], None
    return None


def _内容(tokens, display):
    """token 列表 + 中段展示 → (展示文本, 链接, 框词/图标).

    links 是磁盘形态 (`[26-8-19 日记.dog]` → `26-8-19_日记.dog`); 第三项按读序, 含组内的框词/图标.
    展示文本为空且只有链接时, 退回第一个链接的展示名 (组内展示名优先, 否则文件名主干) — 简洁格式.
    """
    infos = [(tok, 修饰符内容(kind, tok)) for kind, tok in tokens]
    links = [i[0] for _, i in infos if i and i[0]]
    icons = [ic for _, i in infos if i for ic in i[1]]
    if not display and links:
        first = next(i for _, i in infos if i and i[0])
        display = first[2] or first[0][:-4]
    return display, links, icons


def 拆修饰符内容(txt):
    """两端贪心拆修饰符, 返回 (展示文本, 链接列表, 框词/图标列表).

    修饰符 = 时间戳/图标/框词/链接 (RD20 §1), 两端都认; 读序 = 前缀在前, 尾缀在后.
    展示文本是中间原文切片 — 中间的空白/换行原样 (回车也只是分隔符, 不把它吃掉).
    """
    head, display, tail = 拆修饰符(txt)
    return _内容(head + tail, display)


def 导出拆分(text):
    """导出链接 (RD12): 拆出 (文件名主干, 正文其余, 尾缀框词/图标).

    文件名只取正文**最后一段**; 前缀留在"正文其余"里, 尾缀框词/图标剥出来单独返回 (旧链接被新链接替换).
    整行只有链接时用链接展示名当正文 (简洁格式).
    """
    head, display, tail = 拆修饰符(text)
    icons = 取框词图标(tail)
    if display or not 有链接(text):  # 正文 = 前缀 + 锚文本 (无锚文本时前缀就是正文)
        segments = 分词(" ".join([tok for _, tok in head] + [display]))
    else:  # 整行只有链接: 用链接展示名当正文 (简洁格式)
        segments = 分词(拆修饰符内容(text)[0])
    if not segments:  # 只有修饰符没有正文 (如单个时间戳): 原文当文件名; 空名交调用方兜底
        segments = 分词(text) or [""]
    return segments[-1], " ".join(segments[:-1]), icons


def 有链接(txt):
    """判断文本是否含子链接."""
    _, links, _ = 拆修饰符内容(txt)
    return len(links) > 0


def 链接目标(txt):
    """文本 → 第一个链接文件名 (如 xxx.dog). 无匹配返回空串."""
    _, links, _ = 拆修饰符内容(txt)
    return links[0] if links else ""


def 链接改名后文本(old_text, new_name):
    """链接目标改名后节点文本怎么改 (RD12 §文件改名导致的文本修改). 展示名与旧文件名主干相同时一起改."""
    old_link = 链接目标(old_text)
    if not old_link or old_link == new_name:
        return old_text

    new_token = 链接转内存(new_name)
    # 按 token 替换: 内存里的链接可能写成 `_` 也可能是空格, 不能用 _2x 后的字符串去 replace
    new_text = re.sub(r"\[[^\[\]]*\]|\S+",
                      lambda m: new_token if (是链接(m.group()) or 是链接组(m.group()))
                      and 链接目标(m.group()) == old_link else m.group(), old_text)
    old_stem = old_link[:-4]
    new_stem = new_name[:-4]
    if 展示文本(old_text) == old_stem:
        new_text = new_text.replace(old_stem + " ", new_stem + " ", 1)
        if new_text.startswith(old_stem):
            new_text = new_stem + new_text[len(old_stem):]
    return new_text


def _resolve_link(txt, current_dog_path):
    """解析链接的完整目标路径. 基于当前文件所在目录. 无当前路径返回空串."""
    target = 链接目标(txt)
    if not target:
        return ""
    if not current_dog_path:
        return ""
    current_dir = os.path.dirname(current_dog_path)
    return os.path.join(current_dir, target)


# --- bookmark 追踪 (2026-08-09 并入 security_scope.json, 删 link_bookmarks.json) ---
# 链接凭证与授权凭证同存 ~/.keydog/security_scope.json: save_link_bookmark 已被 s9bookmark.存凭证 取代.
# resolve 纯读, 移动跟踪由 s9bookmark.找新位置 re-key 老凭证.


def resolve_link_with_bookmark(txt, current_dog_path):
    """解析链接路径, 文件不存在时尝试 bookmark 恢复. 纯读: 不在此建/刷新 bookmark.
    无当前路径 (help/proto 等无盘文件) 时凭文件名走 bookmark (RD13, 5态跳转已放开)."""
    path = _resolve_link(txt, current_dog_path)
    if not path:
        resolved = 找新位置(链接目标(txt))
        if resolved and "/.Trash" not in resolved:
            return resolved
        return ""
    if "/.Trash" in path:
        return ""
    if os.path.isfile(path):
        return path
    # 尝试 bookmark 恢复
    resolved = 找新位置(path)
    if resolved and "/.Trash" not in resolved:
        return resolved
    return path


def ensure_link_target(target_dog_path, parent_dog_path):
    """链接目标 .dog 不存在时新建空文件(含父链接). 已存在则不动."""
    if os.path.isfile(target_dog_path):
        return
    parent_name = os.path.basename(parent_dog_path)
    content = PARENT_SEPARATOR + "\n" + parent_name + "\n"
    with open(target_dog_path, "w", encoding="utf-8") as f:
        f.write(content)


# --- 父链接 (反向索引) ---


def _write_tail(path, body, parents, mode_val, 块):
    """按顺序契约 (R2 §1) 重组文件: 正文 + 父区 + 形区, 写盘. 仅父链接同步调用.

    块 = 摘块 摘出的托底块, 写盘前还回去 — 块内容里可能有区标记, 不摘就走不通下面的切分.
    """
    with open(path, "w", encoding="utf-8") as f:
        f.write(还块(tail_text(body, parents, mode_val), 块))


def add_parent_ref(target_dog_path, parent_dog_path):
    """写父引用 + 为父文件固化 bookmark (父文件移动后仍可追踪).
    凭证只在授权时刻建得出来, 所以和写盘捆在一起 (见 s9bookmark.md);
    自己的文件 (聚合 待办.dog 在 ~/.keydog) 不需要凭证, 走 写父引用 (9.18).
    """
    s9bookmark.存凭证(parent_dog_path)
    return 写父引用(target_dog_path, parent_dog_path)


def 写父引用(target_dog_path, parent_dog_path):
    """在 target_dog_path 的父链接区域追加 parent_dog_path (去重). 不碰凭证.
    多值语义: 读旧父链接 → 合并新增 → 整体写回, 父区插在形区前 (不能附到文件最尾,
    否则推到既有形区之后, 形父顺序颠倒解析错乱, 见 R2 §1 / A6 §1.4).
    """
    if not os.path.isfile(target_dog_path):
        return
    text = open(target_dog_path, encoding="utf-8").read()
    parent_name = os.path.basename(parent_dog_path)

    text, 块 = 摘块(text)
    body, parents, mode_val = split_tail(text)
    if parent_name in parents:
        return
    parents.append(parent_name)
    _write_tail(target_dog_path, body, parents, mode_val, 块)


def remove_parent_ref(target_dog_path, parent_dog_path):
    """从 target_dog_path 的父链接区域移除 parent_dog_path. 维持父在形前的顺序契约."""

    if not os.path.isfile(target_dog_path):
        return

    text = open(target_dog_path, encoding="utf-8").read()
    parent_name = os.path.basename(parent_dog_path)

    text, 块 = 摘块(text)
    body, parents, mode_val = split_tail(text)
    if parent_name not in parents:
        return
    parents.remove(parent_name)
    _write_tail(target_dog_path, body, parents, mode_val, 块)


def classify_parents(parents, current_dog_path):
    """将 parents 列表分为有效和失效两组.

    有效: 父文件存在 (直接或经 bookmark 恢复).
    失效: 父文件不存在且 bookmark 无法恢复.
    返回 (valid_list, invalid_list).
      valid_list: [(name, resolved_path), ...]
      invalid_list: [name, ...]
    """
    current_dir = os.path.dirname(current_dog_path)
    valid = []
    invalid = []

    for parent_name in parents:
        parent_path = os.path.join(current_dir, parent_name)
        if os.path.isfile(parent_path):
            valid.append((parent_name, parent_path))
        else:
            resolved = 找新位置(parent_path)
            if resolved and os.path.isfile(resolved):
                _log.debug("classify: bookmark resolved %s -> %s", parent_path, resolved)
                valid.append((parent_name, resolved))
            else:
                _log.debug("classify: %s not found on disk", parent_path)
                invalid.append(parent_name)

    return valid, invalid


