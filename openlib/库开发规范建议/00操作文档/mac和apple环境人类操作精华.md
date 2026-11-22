## 局域网三台Mac小结 (2026-08-29 扫的)

> 访问一律用 `.local` 主机名, IP 变了也能连. 用户名 = 各机器自己的 macOS 登录账号 (本机是 `x`).

| 机器                                 | 系统               | .local 主机名                     | 当前IP         | 开了啥          |
| ------------------------------------ | ------------------ | --------------------------------- | -------------- | --------------- |
| 茂弘的Mac Studio15 (**本机**/开发机) | macOS 15.7.9 arm64 | `Mac-Studio15.local`              | 192.168.124.16 | ssh + smb + vnc |
| 茂弘's Mac Studio26 (服务器)         | macOS 26           | `s-Mac-Studio26.local`            | 192.168.124.57 | 只有 smb        |
| 驺虞茂弘's MacBook Pro (服务器)      | macOS 12 Intel     | `zouyumaohongs-MacBook-Pro.local` | 192.168.124.9  | ssh + smb + vnc |

## 访问命令

- 敲命令(只macos12那台开了ssh): `ssh 用户名@zouyumaohongs-MacBook-Pro.local`
- 看桌面(仅macos12): Finder ⌘K → `vnc://zouyumaohongs-MacBook-Pro.local`
- 传文件: Finder ⌘K → `smb://zouyumaohongs-MacBook-Pro.local` 或 `smb://s-Mac-Studio26.local`
- macos26那台想敲命令的话, 得先去它上面开 系统设置→通用→共享→远程登录

## 怎么确认这些情况的 (没AI也能自己一步步做)

1. 看谁开了ssh: `dns-sd -B _ssh._tcp local.` — 广播里会出现机器显示名
2. 看谁开了文件共享: `dns-sd -B _smb._tcp local.` — 同样按显示名列出
3. 显示名 → 可连的主机名: `dns-sd -L "电脑显示名" _smb._tcp local.` — 输出 `can be reached at xxx.local`
4. 主机名 → IP: `dns-sd -G v4 xxx.local` (或 `ping xxx.local` 看第一行括号里的IP)
5. 认系统版本: 连ssh看banner, `SSH-2.0-OpenSSH_8.6` 是macOS 12, 新版号对应新系统; 或扫端口 22=ssh/445=smb/5900=vnc, 开了哪些就代表能用哪些
6. 看本机IP: `ipconfig getifaddr en0`

```sh
# 看谁被允许屏幕共享 (组里有你的账号=没问题; 组不存在或空=可能"所有用户"或用UI查)
sudo dscl . -read /Groups/com.apple.access_screensharing GroupMembers
# 确认ARD代理在跑
sudo /System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart -status
```



# 远程调试

## 远程电脑打开端口

系统设置-通用-共享

1. 文件共享 smb访问
2. 远程登录 ssh访问
3. 屏幕共享/远程管理 vnc访问

### 三个服务怎么选

- 只是拷文件 → **SMB**: Finder ⌘K 输 `smb://ip`, 像本地磁盘一样拖.
- 只想敲命令 → **SSH**: 走22端口, 只传文字没画面. 适合无头机器.
- 要看屏幕 → **VNC 系** (屏幕共享/远程管理), 区别在VNC之外:
  - **屏幕共享** = 纯VNC, 一个共享密码, 谁拿到谁连. 远程帮人看问题够用.
  - **远程管理** = VNC + ARD管理层, 按用户授权+分权限(看/控/拷文件/执行命令). 开它自动顺带开屏幕共享.

## 查找可以操作的服务器

```sh
1. 别记IP, 用 `.local` 主机名 (Mac默认有Bonjour): `ssh 电脑名.local`. IP随便变都能连. 电脑名在 系统设置→通用→共享→电脑名称.
2. 列出局域网所有开了"远程登录"的Mac (自带): `dns-sd -B _ssh._tcp local.` — 广播方式, 开远程登录的都会报名字.
3. 看局域网在线机器: `arp -a` (最近通信过的IP, 但不保证开ssh).
4. 想扫谁开22端口: 装nmap后 `nmap -p 22 192.168.x.0/24`.
5. 常用机器写进 `~/.ssh/config` 加别名, 之后 `ssh 别名` 即可.
```

