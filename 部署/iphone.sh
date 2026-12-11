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
# 输出所有候选 "<UDID> <devicectl identifier>"; DEVICE 可指定其中任意一个。
# list 里的 connection.state 会滞后, 真正能不能用交给 device info details 逐台判断。
CANDIDATES=$(python3 -I - "$DEVLIST" "${DEVICE:-}" <<'PY'
import json
import sys

with open(sys.argv[1]) as f:
    devices = json.load(f)["result"]["devices"]

want = (sys.argv[2] if len(sys.argv) > 2 else "").lower()
found = False
for d in devices:
    props = d.get("properties") or {}
    hw = props.get("hardware") or d.get("hardwareProperties") or {}
    udid = hw.get("udid") or ""
    ident = d.get("identifier") or ""
    if (hw.get("reality") or "").lower() == "simulated" or not udid:
        continue
    if want and want not in (udid.lower(), ident.lower()):
        continue
    print(udid, ident)
    found = True

if not found:
    print(f"没找到真机 (DEVICE={sys.argv[2] or '未指定'})。", file=sys.stderr)
    sys.exit(3)
PY
) || exit 1

# 已配对 ≠ 现在能用。手机可能刚插线/刚解锁, 等最多 30 秒, 每 3 秒重查一次。
BUILD_DEVICE=""
RUN_DEVICE=""
LAST_DETAILS=""

检查已连接() {
  while read -r UDID IDENT; do
    [[ -z "$UDID" ]] && continue
    local DETAILS
    DETAILS=$(xcrun devicectl device info details --device "$UDID" 2>&1) || continue
    if grep -q "Device State: connected" <<<"$DETAILS"; then
      BUILD_DEVICE=$UDID
      RUN_DEVICE=$IDENT
      return 0
    fi
    LAST_DETAILS=$DETAILS
  done <<<"$CANDIDATES"
  return 1
}

# 公司 Wi-Fi 常屏蔽 mDNS, devicectl 就找不到无线 iPhone。
# 现成工具会单播问手机 IP 的 _remotepairing, 再用 dns-sd -P 在 Mac 本地重播。
try_wireless() {
  local tool
  tool=$(command -v iphone-wireless 2>/dev/null || true)
  if [[ -z "$tool" && -x "$HOME/.local/bin/iphone-wireless" ]]; then
    tool="$HOME/.local/bin/iphone-wireless"
  fi
  [[ -n "$tool" ]] || return 0
  echo "==> 连不上, 试 iphone-wireless 修复无线发现 (同一 Wi-Fi; 首次会问手机 IP)"
  "$tool" || echo "    iphone-wireless 没成功, 继续等"
}

if ! 检查已连接; then
  try_wireless
  if ! 检查已连接; then
    echo "==> 没连上, 等 30 秒; 请解锁 iPhone / 插数据线 / 确认和 Mac 同一 Wi-Fi"
    for _ in $(seq 1 10); do
      printf '.'
      sleep 3
      检查已连接 && break
    done
    echo
  fi
fi

if [[ -z "$BUILD_DEVICE" ]]; then
  echo "没等到真机。最后看到的状态:" >&2
  grep -E "Device State|Pairing State|Last Connection Date" <<<"$LAST_DETAILS" >&2 \
    || echo "（读不到 device info details）" >&2
  echo '插上数据线, 解锁 iPhone 并点"信任"; 无线调试要先在 USB 连过并打开 "Connect via network", 且和 Mac 同一 Wi-Fi。' >&2
  echo "同一 Wi-Fi 还找不到, 多半是路由器的客户端隔离/访客网络; 直接插线最稳。" >&2
  echo "公司 Wi-Fi 屏蔽 mDNS 时先跑 iphone-wireless; 首次输入手机 IP (设置→Wi-Fi→当前网络)。" >&2
  echo "也可以直接从 TestFlight 装最新 build。" >&2
  exit 1
fi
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
如果信任时弹"无法验证服务器信息": 让手机先切蜂窝网络 (关 Wi-Fi/代理), 信任完再切回 Wi-Fi。
EOF
  else
    echo "启动失败, 看上面的原始错误。" >&2
  fi
  exit 1
fi
echo "$LAUNCH_OUT" | tail -3
