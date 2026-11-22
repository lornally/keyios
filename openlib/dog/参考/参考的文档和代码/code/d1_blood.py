"""
Blood 文档数据结构 + Cell 节点数据单元.
纯数据, 不持有 Qt 对象.
class 只持有状态, 所有操作都是模块级纯函数.
"""

from dataclasses import dataclass
from uuid import uuid4


@dataclass(frozen=True)
class Cell:
    id: str
    text: str
    dad: str | None      # root 的 dad = None
    sons: tuple[str, ...]  # frozen 里 list 不安全, 用 tuple


def gid():
    return uuid4().hex[:8]


class Blood:
    """Blood 只持有状态, 不持有方法. 所有操作都是模块级纯函数."""
    def __init__(self, *, root_id, left, right, cells, parents=None, collapsed=None, mode="mind"):
        self.root_id = root_id
        self.left = left      # list[str], root 的左子 node id 列表
        self.right = right    # list[str], root 的右子 node id 列表
        self.cells = cells    # dict[str, Cell]
        self.realpath = None  # str|None, 磁盘物理路径, 不绑定五态. dog 态=filekey, temp_mm 态=tmp 路径; help 带 resource/help.dog 只作身份/定位 (RD9)
        self.parents = parents or []  # list[str], 父链接 dog 文件名列表 (反向索引)
        self.collapsed = set(collapsed) if collapsed else set()  # set[str], 折叠的 node id 集合
        self.mode = mode      # "mind" | "左轴" | "右轴" | "spine"
        # root text 存在 cells[root_id].text 里
        # left/right 里的 node 的 dad 都是 root_id, 但归属由 left/right 列表决定


def new_blood(root_text="未命名"):
    """创建只含 root 的空 Blood, 用于新建 proto tab."""
    rid = gid()
    b = Blood(root_id=rid, left=[], right=[], cells={})
    b.cells[rid] = Cell(id=rid, text=root_text, dad=None, sons=())
    return b


# --- 数据访问 ---

def side(blood, mid):
    """沿 dad 链上溯到一层子 node, 查 left/right 列表"""
    cur = mid
    while True:
        cell = blood.cells[cur]
        if cell.dad == blood.root_id:
            return "left" if cur in blood.left else "right"
        if cell.dad is None:
            return None  # mid 就是 root
        cur = cell.dad


def up(blood, mid, visible=None):
    """哥哥 (同层前一个). visible: 可见集合, 跳过不可见兄弟."""
    bro = _get_bro_list(blood, mid)
    idx = bro.index(mid)
    if visible is None:
        return bro[idx - 1] if idx > 0 else None
    for i in range(idx - 1, -1, -1):
        if bro[i] in visible:
            return bro[i]
    return None


def down(blood, mid, visible=None):
    """弟弟 (同层后一个). visible: 可见集合, 跳过不可见兄弟."""
    bro = _get_bro_list(blood, mid)
    idx = bro.index(mid)
    if visible is None:
        return bro[idx + 1] if idx < len(bro) - 1 else None
    for i in range(idx + 1, len(bro)):
        if bro[i] in visible:
            return bro[i]
    return None


def is_root(blood, mid):
    return mid == blood.root_id


def 儿子们(blood, mid):
    """获取 mid 的儿子列表. root 返回 left + right."""
    if mid == blood.root_id:
        return blood.left + blood.right
    return list(blood.cells[mid].sons)


def 真爹(blood, mid):
    """0notab0 的 getrealdad: left/right 的 dad 返回 root"""
    d = blood.cells[mid].dad
    return blood.root_id if d is None else d


def is_right(blood, mid):
    """判断 mid 属于右子树"""
    s = side(blood, mid)
    return s == "right"


def is_bro(blood, a, b):
    return blood.cells[a].dad == blood.cells[b].dad


# --- 节点 CRUD ---

def set_text(blood, mid, text):
    """修改 blood.cells[mid], blood 引用不变"""
    old = blood.cells[mid]
    blood.cells[mid] = Cell(id=old.id, text=text, dad=old.dad, sons=old.sons)


