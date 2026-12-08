#!/usr/bin/env bash
#
# 真机: 构建 -> 安装 -> 启动。不用等 TestFlight (上传+处理), 插上 iPhone 就能测。
#
#   ./部署/iphone.sh             Release 构建, 和 TestFlight 同一份配置
#   ./部署/iphone.sh --debug     Debug 构建
#   DEVICE=<UDID 或 devicectl identifier> ./部署/iphone.sh   多台真机时指定用哪台
#
# 前提:
#   * iPhone 用数据线连着 Mac, 已解锁, 已在"访达/Xcode"里点过"信任"
#   * iPhone 已开 设置 -> 隐私与安全性 -> 开发者模式 (开的时候会要求重启一次)
#   * 第一次装开发签名包还要信任一次开发者证书, 见脚本末尾的提示
#   * 自动签名会用 project.yml 里的 DEVELOPMENT_TEAM 去拉开发 profile
#
# 和 make.sh 的分工:
#   make.sh  = 模拟器 (读 Mac 上真实 iCloud 目录, 能测界面, 测不到 iCloud 容器)
#   iphone.sh = 真机   (走真的 iCloud 容器, "第一次打开慢"只有这里能复现)
set -euo pipefail
# 脚本归档在 部署/ 里, 工程 (project.yml) 在 ../code
cd "$(dirname "$0")/../code"

PROJECT=Keyios
SCHEME=Keyios
BUNDLE_ID=cn.isuyu.keyios

# 自动签名用的 App Store Connect API key (和 release.sh / macOS 版 Keydog 同一把)。
# 有它就**不用**在这台 Mac 的 Xcode 里登录 Apple ID: xcodebuild 会拿它去后台
# 拉开发证书和带 iCloud 能力的 profile。key 文件不在仓库里, 换机器要自己放。
KEY_ID=2286U5XBNK
ISSUER=0dba0a22-a772-40a8-98c9-46d2b083856c
API_KEY="$HOME/.private_keys/AuthKey_${KEY_ID}.p8"
AUTH_ARGS=(-allowProvisioningUpdates)
if [[ -f "$API_KEY" ]]; then
  AUTH_ARGS+=(
    -authenticationKeyPath "$API_KEY"
    -authenticationKeyID "$KEY_ID"
    -authenticationKeyIssuerID "$ISSUER"
  )
else
  echo "提示: 没找到 $API_KEY; 自动签名需要先在 Xcode 里登录 Apple ID。" >&2
fi

CONFIG=Release
if [[ "${1:-}" == "--debug" ]]; then CONFIG=Debug; fi

echo "==> xcodegen generate"
xcodegen generate >/dev/null

