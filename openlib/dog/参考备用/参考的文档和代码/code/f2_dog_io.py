"""
dog 文件解析. 纯函数, 不依赖 Qt.
参考: 0notab0/code/s4text.py 的 text2虚拟tree
"""

import os
import re

from d1_blood import Blood, Cell


_VALID_MODES = {"mind", "左轴", "右轴", "spine"}
# 旧模式字符串 → 新中文名 (8.26 语义修正: 左轴=主轴左/内容右; 兼容旧文件)
_旧模式迁移 = {"list_left": "左轴", "list_right": "右轴"}


# --- 行结构标记 + 托底块 ---
# 本体在 f2_dog_io_block (行结构 / 解析序列化分家); 这里转出, 老调用方 (FOLD / PARENT_SEPARATOR) 照旧从这里取.
from f2_dog_io_block import (  # noqa: E402
    FOLD, PARENT_SEPARATOR, _MODE_SEPARATOR, _SEPARATOR, _取块内容, 包一行, 摘块, 缩进层级, 还块, 逐行托底,
)


# --- 节点文本 ⇄ 磁盘文本 ---
# 形态规则本体在 s9text (RD20 §2.1.2/§2.4); 本模块只在读/写边界调一次, 时机见 f2_dog_io.md "边界表".
from s9text import 转内存, 转磁盘


def split_tail(text):
    """把 dog 文本拆成 正文 + 尾部两区 (父/形), 兼容两区任意先后 (R2 §1 顺序契约).
    原因: 父区由父链接同步直接改磁盘文本, 形区由保存写, 两者先后不定 — 不能假定顺序.
    返回 (body, parent_lines, mode_val). 仅 parse_dog / f7_dog_link 调用."""
    marks = []
    for sep, name in ((PARENT_SEPARATOR, "父"), (_MODE_SEPARATOR, "形")):
        i = text.rfind(sep)
        if i >= 0:
            marks.append((i, name))
    if not marks:
        return text, [], None
    marks.sort()
    body = text[:marks[0][0]]
    sections = {}
    for k, (pos, name) in enumerate(marks):
        end = marks[k + 1][0] if k + 1 < len(marks) else len(text)
        sep = PARENT_SEPARATOR if name == "父" else _MODE_SEPARATOR
        sections[name] = text[pos + len(sep):end].strip()
    parent_lines = [l.strip() for l in sections.get("父", "").splitlines() if l.strip()] if "父" in sections else []
    mode_val = sections.get("形")
    if mode_val:
        mode_val = mode_val.splitlines()[0].strip()
    return body, parent_lines, mode_val


def tail_text(body, parents, mode_val):
    """按顺序契约 (R2 §1) 组装尾部两区: 正文 + 父区 + 形区. `split_tail` 的逆.
    仅 dump_dog / f7_dog_link 调用 (单点维护, 防止两处各自拼出不同顺序)."""
    result = body
    if parents:
        result += PARENT_SEPARATOR + "\n" + "\n".join(parents) + "\n"
    if mode_val:
        result += _MODE_SEPARATOR + "\n" + mode_val + "\n"
    return result


def _gid():
    from uuid import uuid4

    return uuid4().hex[:8]


def _parse_subtree(text, root_id, 块):
    """纯函数. 仅 parse_dog 调用. 块 = 摘块 摘出的托底块内容, 按占位符取."""
    content = text.replace("\r\n", "\n").replace("\r", "\n")
    content = re.sub(r"\n\s*\n", "\n", content)
    content = re.sub(r'(?m)^([^\S\r\n]+)', lambda m: ' ' * len(m.group(1)), content)

    行们 = content.split("\n")
    cells = {}
    top_ids = []
    collapsed = set()
    父 = [root_id]  # 按层级记最近一个节点: 父[级 - 1] 就是这一行的爸爸

    for line, 级 in zip(行们, 缩进层级(行们)):
        正文 = line.lstrip()  # 只去缩进: 行尾空白是用户文本, 读盘不改写 (载入→落盘逐字节不变)
        if not 正文:
            continue

        折叠 = 正文.startswith(FOLD)
        if 折叠:
            正文 = 正文[1:]

        nid = _gid()
        dad_id = 父[级 - 1] if 级 else root_id
        cells[nid] = Cell(id=nid, text=转内存(_取块内容(正文, 块)), dad=dad_id, sons=())

        if 折叠:
            collapsed.add(nid)

        if dad_id == root_id:
            top_ids.append(nid)
        else:
            old_dad = cells[dad_id]
            cells[dad_id] = Cell(
                id=old_dad.id,
                text=old_dad.text,
                dad=old_dad.dad,
                sons=(*old_dad.sons, nid),
            )

        父[级:] = [nid]

    return top_ids, cells, collapsed