## 桌面连接

**方法一（最简单，Finder 直连）：**

1. Finder → 菜单栏"前往" → "连接服务器…"（⌘K）
2. 输入 `vnc://192.168.124.9` → 连接
3. 弹窗选"注册用户"，输入 Intel 机上那个 mac 账号的用户名和密码（驺虞茂弘's MacBook Pro 的登录账号）
4. 连上后就是完整桌面，可以看转菊花现场、点菜单、抓日志

**方法二（屏幕共享 app）：**

- 打开"屏幕共享"（Spotlight 搜 Screen Sharing），地址填 `192.168.124.9`，同样登录

**注意：**

- 需要 Intel 机上**已登录的 mac 用户**账号（不是 Apple ID）
- 如果 Intel 机正在锁屏，远程连接会先显示锁屏界面，登录后进桌面
- 屏幕共享同时只能一个人操作；如果你正远程操作，SSH 我这边也可以并行（不冲突，只是别同时抢 GUI）

## ssh 连接

```sh
ssh 用户名@ip
# 我一般都把秘钥copy上去, 免除密码登录的痛苦.
```



# apple开发app需要的网络操作, 以i版举例

本地沙盒包 **缺一个 profile, 需要你建**:

你之前搞好的 `keydogi.provisionprofile` 是 **App Store Connect 类型**(商店/TestFlight 用, 已验证带 iCloud ✓)。但本地沙盒包(dmg)是 **Developer ID 签名**, 需要另一个 **Developer ID 类型**的 profile:

1. developer.apple.com → Profiles → 新建 → **Distribution → Developer ID → Mac**
2. App ID 选 `cn.isuyu.keydogi`(已开 iCloud), 证书选 Developer ID Application
3. 下载放到 `打包/codexPlan/codexIntelPlan/profiles/keydogi_dev_id.provisionprofile`

这个绕不开 — 带 iCloud entitlements 的 Developer ID 包必须有 profile, 否则启动即被杀(M 版探针实证过)。



## B. i版 iCloud: 与 M 版共用容器 (10.14 起, 不再建独立容器)

i版和 M 版挂**同一个容器** `iCloud.cn.isuyu.keydog`, iCloud Drive 里是同一个 "Keydog" 文件夹, 两版日记互通. 旧独立容器 `iCloud.cn.isuyu.keydogi` 已弃 — 后台空壳删不掉, 无害; 里面残留的日记拖进 "Keydog/diary/" 即可.

> 更正: "容器 id 必须和 bundle id 一致"是**错的** (老文档错规则) — 苹果只要求 `iCloud.` 前缀 + 账号内唯一, 同账号多个 App ID 可以挂同一容器.

#### B1. 给 App ID 关联容器 (约 2 分钟)

1. 打开 https://developer.apple.com/account/resources/identifiers/list (登录开发者账号)
2. 右上角类型下拉框切到 **App IDs** (这个页面也管 iCloud Containers, 靠下拉框切换)
3. 列表里找到 **`cn.isuyu.keydogi`** (Description "for intel only"), 点进去
4. 翻到 **Capabilities** 区, 找到 **iCloud** 那一行 (不是 "iCloud Drive"; 在 CloudKit 上面), 勾 **Enable**
5. 子选项勾 **CloudDocuments** (CloudKit 不勾 — 咱们只用文件夹, 不用数据库) → 点出现的 **Configure**
6. 容器列表里: **勾上 `iCloud.cn.isuyu.keydog`** (M 版那个), **去掉 `iCloud.cn.isuyu.keydogi`** — 只留一个 (app 代码用 nil 探"第一个容器", 留两个拿哪个不确定)
7. 点 **Save**/Done → 回到页面右上角 **Save**. 确认 iCloud 显示 Enabled, 容器是 `iCloud.cn.isuyu.keydog`

#### B2. 重签两个 profile (替换, 各约 2 分钟)

profile 是苹果按 App ID **当时**的配置签发的 — App ID 改了, 不重签不生效. 两个都要:

