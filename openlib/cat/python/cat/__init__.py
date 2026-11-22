"""cat: icon 关键词标准的数据包.

图标: 图标名 → SVG (字符串)
关键词: 关键词 → 图标名

匹配规则 (分隔符/框词/单词节点) 见 openlib/cat/cat使用指南.md.
"""

from ._data import 关键词, 图标


__all__ = ["图标", "关键词"]
