"""链接文本 ⇄ 磁盘文件名 的互转规则 + 分词. 纯函数, 不依赖任何模块.

display-only: 载入不改文本; root=文件名原文, 链接名含 `_`/空白加中括号。保存时才 x2_ 回文件名.
"""

import re


# 时间戳模式 (RD20 §2.1): 三种格式按 全量 → 日期 → 时分 的顺序匹配.
# 日期允许 `-`/`_` 分隔, 月/日做范围校验 (否则 17_56_00 会被当日期); 时分不校验 (99:99 也算).
_月 = r"(?:0?[1-9]|1[0-2])"
_日 = r"(?:0?[1-9]|[12]\d|3[01])"
_时分 = r"\d{1,2}[_:]\d{1,2}"
时间戳模式 = re.compile(
    rf"(\d{{2}}[_-]{_月}[_-]{_日}-{_时分}"   # 全量: 日期-时刻
    rf"|\d{{2}}[_-]{_月}[_-]{_日}"          # 日期
    rf"|{_时分})"                            # 时分
    rf"(?=[\s_]|$)")

_LINK_RE = re.compile(r"^[^\s/\\]+\.dog$")
_TOKEN_RE = re.compile(r"\[[^\[\]]*\]|\S+")


def x2_(text):
    """内存文本 → 磁盘文件名文本: 日期+时刻 收成 `日期-时刻`, 其余 空格/`/`/`:` → `_` (RD20 §2.1.2 的 X2_)."""
    out = re.sub(r"(\d{2}-\d{1,2}-\d{1,2}) (\d{1,2}:\d{1,2})(?=[\s_/]|$)", r"\1-\2", text or "")
    return re.sub(r"[/\\:\n\r\t\x00 ]", "_", out).strip().strip(".")


def 分词(text):
    """按空白分词, 中括号组算一个 token (RD20 §2.4). 落盘/链接转换用 (文件名里的 `_` 不能切)."""
    return _TOKEN_RE.findall(text)


def 换两端(文本, 旧, 新, 只换=None):
    """两端的修饰符原地替换: 两端各扫一串修饰符 (见非修饰符就停), 其中等于 旧 的 token 换成 新; 中间正文不碰.

    旧 可以给一个字符串或一组词. 只换="前缀"/"尾缀" 只动那一端 (拨框区 用), 默认两端都动.
    修饰符的判定不在这里 (什么算修饰符是语义, 单点在 f7): 取 f7 的 `修饰符分词` 的 kind.
    替换只动那几个 token 的字节 — 空白/换行/多个空格一个字符不动 (不许按 token 拼回).
    """
    from f7_stamp import 两端边界, 修饰符分词  # 循环依赖: f7_stamp 提顶导入本模块, 保留函数内导入

    旧词 = {旧} if isinstance(旧, str) else set(旧)
    匹配们 = 修饰符分词(文本)  # [(kind, tok, start)]
    头, 尾 = 两端边界(匹配们)
    if 只换 == "前缀":      # 条件 k < 头 or k >= 尾: 尾放到最右, 只剩前缀区
        尾 = len(匹配们)
    elif 只换 == "尾缀":    # 头放到最左, 只剩尾缀区
        头 = 0

    段 = []
    到 = 0
    for k, (_kind, tok, 起) in enumerate(匹配们):
        if (k < 头 or k >= 尾) and tok in 旧词:
            段.append(文本[到:起])
            段.append(新)
            到 = 起 + len(tok)
    if not 段:
        return 文本
    段.append(文本[到:])
    return "".join(段)


def 是链接(tok):
    """裸链接 token 判定 (`xxx.dog`, 不含路径分隔符)."""
    return _LINK_RE.match(tok) is not None


def 是链接组(tok):
    """以`.dog]`结尾的 token 才算链接组 (RD20 §2.4): `[牛奶.dog 备注]` 不算;
    只认中括号会把用户的 `[笔记]` 也当链接改写."""
    if not (tok.startswith("[") and tok.endswith("]")):
        return False
    inner = 分词(tok[1:-1])
    return bool(inner) and 是链接(inner[-1])


def 链接转内存(name):
    """磁盘文件名 → 节点文本里的链接 token: 名字含 `_`/空白就加中括号 (`_` 是分隔符, 不括会被切开)."""
    stem = name[:-4] if name.endswith(".dog") else name
    return f"[{stem}.dog]" if re.search(r"[\s_]", stem) else f"{stem}.dog"


def 链接转磁盘(token):
    """节点文本里的链接 token (可能带中括号) → 磁盘文件名."""
    return x2_(token[1:-1] if token.startswith("[") else token)


def _convert_line(line, convert):
    """只换行内的链接 token, 其余(含用户自己的 `[笔记]`)原样 — 替换式改行, 不重排空格."""
    return re.sub(r"\[[^\[\]]*\]|(?<!\S)[^\s/\\]+\.dog(?!\S)",
                  lambda m: m.group() if m.group().startswith("[") and not 是链接组(m.group()) else convert(m.group()),
                  line)


def 转磁盘(line):
    """内存行 → 磁盘行: 链接 token 去中括号并 `x2_` (RD20 §2.1.2). 非链接部分不动 — 行文本允许空格, 不是文件名."""
    return _convert_line(line, 链接转磁盘)


def 转内存(文本, *, 是不是root=False):
    """磁盘文本 → 内存文本. root 就是文件名原文 (不转码); 其余行只把裸链接包成 token."""
    if 是不是root:
        return 文本
    return _TOKEN_RE.sub(lambda m: 链接转内存(m.group()) if 是链接(m.group()) else m.group(), 文本)