1. 打开 https://developer.apple.com/account/resources/profiles/list
2. **`keydog intel`** (主 app, App Store 类型) → 点进去 → **Edit** → **不改任何设置** → **Save** → **Download** → 替换 `打包/codexPlan/codexIntelPlan/profiles/keydogi.provisionprofile`
3. **keydogi 的 Developer ID 类型 profile** (本地 dmg 用, 就是 §A 建的那个) → 同样 Edit→Save→Download → 替换 `打包/codexPlan/codexIntelPlan/profiles/keydogi_dev_id.provisionprofile`
   - 认法: App ID 是 `cn.isuyu.keydogi` 且类型 Developer ID 的那条
4. ql 的 profile 不用动 (ql 不带 iCloud)

放好后告诉 AI: AI 会复验 (错配一秒定位) 并重打包上传.



# apple 开发者后台人类操作 (通用)

> 底线: API key 只能**读**数据, 建不了 profile/容器/证书 (403), 这些只能人肉网页.

## 注册 Bundle ID / App ID

1. https://developer.apple.com/account/resources/identifiers/list
2. 右上角类型下拉框切到 **App IDs** (同一页面也管 iCloud Containers, 靠下拉框切换)
3. "+" → App IDs → 平台选 macOS → Bundle ID 填 `cn.isuyu.xxx` → Description 随便
4. 注册后回到列表, 点进去可开 Capabilities (如 iCloud)

## 创建 App 记录 (App Store Connect)

1. https://appstoreconnect.apple.com → 我的 App → "+" → 新建
2. 名称 / 套装 ID (选刚注册的 bundle id) / SKU (随便唯一字符串, 如 `keydog2026`)
3. 弹窗让选 Capabilities / App Services / Capability Requests → **不用选**
4. 提示"仅供情报用途"→ 对, 没关系

## 证书 (三张, 各管一个活)

| 证书 | 管什么 |
|------|--------|
| Apple Distribution | 签 App Store / TestFlight 的 app 本体 |
| Mac Installer Distribution | 签 .pkg 安装包 |
| Developer ID Application | 本地分发签名 (配合公证) |

流程 (全是人肉):
1. 钥匙串访问 → 证书助理 → 从证书颁发机构请求证书 → 存 `.certSigningRequest`
2. Apple Developer → Certificates → 新建 → 选类型 → 上传 CSR → 下载 `.cer`
3. 双击 `.cer` 装进钥匙串, 确认无红叉
4. **换新机器 = 丢了签名私钥, 必须重新走一遍**

## 公证凭证 (一次性)

1. https://appleid.apple.com → 登录与安全 → App-Specific Passwords → 生成 (标签 `notarytool-python`)
2. 存: `xcrun notarytool store-credentials "python" --apple-id 邮箱 --team-id 团队ID --password "xxxx-xxxx-xxxx-xxxx"`
3. `--password` 是 App-Specific Password, **不是登录密码**; profile 名 (python) 至少 3 字符
4. 验证: `xcrun notarytool history --keychain-profile "python"`

## Provisioning Profile 重新签发 (让 profile 跟上 App ID 新配置)

1. https://developer.apple.com/account/resources/profiles/list
2. 找到对应 profile → 点进去 → Edit → **啥都不改** → Save
   - 原理: profile 是苹果签名的描述文件, 本机改不了内容, Edit→Save 是让苹果按 App ID 最新配置重签
3. 详情页 Download → 判断新旧看文件大小 (多了 entitlements 会变大)
4. 浏览器下载的 profile 常带 `com.apple.quarantine` 属性, 直接拷进 bundle 会出怪问题 (打包脚本已内置清理, 人肉别手动改它)

## TestFlight 加 build 验证

1. https://appstoreconnect.apple.com → 我的 App → 选 app
2. TestFlight 标签页 → 内部测试组 → 把最新 build 加进组 (旧 build 换掉)
3. 测试机 TestFlight app 里安装
4. 上传后 build 迟迟不出现 → 看 **App → TestFlight → 构建版本旁的红色感叹号** (被静默拒的报错只在网页/邮箱可见)
5. 查状态可用 ASC REST API, `filter[version]` 填 **CFBundleVersion (纯整数 tag)** 不是 5 位版本号

## 审核被拒

- 常见 4.3 图标重复: 两个 app 用了同一个 icns → 换一个图标重新提交
- 已提交新版本后旧消息的红叹号还挂着 → 正常残留, 不用管

## iCloud 续费 (中国区)