def add_son(blood, mid, *, side=None):
    """在 mid 的 sons 末尾新增儿子. root 需指定 side. 修改 blood.cells, blood 引用不变."""
    nid = gid()
    new_cell = Cell(id=nid, text="", dad=mid, sons=())
    blood.cells[nid] = new_cell

    if mid == blood.root_id:
        if side is None:
            side = "left" if len(blood.left) <= len(blood.right) else "right"
        target = blood.left if side == "left" else blood.right
        target.append(nid)
    else:
        old = blood.cells[mid]
        blood.cells[mid] = Cell(id=old.id, text=old.text, dad=old.dad, sons=old.sons + (nid,))
    return nid


def add_up(blood, mid):
    """在 mid 前面插入哥哥. 修改 blood.cells, blood 引用不变."""
    nid = gid()
    dad_id = blood.cells[mid].dad
    new_cell = Cell(id=nid, text="", dad=dad_id, sons=())
    blood.cells[nid] = new_cell

    bro = _get_bro_list(blood, mid)
    idx = bro.index(mid)
    bro.insert(idx, nid)
    sync_dad_sons(blood=blood, dad_id=dad_id, new_sons_list=bro)
    return nid


def add_down(blood, mid):
    """在 mid 后面插入弟弟. 修改 blood.cells, blood 引用不变."""
    nid = gid()
    dad_id = blood.cells[mid].dad
    new_cell = Cell(id=nid, text="", dad=dad_id, sons=())
    blood.cells[nid] = new_cell

    bro = _get_bro_list(blood, mid)
    idx = bro.index(mid)
    bro.insert(idx + 1, nid)
    sync_dad_sons(blood=blood, dad_id=dad_id, new_sons_list=bro)
    return nid


def delete(blood, mid):
    """删除 mid 整个 branch. 修改 blood.cells, blood 引用不变."""
    # 收集所有后代 (包括自己)
    to_delete = [mid] + 先序(blood, mid)
    # 从父亲的 sons 中移除
    dad_id = blood.cells[mid].dad
    bro = _get_bro_list(blood, mid)
    bro.remove(mid)
    sync_dad_sons(blood=blood, dad_id=dad_id, new_sons_list=bro)
    # 删除所有节点
    for nid in to_delete:
        del blood.cells[nid]


# --- 遍历工具 ---

def _先序递归(blood, mid, result):
    """纯函数. 仅 先序 调用."""
    children = (blood.left + blood.right) if mid == blood.root_id else blood.cells[mid].sons
    for son_id in children:
        result.append(son_id)
        _先序递归(blood, son_id, result)


def 先序(blood, mid):
    """先序遍历, 返回 id 列表 (不含 mid 自身, 只遍历 sons)"""
    result = []
    _先序递归(blood, mid, result)
    return result


def 后代(blood, mid):
    """获取 mid 的所有后代 id 集合 (不含自身)"""
    return set(先序(blood, mid))


def 家(blood, mid):
    """自己 + 所有后代"""
    return {mid} | 后代(blood, mid)


def replace_content(blood, src):
    """用 src 的内容替换 blood, 保留 blood 对象引用. realpath 不动."""
    blood.cells = src.cells
    blood.root_id = src.root_id
    blood.left = src.left
    blood.right = src.right
    blood.parents = src.parents
    blood.collapsed = src.collapsed
    blood.mode = src.mode


# --- 快照 / 剪贴板 ---

def _collect_subtree(blood, mid, result):
    """收集 mid 及所有后代到 result, 保留原始 dad 引用."""
    result[mid] = blood.cells[mid]
    for son_id in 儿子们(blood, mid):
        _collect_subtree(blood, son_id, result)


def _collect_branch_walk(nid, is_top, blood, result):
    """纯函数. 仅 _collect_branch 调用."""
    cell = blood.cells[nid]
    if is_top:
        cell = Cell(id=cell.id, text=cell.text, dad=None, sons=cell.sons)
    result[nid] = cell
    for son_id in 儿子们(blood, nid):
        _collect_branch_walk(son_id, False, blood, result)


