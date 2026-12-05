#!/usr/bin/env bash
#
# cat 库发版: 生成数据 → 算版本号 → 提交 → 打 tag → 推送.
#
#   openlib/cat/部署/release.sh
#   openlib/cat/部署/release.sh --dry-run   只生成和改版本号, 不提交/打 tag/推送
#
# 版本: 年.月.日 + 全局递增号, 如 26.12.5.138.
# tag: 1.0.<递增号>, 如 1.0.138 (SPM 只认三段 semver).
set -euo pipefail

usage() {
    echo "用法: $0 [--dry-run]" >&2
    exit 1
}

dry=0
case "${1:-}" in
    "") ;;
    --dry-run) dry=1 ;;
    *) usage ;;
esac

root="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$root"

versions="$(python3 - <<'PY'
import re
import subprocess
from datetime import date

tags = subprocess.run(
    ["git", "tag", "-l"], check=True, capture_output=True, text=True
).stdout.split()
builds = []
for t in tags:
    m = re.fullmatch(r"(?:v)?1\.0\.(\d+)", t)
    if m:
        builds.append(int(m.group(1)))
    # 兼容旧格式 v26.12.5+1
    m = re.fullmatch(r"v\d+\.\d+\.\d+\+(\d+)", t)
    if m:
        builds.append(int(m.group(1)))
n = max(builds, default=0) + 1
d = date.today()
prefix = f"{d.year % 100}.{d.month}.{d.day}"
print(f"{prefix}.{n} 1.0.{n}")
PY
)"
read -r ver tag <<< "$versions"

if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    echo "tag $tag 已存在" >&2
    exit 1
fi

if ! git diff --cached --quiet; then
    echo "暂存区已有别的改动, 先提交或撤销再发版" >&2
    exit 1
fi

echo "==> 版本 $ver, tag $tag"
echo "==> 生成数据"
python3 openlib/cat/部署/build.py

echo "==> 验证生成物"
swift build
PYTHONPATH=openlib/cat/python python3 -c 'import cat'
ruby -Iopenlib/cat/ruby/lib -e 'require "cat"'

echo "==> 改版本号"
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