- 状态看 https://developer.apple.com/account?view=membership (年费 RMB688, 团队 ID S6C429H97P)
- 中国区续费必须用 iOS 的 **Apple Developer** app (不是 Mac App Store 里那个), 登录后找会员资格/续订
- 手机和 Mac 的 app 里都没付款按钮 → 常见, 换 iOS 的 Apple Developer app 看 Profile 页



# 常见系统拦截 / 安装/故障

## Gatekeeper 拦截 (下载的 app 打不开)

- 绕过一次: **右键 app → 打开** → 确认打开
- 检查签名状态: `spctl -a -t exec -vv /path/xxx.app`
- 清 quarantine 属性: `xattr -d com.apple.quarantine /path/xxx.app`
- 已公证+装订 (staple) 的包不该被拦; 被拦先怀疑没走完公证

## pkg / dmg 安装

- pkg 静默安装要管理员密码: `sudo installer -pkg xxx.pkg -target /`
- dmg 不用密码: 挂载 → 拖进 /Applications
  - 若报 Permission denied → /Applications 里有旧的 root 所有的同名 app, `sudo rm -rf` 删掉再拖

## codesign 的坑

- app bundle 内不能有**非 ASCII 文件名** (如中文文件名), 否则 codesign 报 `the sealed resource directory is invalid`
- 排查: `find xxx.app -type f -name '*[!-~]*'`



## os26 黑屏事件救法 (2026-08-29, 已实测)

现象: 灯亮、屏幕黑、怎么按都没反应, 以为死机.
真相: **没死机**. ssh还能连=网络活着. 机器醒着(displaysleep 0)、WindowServer进程还在 → 是图形管线卡死.
救法: ssh进去重启图形服务, 几秒后回登录界面:
```sh
sshpass -p 密码 ssh bergman@192.168.124.57 "echo 密码 | sudo -S pkill -9 WindowServer"
```
判断标准: **ssh能连 = 没死机, 别长按电源**; 只有 ssh 完全连不上才考虑强关.
预防: 长时间GUI会话+远程控制叠加易触发; 偶发不用管, 频繁才查外接显示器/CPU狂转进程.



# 发布app

**核心: TestFlight 和 App Store 共用同一个 build** — d_sign_upload.sh 上传的 build 两边通用, 不用重新打包/上传。剩下的全是 App Store Connect 网页操作 (app 记录、证书、profile 早就有了, TestFlight 能跑就说明齐了)。

### 0. 确认协议 (最常被卡的点)
https://appstoreconnect.apple.com → 左侧"协议、税务和银行业务" → 协议状态全部"有效"。免费 app 也要接受"免费 App 协议", 没接受点不了提交。

### 1. 建版本 + 挂 build
我的 App → Keydog → **App Store** 标签 → macOS 版本列表 → "+" 新建版本:
- **版本号填 3 段: `26.8.29`** (不是 5 位完整版本号; ASC 只认 3 段纯数字, 第 4 位整数 tag 是构建号 `CFBundleVersion`, 自动对应)
- 点"构建版本"的 **+** → 选 TestFlight 验证过的那个 build

### 2. 填版本信息 (页面顶部会列"完成此项"清单, 照着补)
- 版本信息: 描述 / 更新日志 / 关键词 / 分类
- 截图: macOS 至少 1 张 ≥1280×800 (`打包/AppStore/` 有 `resize_screenshots.sh`)
- 年龄分级: 填问卷
- 定价与销售范围: 免费或定价
- App 隐私: 数据收集声明 + **隐私政策 URL** (日记类收集数据, 不填发布不了)

### 3. App 审核信息
- 审核备注: 写"无需登录即可使用"(或给测试账号); 填联系人邮箱
- 出口合规: Info.plist 已带 `ITSAppUsesNonExemptEncryption=false`, 若被问选"否"(仅用豁免加密)

### 4. 提交
右上角 **"提交以供审核"** → 确认对话框按实际选 → 状态: 等待审核 → 审核中 (一般 1~3 天)

### 5. 审核通过后发布
- 状态变"可供销售" → 右上角 **"发布此版本"**
- 首次上架: 发布后几分钟~几小时 App Store 可见

### 被拒怎么办
红叹号/开发者邮件会写明原因, 改完信息点"提交以供审核"重提即可, **不用重新打包**。跟 TestFlight 那条"上传成功但 build 不出现"的静默拒是两码事, 提审被拒会在页面直接给理由。