def parse_dog(text, filename):
    """
    解析 dog 文件内容, 返回 Blood (含 collapsed 和 mode).
    父链接列表存入 blood.parents.
    缩进容错: 兼容 tab 和不规则空格, 按相对缩进量推断层级.
    """
    # 先摘托底块 (再拆区/切分, 见 摘块)
    text, 块 = 摘块(text)

    # 拆尾部两区 (父/形), 兼容任意先后 (R2 §1 顺序契约); 剩余 body 含正文
    body, parents, mode_val = split_tail(text)

    mode = "mind"
    if mode_val:
        mode_val = _旧模式迁移.get(mode_val, mode_val)  # 旧英文模式字符串迁移 (8.26)
        if mode_val in _VALID_MODES:
            mode = mode_val

    root_id = _gid()
    cells = {}

    if _SEPARATOR in body:
        parts = body.split(_SEPARATOR, 1)
        left_text = parts[0]
        right_text = parts[1]
    else:
        left_text = body
        right_text = ""

    left_ids, left_cells, left_collapsed = _parse_subtree(left_text, root_id, 块)
    right_ids, right_cells, right_collapsed = _parse_subtree(right_text, root_id, 块)

    cells[root_id] = Cell(id=root_id, text=转内存(filename, 是不是root=True), dad=None, sons=())
    cells.update(left_cells)
    cells.update(right_cells)

    collapsed = left_collapsed | right_collapsed

    blood = Blood(
        root_id=root_id,
        left=left_ids,
        right=right_ids,
        cells=cells,
        parents=parents,
        collapsed=collapsed,
        mode=mode,
    )

    return blood


def _dump_subtree(root_children, blood, collapsed, indent=0):
    """纯函数. 仅 dump_dog 调用."""
    lines = []
    for nid in root_children:
        cell = blood.cells[nid]
        prefix = FOLD if collapsed and nid in collapsed and cell.sons else ''
        盘文本 = 转磁盘(cell.text).lstrip()  # 首空白剪掉 (原样落盘会被当缩进); 尾空白不动
        if 盘文本:  # 空文本不落盘 (写出去就是空行; 重开这 node 也不在, 子节点挂爷爷 — 别在文件里留空行)
            lines.append("  " * indent + prefix + 包一行(盘文本))
        lines.extend(_dump_subtree(cell.sons, blood, collapsed, indent + 1))
    return lines


def dump_dog(blood) -> str:
    """
    Blood → dog 文件内容字符串. parse_dog 的逆.
    root text 不写入文件 (由文件名承载).
    非 mind 模式时写入形式区.
    """
    collapsed = blood.collapsed

    left_lines = _dump_subtree(blood.left, blood, collapsed)
    right_lines = _dump_subtree(blood.right, blood, collapsed)

    if right_lines:
        result = "\n".join(left_lines) + "\n" + _SEPARATOR + "\n" + "\n".join(right_lines) + "\n"
    else:
        result = "\n".join(left_lines) + "\n" if left_lines else ""

    return tail_text(
        result,
        blood.parents,
        blood.mode if blood.mode and blood.mode != "mind" else None,
    )


def load_dog(*, realpath):
    """从文件路径加载 dog 文件, 返回 Blood (含 collapsed 和 mode)."""
    filename = os.path.splitext(os.path.basename(realpath))[0]
    with open(realpath, encoding="utf-8") as f:
        text = f.read()
    return parse_dog(text, filename)