def _collect_branch(blood, mid):
    """收集 mid 及所有后代, 返回 {id: Cell} dict (顶层 dad 置 None)."""
    result = {}
    _collect_branch_walk(mid, True, blood, result)
    return result


def copy(blood, mids):
    """返回剪贴板 dict {"cells": ..., "roots": [...]}. 不修改 blood."""
    if len(mids) == 1 and mids[0] == blood.root_id:
        rid = blood.root_id
        all_sons = tuple(blood.left + blood.right)
        cells = {}
        cells[rid] = Cell(id=rid, text=blood.cells[rid].text, dad=None, sons=all_sons)
        for nid in all_sons:
            _collect_subtree(blood, nid, cells)
        return {"cells": cells, "roots": [rid]}

    mid_set = set(mids)
    # 去除祖先已在选中集的节点 (避免重复收集)
    tops = []
    for mid in mids:
        cur = blood.cells[mid].dad
        ancestor_selected = False
        while cur is not None:
            if cur in mid_set:
                ancestor_selected = True
                break
            cur = blood.cells[cur].dad
        if not ancestor_selected:
            tops.append(mid)
    # 按树先序排列
    order = [blood.root_id] + 先序(blood, blood.root_id)
    rank = {nid: i for i, nid in enumerate(order)}
    tops.sort(key=lambda nid: rank.get(nid, 0))

    cells = {}
    for mid in tops:
        cells.update(_collect_branch(blood, mid))
    return {"cells": cells, "roots": tops}


def cut(blood, mids):
    """从树中移除 mids 的 branch, 返回剪贴板 dict. root 退化为 copy."""
    if len(mids) == 1 and mids[0] == blood.root_id:
        return copy(blood, mids)

    clip = copy(blood, mids)
    for mid in mids:
        if mid in blood.cells:
            delete(blood, mid)
    return clip


def _remap_walk(old_id, old_cells, id_map):
    """纯函数. 仅 _remap 调用."""
    if old_id not in id_map:
        id_map[old_id] = gid()
    for son_id in old_cells[old_id].sons:
        _remap_walk(son_id, old_cells, id_map)


def _remap(old_cells, old_roots, top_dad):
    """纯函数. 仅 paste 调用."""
    id_map = {}

    for r in old_roots:
        _remap_walk(r, old_cells, id_map)

    new_cells = {}
    for old_id, new_id in id_map.items():
        old_cell = old_cells[old_id]
        actual_dad = top_dad if old_cell.dad is None else id_map[old_cell.dad]
        new_cells[new_id] = Cell(
            id=new_id,
            text=old_cell.text,
            dad=actual_dad,
            sons=tuple(id_map[s] for s in old_cell.sons),
        )

    return [id_map[r] for r in old_roots], new_cells


def paste(blood, target_id, clip, *, side=None):
    """将 clip 的 roots 作为 target 的 sons 末尾插入, 生成新 id. 返回新 root id 列表."""
    new_root_ids, new_cells = _remap(clip["cells"], clip["roots"], target_id)
    blood.cells.update(new_cells)

    if target_id == blood.root_id:
        chosen_side = side
        if chosen_side is None:
            chosen_side = "left" if len(blood.left) <= len(blood.right) else "right"
        target_list = blood.left if chosen_side == "left" else blood.right
        target_list.extend(new_root_ids)
    else:
        old = blood.cells[target_id]
        blood.cells[target_id] = Cell(
            id=old.id, text=old.text, dad=old.dad,
            sons=old.sons + tuple(new_root_ids),
        )

    return new_root_ids


# --- 移动 ---

