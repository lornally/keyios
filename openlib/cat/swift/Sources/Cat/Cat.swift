// icon 关键词标准: 数据在 Data.swift (由 tools/build.py 生成).

/// 按图标名取 SVG。传关键词请先查 `keywords`。
public func icon(for name: String) -> String? {
    icons[name]
}
