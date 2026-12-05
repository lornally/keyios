#!/usr/bin/env bash
#
# cat 库发版: 生成数据 → 改版本号 → 提交 → 打 tag → 推送.
#
#   openlib/cat/tools/release.sh 0.1.1
#   openlib/cat/tools/release.sh 0.1.1 --dry-run   只生成和改版本号, 不提交/打 tag/推送
#
# 三种语言共用一个 tag: pip/Ruby 从 git 拉, SPM 认 tag.
set -euo pipefail

usage() {
    echo "用法: $0 <版本号> [--dry-run]" >&2
    echo "  例: $0 0.1.1" >&2
    exit 1
}

[[ $# -ge 1 ]] || usage
ver="${1#v}"
dry=0
[[ "${2:-}" == "--dry-run" ]] && dry=1

[[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
    echo "版本号要形如 0.1.1: $ver" >&2
    exit 1
}
tag="v$ver"

root="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$root"

if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    echo "tag $tag 已存在" >&2
    exit 1
fi

if ! git diff --cached --quiet; then
    echo "暂存区已有别的改动, 先提交或撤销再发版" >&2
    exit 1
fi

echo "==> 生成数据"
python3 openlib/cat/tools/build.py

echo "==> 改版本号 $ver"
python3 - "$ver" <<'PY'
import re
import sys
from pathlib import Path

版本 = sys.argv[1]
for 路径, 键 in [
    (Path("openlib/cat/python/pyproject.toml"), "version"),
    (Path("openlib/cat/ruby/cat.gemspec"), "spec.version"),
]:
    文本 = 路径.read_text(encoding="utf-8")
    新, 次数 = re.subn(
        rf'(?m)^(\s*{re.escape(键)}\s*=\s*")[^"]*(")',
        rf"\g<1>{版本}\g<2>",
        文本,
    )
    if 次数 != 1:
        raise SystemExit(f"{路径}: {键} 改了 {次数} 处, 预期 1 处")
    路径.write_text(新, encoding="utf-8")
PY

echo "==> 暂存数据改动"
git add -u openlib/cat/key.yaml openlib/cat/*.yaml openlib/cat/python openlib/cat/swift openlib/cat/ruby openlib/cat/图标清单.md
git add -- openlib/cat/*.yaml  # 新增的主题 yaml 还没被跟踪

if git diff --cached --quiet; then
    echo "没有可发的改动" >&2
    exit 1
fi

if (( dry )); then
    echo "==> --dry-run: 已生成改动, 未提交/打 tag/推送"
    git status --short
    git reset -q  # 别占着暂存区, 正式发版还要用
    exit 0
fi

echo "==> 提交"
git commit -m "release cat $tag

Co-Authored-By: Claude Code <noreply@anthropic.com>"

echo "==> 打 tag $tag"
git tag "$tag"

echo "==> 推送"
git push origin HEAD
git push origin "$tag"
