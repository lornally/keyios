## d1_blood

### 本源依据

- **A2 §2 Blood 数据结构** (§2.1 样例 / §2.2 完整接口 / §2.3 剪贴板)
- **R2 §3 三层数据模型** (Blood 是文档数据, 多 tab 可共享)
- **R2 §1 dog 文件格式** (决定 Blood 的 left/right 分治)
- **R2 §2 root 规则** (root 必存 / 不可删除 / 位置固定)
- **R1 §7 特殊节点** (root/left/right 交叉索引)
- **A1 §6 关键设计决策** (Blood 是类 / Cell frozen / sons tuple / set_text 封装 / 位置不存 Cell)


Blood 文档数据结构 + Cell 节点数据单元. 纯数据, 不持有 Qt 对象.

**class 只持有状态, 所有操作都是模块级纯函数.**

### Cell

frozen dataclass: id, text, dad (root 的 dad=None), sons (tuple).

**为什么 frozen**: undo 栈帧可共享未修改的 Cell 引用, snapshot 只需浅拷贝 dict, 内存从 O(帧数×节点数) 降到 O(帧数×每帧修改数).

**为什么 sons 用 tuple**: frozen dataclass 里 list 不安全 (可被外部修改), tuple 保证不可变.

### Blood

class 只持有状态字段:
- root_id: str
- left: list[str] — root 的左子 node id 列表
- right: list[str] — root 的右子 node id 列表
- cells: dict[str, Cell]
- realpath: str | None — 文件实际保存路径. dog 态 = filekey, temp_mm 态 = tmp 路径. 所有文件 I/O 都通过此字段, 不通过 tab.filekey
- parents: list[str] — 父链接 dog 文件名列表 (反向索引, 来自文件尾部 `----- 父 -----` 区域)
- collapsed: set[str] — 折叠的 node id 集合. 文档属性, 多 tab 共享, 持久化到 dog 文件 `●` 标记
- mode: str — 脑图形式 ("mind" | "左轴" | "右轴" | "spine"). 持久化到 dog 文件形式区

left/right 是 root 的左右一层子 node id 列表. 一层子 node 的 dad 字段指向 root_id, 但归属由 left/right 列表决定 (不能只看 dad 字段判断左右).

**root 的儿子只认 left/right, `cells[root_id].sons` 恒为空** (9.21 统一): 取儿子一律走 `儿子们()`.
两套约定并存过一段 (`建聚合` 把 root.sons 填成 left+right, `parse_dog`/`new_blood` 留空), 后果是同一个
`cells[x].sons` 在"建出来的 blood"上有儿子、在"读盘来的 blood"上没儿子 —— 遍历忘写 root 特例时,
一条路能跑、另一条路静默丢整棵树. 比较器/遍历器踩过一次, 才收成一条 (改完只有测试在读它, 生产零依赖).

### 模块级纯函数

**数据访问** (接受 blood 作为第一个参数):
- get(blood, mid) — 返回 cells[mid]
- side(blood, mid) — 沿 dad 链上溯到一层子 node, 返回 "left"/"right"/None
- up(blood, mid, visible=None) — 哥哥 (同层前一个). visible: 可见集合, 跳过不可见兄弟
- down(blood, mid, visible=None) — 弟弟 (同层后一个). visible: 可见集合, 跳过不可见兄弟
- is_root(blood, mid)
- is_leaf(blood, mid)
- 儿子们(blood, mid) — root 返回 left + right
- 爹(blood, mid)
- 真爹(blood, mid) — left/right 的 dad 返回 root
- is_right(blood, mid)
- is_bro(blood, a, b)
- 中子(blood, mid) — index = n//2
- 第二中子(blood, mid) — 偶数时 index = n//2-1, 奇数返回 None

**节点 CRUD** (修改 blood.cells, blood 引用不变):
- set_text(blood, mid, text)
- add_son(blood, mid, *, side=None) → nid
- add_up(blood, mid) → nid
- add_down(blood, mid) → nid
- delete(blood, mid) — 内部嵌套 `_家员递归` 收集所有后代

**遍历工具**:
- 先序(blood, mid) → list[str] — 内部嵌套 `_先序递归`. root 时遍历 left+right 而非 sons (保证左右子树完整遍历)
- 后代(blood, mid) → set[str] — 内部嵌套 `_后代递归`
- 祖先(blood, mid) → set[str] — 沿爹链收集所有祖先 (不含自身)
- 家(blood, mid) → set[str] (自己+所有后代)

**快照 / 剪贴板**:
- snapshot(blood) → Blood — 浅拷贝, Cell 共享引用
- replace_content(blood, src) — 用 src 的内容替换 blood 的所有字段 (cells/root_id/left/right/parents/collapsed/mode), 保留 blood 对象引用和 realpath. 用于外部文件变更后重载/合并, 避免逐字段赋值散落多处
- copy(blood, mids) → dict — 去除祖先已在选中集的节点, 按树先序排列后收集 branch, 返回 {"cells": ..., "roots": ...}
- cut(blood, mids) → dict — 移除 branch 后返回剪贴板; root 退化为 copy
- paste(blood, target_id, clip, *, side=None) → list[str] — 粘贴剪贴板, 生成新 id
  - 内部嵌套 `_remap` 重映射 id

**移动**:
- move(blood, mid, direction) — 移动节点. up/down 交换兄弟; left 提升 (中子上方插 dad 上方, 中子及下方插 dad 下方, dad 是 root 时切换到另一侧); right 降级 (有哥哥变哥哥最后一个 son, 无哥哥不响应)

**内部函数** (多处调用, 不嵌套):
- _get_bro_list(blood, mid) — 返回可变引用, 用于插入/删除
- _sync_dad_sons(blood, dad_id, new_sons_list, ref_mid) — 兄弟列表变更后同步到 dad.sons

### 为什么 class 只持有状态, 操作全部是纯函数?

**复杂度问题**: class 里堆方法, 会让状态的暴露范围变大, 读代码时不知道哪里在改状态, 项目大了就崩.

**鸭子类型**: 函数依赖的是"有这些字段的对象", 不是"这个类的实例". 未来扩展 SuperBlood 时, 只要有 root_id/left/right/cells 字段, 所有函数直接能用, 不需要继承, 不需要改函数. 依赖从"继承链"降到了"鸭子类型".

**blood 引用不变**: CRUD 修改的是 blood.cells 里的 Cell, blood 对象本身的引用不变, 所以血库持有的引用永远有效.

### 内部函数为模块级纯函数 (D26-08-12)

**原则**: 不用闭包; 只在一处调用的辅助函数也提到模块级, 依赖全部走参数 (累加器如 result/visible 作为参数传入), 可单测可复用.

**本文件应用**:
- `_先序递归(blood, mid, result)` — 仅 `先序` 调用
- `_collect_branch_walk(nid, is_top, blood, result)` — 仅 `_collect_branch` 调用
- `_remap(old_cells, old_roots, top_dad)` / `_remap_walk(old_id, old_cells, id_map)` — 仅 `paste` 调用