# 找真机。两个工具要的设备号不是同一个:
#   xcodebuild -destination id=…  要硬件 UDID, 形如 00008101-0005150A213A001E
#   xcrun devicectl --device …    要 devicectl 自己的 identifier
# 不同 Mac / Xcode 下文本输出的 Identifier 列含义不一样 (有的给 UDID, 有的给
# CoreDevice UUID), 所以不解析文本, 只读 devicectl 承诺稳定的 JSON。
command -v python3 >/dev/null 2>&1 || {
  echo "缺 python3 (命令行工具自带; 没有就 xcode-select --install)。" >&2
  exit 1
}
DEVLIST=$(mktemp)
trap 'rm -f "$DEVLIST"' EXIT
xcrun devicectl list devices --json-output "$DEVLIST" >/dev/null 2>&1 || {
  echo "devicectl 读不出设备列表。确认 Xcode 正常, iPhone 插着且已解锁。" >&2
  exit 1
}
# 输出 "<UDID> <devicectl identifier>"; DEVICE 可指定其中任意一个。
# 只挑真正连上的物理机: devicectl 会一直列着配对过但不在场的旧设备
# (state=unavailable), xcodebuild 看不到它, 选它只会在后面报一串 destination 错误。
DEVICE_INFO=$(python3 -I - "$DEVLIST" "${DEVICE:-}" <<'PY'
import datetime
import json
import sys

with open(sys.argv[1]) as f:
    devices = json.load(f)["result"]["devices"]

want = (sys.argv[2] if len(sys.argv) > 2 else "").lower()
在线 = {"connected", "available"}


def 上次连接(conn):
    t = conn.get("lastConnectionDate")
    if not isinstance(t, (int, float)):
        return ""
    # CFAbsoluteTime: 2001-01-01 起的秒数
    x = datetime.datetime(2001, 1, 1, tzinfo=datetime.timezone.utc) + datetime.timedelta(seconds=t)
    return x.astimezone().strftime("%Y-%m-%d %H:%M")


found = []
for d in devices:
    props = d.get("properties") or {}
    hw = props.get("hardware") or d.get("hardwareProperties") or {}
    udid = hw.get("udid") or ""
    ident = d.get("identifier") or ""
    if (hw.get("reality") or "").lower() == "simulated" or not udid:
        continue
    if want and want not in (udid.lower(), ident.lower()):
        continue
    conn = props.get("connection") or {}
    state = str(conn.get("state") or "").lower()
    name = (props.get("state") or {}).get("name") or "iPhone"
    found.append((udid, ident, state, name, 上次连接(conn)))

usable = [x for x in found if x[2] in 在线]
if usable:
    print(usable[0][0], usable[0][1])
    sys.exit(0)

if not found:
    print(f"没找到真机 (DEVICE={sys.argv[2] or '未指定'})。", file=sys.stderr)
else:
    print("找到已配对的设备, 但现在没连上:", file=sys.stderr)
    for udid, _ident, state, name, last in found:
        print(
            f"  {name} ({udid}): {state or '未知'}"
            + (f", 上次连接 {last}" if last else ""),
            file=sys.stderr,
        )
    print('插上数据线, 解锁 iPhone 并点"信任"; 或让 iPhone 和 Mac 连同一个 Wi-Fi 后重试。', file=sys.stderr)
sys.exit(3)
PY
) || exit 1

BUILD_DEVICE=${DEVICE_INFO%% *}
RUN_DEVICE=${DEVICE_INFO#* }
echo "==> 真机 $BUILD_DEVICE"

echo "==> 构建 ($CONFIG)"
xcodebuild -project "$PROJECT.xcodeproj" -scheme "$SCHEME" -configuration "$CONFIG" \
  -destination "id=$BUILD_DEVICE" -derivedDataPath .build/device \
  "${AUTH_ARGS[@]}" build 2>&1 | tail -5

APP=".build/device/Build/Products/$CONFIG-iphoneos/$PROJECT.app"
if [[ ! -d "$APP" ]]; then
  echo "没找到 $APP" >&2
  exit 1
fi

echo "==> 安装"
xcrun devicectl device install app --device "$RUN_DEVICE" "$APP"

echo "==> 启动"
if ! LAUNCH_OUT=$(xcrun devicectl device process launch --terminate-existing \
  --device "$RUN_DEVICE" "$BUNDLE_ID" 2>&1); then
  echo "$LAUNCH_OUT"
  if grep -qi "unlock" <<<"$LAUNCH_OUT"; then
    echo "手机锁着。解锁 iPhone 后再跑一次 ./部署/iphone.sh (或直接点桌面图标)。" >&2
  elif grep -qi "trusted\|Security" <<<"$LAUNCH_OUT"; then
    cat >&2 <<'EOF'

启动被系统拒了。开发签名的 app 第一次装到手机上, 要先让系统登记 + 信任证书:
  1. 点桌面上的 Keyios -> 弹"无法验证的App" -> 取消
  2. 设置 -> 通用 -> VPN与设备管理 -> 开发者App
     -> "Apple Development: ..." -> 信任 (iOS 26+ 可能叫"允许并重新启动")
     这一步要联网验证, ppq.apple.com 要能通 (国内网络可能要代理)
  3. 再跑一次 ./部署/iphone.sh, 或直接点桌面图标
找不到"开发者App": 重启手机再看; 还是没有就是 iOS 的坑, 先用 TestFlight 测。
EOF
  else
    echo "启动失败, 看上面的原始错误。" >&2
  fi
  exit 1
fi
echo "$LAUNCH_OUT" | tail -3