def move(blood, mid, direction):
    """移动 mid 节点. direction: 'up'/'down'/'left'/'right'. root 不响应.
    up/down: 与兄弟交换位置. 到边界不响应.
    left: 提升一级. 中子上方 → 插到 dad 上方; 中子及下方 → 插到 dad 下方. dad 是 root 时切换到另一侧.
    right: 降低一级. 有哥哥 → 变为哥哥最后一个 son; 无哥哥 → 不响应.
    R4 §2.3, R3 §1 中子定义.
    """
    if mid == blood.root_id:
        return

    if direction == "up":
        bro = _get_bro_list(blood, mid)
        idx = bro.index(mid)
        if idx == 0:
            return
        bro[idx - 1], bro[idx] = bro[idx], bro[idx - 1]
        sync_dad_sons(blood=blood, dad_id=blood.cells[mid].dad, new_sons_list=bro)

    elif direction == "down":
        bro = _get_bro_list(blood, mid)
        idx = bro.index(mid)
        if idx == len(bro) - 1:
            return
        bro[idx], bro[idx + 1] = bro[idx + 1], bro[idx]
        sync_dad_sons(blood=blood, dad_id=blood.cells[mid].dad, new_sons_list=bro)

    elif direction == "left":
        dad_id = blood.cells[mid].dad
        if dad_id is None:
            return
        if dad_id == blood.root_id:
            # 一层子节点: 切换到另一侧
            if mid in blood.left:
                blood.left.remove(mid)
                blood.right.append(mid)
            else:
                blood.right.remove(mid)
                blood.left.append(mid)
            return
        grandad_id = blood.cells[dad_id].dad

        # 确定插入位置: 中子上方 → 插到 dad 上方; 中子及下方 → 插到 dad 下方
        dad_sons = list(blood.cells[dad_id].sons)
        mid_idx = dad_sons.index(mid)
        mid_child_idx = len(dad_sons) // 2  # 中子 index

        # 从 dad 的 sons 中移除 mid
        dad_sons.remove(mid)
        sync_dad_sons(blood=blood, dad_id=dad_id, new_sons_list=dad_sons)

        # 更新 mid 的 dad 指针
        old = blood.cells[mid]
        blood.cells[mid] = Cell(id=old.id, text=old.text, dad=grandad_id, sons=old.sons)

        # 插入到 grandad 的兄弟列表
        grandad_bro = _get_bro_list(blood, dad_id)
        dad_pos = grandad_bro.index(dad_id)
        if mid_idx < mid_child_idx:
            grandad_bro.insert(dad_pos, mid)       # 插到 dad 上方
        else:
            grandad_bro.insert(dad_pos + 1, mid)   # 插到 dad 下方
        sync_dad_sons(blood=blood, dad_id=grandad_id, new_sons_list=grandad_bro)

    elif direction == "right":
        bro = _get_bro_list(blood, mid)
        idx = bro.index(mid)
        if idx == 0:
            return  # 无哥哥, 不响应
        bro_id = bro[idx - 1]  # 哥哥

        # 从兄弟列表中移除 mid
        bro.remove(mid)
        sync_dad_sons(blood=blood, dad_id=blood.cells[mid].dad, new_sons_list=bro)

        # 更新 mid 的 dad 指针
        old = blood.cells[mid]
        blood.cells[mid] = Cell(id=old.id, text=old.text, dad=bro_id, sons=old.sons)

        # 追加到哥哥的 sons 末尾
        bro_cell = blood.cells[bro_id]
        blood.cells[bro_id] = Cell(
            id=bro_cell.id, text=bro_cell.text, dad=bro_cell.dad,
            sons=bro_cell.sons + (mid,),
        )


# --- 内部函数 ---

def _get_bro_list(blood, mid):
    """获取 mid 所在的兄弟列表 (可变引用, 用于插入/删除)"""
    dad_id = blood.cells[mid].dad
    if dad_id == blood.root_id:
        return blood.left if mid in blood.left else blood.right
    if dad_id is None:
        return []  # root 没有兄弟
    return list(blood.cells[dad_id].sons)


def sync_dad_sons(*, blood, dad_id, new_sons_list):
    """兄弟列表变更后, 同步到 dad 的 sons (Cell frozen, 需替换)"""
    if dad_id == blood.root_id:
        # left/right 是 list, 已经原地修改了, 不需要同步
        return
    old = blood.cells[dad_id]
    blood.cells[dad_id] = Cell(id=old.id, text=old.text, dad=old.dad, sons=tuple(new_sons_list))
