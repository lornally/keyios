"""节点文本的修饰符解析 (两端) + ~~~ 时间戳展开. 纯函数, 不依赖 Qt.

修饰符 = 时间戳 / 框词 / 图标 / 链接 (RD20 §1). 用户手打的修饰符放哪端都对;
前缀/尾缀只是自动生成时的默认位置. 两端解析的唯一入口是 `拆修饰符`.
"""

from datetime import datetime
import re

from s9svgtxt import svgdic
from s9text import (
    时间戳模式,  # 戳正则的唯一定义 (修饰符分词 也用它)
    是链接,
    是链接组,
)


_MARKER = "~~~"
# 标记判定带分隔符 (RD20 §2 修饰符要有分隔符): `甲~~~` / `甲 ~~~乙` 都是普通文本, 不是标记
_标记模式 = re.compile(r"(?:^|[\s_])" + re.escape(_MARKER) + r"(?=$|[\s_])")


def 展开时间戳(text, now=None):
    """若含 ~~~ 标记 (整 token, 两侧是分隔符), 全部删除并在最前加全量时间戳. 没有标记则原样返回."""
    if not _标记模式.search(text):
        return text

    if now is None:
        now = datetime.now()
    stamp = now.strftime("%y-%m-%d-%H:%M")

    # 只做两处手术: 删 ~~~ (连它前面的空格, 免得留悬空分隔符) / 剥已有时间戳前缀.
    # 其余原文一个字符不动 —— 多行节点不许被拼成一行 (9.20)
    text = _标记模式.sub("", text).lstrip()
    _, rest = 拆时间戳(text)
    return f"{stamp} {rest}" if rest else stamp


def 拆时间戳(text):
    """返回 (stamp_str, rest_text). 无时间戳前缀则 stamp_str 为空串. 两段式 (日期 + 时刻) 算一个戳."""
    m = 时间戳模式.match(text)
    if not m:
        return ("", text)
    stamp = m.group()
    rest = text[m.end():].lstrip("_").lstrip()
    if not _有时刻(stamp):
        m2 = 时间戳模式.match(rest)
        if m2 and _有时刻(m2.group()):
            stamp += " " + m2.group()
            rest = rest[m2.end():].lstrip("_").lstrip()
    return (stamp, rest)


def _有时刻(s):
    """戳里有时刻段. 日期内部的 `_` 不算 (`26_8_9` 是日期, `5_03` 是时分)."""
    if ":" in s:
        return True
    if "_" not in s:
        return False
    return not re.fullmatch(r"\d{2}[_-]\d{1,2}[_-]\d{1,2}", s)


def _合并两段戳(stamps):
    """相邻的"日期段 + 时刻段"合成一段 (RD20 §2.1 兼容两段式: `26-07-30 15:50` 是一个时间戳).

    不合并灰字就只显示前半: `26-8-9 9:30` 会显示成 `26-8-9`.
    """
    merged = []
    for s in stamps:
        if merged and not _有时刻(merged[-1]) and _有时刻(s):
            merged[-1] = merged[-1] + " " + s
        else:
            merged.append(s)
    return merged


def 是框词(tok):
    """框词: 以"框"结尾且在 svgdic 里 (状态框, 可点击)."""
    return tok.endswith("框") and (' ' + tok) in svgdic


def 是图标(tok):
    """图标: 在 svgdic 里且不是框词 (框词/图标是并列两类, 不相含)."""
    return not tok.endswith("框") and (' ' + tok) in svgdic


# 修饰符分词: 空白和 `_` 都是分隔符 (RD20 §1), 戳正则直接复用 时间戳模式 (单点).
_修饰符_TOKEN_RE = re.compile(r"\[[^\[\]]*\]|" + 时间戳模式.pattern + r"|[^\s_]+")


def 修饰符分词(text):
    """切 token 并直接分类: [(kind, tok, start)]. kind = 戳/框/图/链/文 (RD20 §1)."""
    out = []
    for m in _修饰符_TOKEN_RE.finditer(text):
        tok = m.group()
        if 是链接(tok) or 是链接组(tok):
            kind = "链"
        elif 时间戳模式.fullmatch(tok):
            kind = "戳"
        elif 是框词(tok):
            kind = "框"
        elif 是图标(tok):
            kind = "图"
        else:
            kind = "文"
        out.append((kind, tok, m.start()))
    # 单词节点 (RD20 §1.2): 整段只有一个词时, 图标/框词不成立 — 它是展示文本; 戳/链接照认
    if len(out) == 1 and out[0][0] in ("框", "图"):
        out[0] = ("文",) + out[0][1:]
    return out


def 两端边界(parts):
    """修饰符 token 流 → (头缀个数, 尾缀起点). 非修饰符 (文) 是正文 (RD20 §1).

    整行没有正文时以链接为界 (链接的展示词站中间): 链接前→前缀, 链接及其后→尾缀.
    没有链接的纯修饰符行对半分 — 前面对前面, 后面对后面.
    """
    n = len(parts)
    i = 0
    while i < n and parts[i][0] != "文":
        i += 1
    if i == n:
        a = next((a for a, (kind, _, _) in enumerate(parts) if kind == "链"), n // 2)
        return a, a
    j = n
    while j > i and parts[j - 1][0] != "文":
        j -= 1
    return i, j


def 拆修饰符(txt):
    """两端贪心吞修饰符, 返回 (前缀 [(kind,tok)], 展示文本, 尾缀 [(kind,tok)]).

    展示文本是中间原文切片 (两端去空白): 换行/多空格照留 (9.20).
    """
    parts = 修饰符分词(txt)
    i, j = 两端边界(parts)
    起 = parts[i][2] if i < len(parts) else len(txt)
    止 = parts[j][2] if j < len(parts) else len(txt)
    # 两端去分隔符 (空白和 `_`, RD20 §1); 中间的 `_` 是正文, 不动
    return ([(k, t) for k, t, _ in parts[:i]],
            txt[起:止].strip(" \t\n\r\f\v_"),
            [(k, t) for k, t, _ in parts[j:]])


def 格式化时间戳(stamp):
    """灰字展示: 统一成 全戳 `YY-MM-DD HH:MM` / 日期 / 时分, 月日时分补零. 不认识的返回原文."""
    raw = stamp.strip()
    m = re.fullmatch(r"(\d{2})[_-](\d{1,2})[_-](\d{1,2})(?:[ -](\d{1,2})[_:](\d{1,2}))?", raw)
    if m:
        y, mo, d, h, mi = m.groups()
        out = f"{y}-{int(mo):02d}-{int(d):02d}"
        return out + (f" {int(h):02d}:{int(mi):02d}" if h else "")
    m = re.fullmatch(r"(\d{1,2})[_:](\d{1,2})", raw)
    if m:
        h, mi = m.groups()
        return f"{int(h):02d}:{int(mi):02d}"
    return raw


def 取时间戳(txt):
    """灰字用的时间戳: 两端修饰符区第一个; 没有就看括号链接组里 (RD20 §2.4); 修饰符区优先."""
    head, _, tail = 拆修饰符(txt)
    stamps = [tok for kind, tok in head + tail if kind == "戳"]
    if not stamps:
        for kind, tok, _ in 修饰符分词(txt):
            if kind == "链" and 是链接组(tok):
                inner = tok[1:-1]
                stem = inner[:-4] if inner.endswith(".dog") else inner
                h, _, t = 拆修饰符(stem)
                stamps = [tok2 for kind2, tok2 in h + t if kind2 == "戳"]
                if stamps:
                    break
    return _合并两段戳(stamps)[0] if stamps else ""
