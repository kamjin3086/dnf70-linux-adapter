# 在 Linux / Proton 上跑 DNF70 单机包

正常使用只需 [首次铺包](#1-铺包首次-clone-之后) 和 [桌面启动](#2-一条命令启动) / [Steam Deck](#4-steam-deck)。第 3、5、7、8 节是手工启动、日志与实验细节，不是安装步骤。

[前置条件](prerequisites.md) · [日常速查](quickstart.md) · [排错](#6-排错) · [备份](#9-备份与清理) · [实测范围](status.md)

本手册走 Proton/Wine，不使用 QEMU。另见 [Windows 虚拟机指南](windows-vm.md)；虚拟机与 Deck 的启动和配置互不影响。

## 1. 铺包（首次 clone 之后）

下面是**干净 clone 装 v1.1** 的流程。先按[前置条件](prerequisites.md)取得文件；如果是游戏更新包 1.2，改走[并排安装指南](notes/update-pack-1.2.md#安装更新包)。

```bash
mkdir -p "$HOME/DNF70"
git clone https://github.com/kamjin3086/dnf70-linux-adapter.git "$HOME/DNF70"
cd "$HOME/DNF70"
```

把 `src` 改为实际解包目录：这一级下应有 `地下城与勇士/`、`Server-70s3a3/`、`launcher-config.json`。以下命令仅用于首次放入文件，不用于覆盖已安装版本。

```bash
(
  set -e
  src="$HOME/Downloads/DNF70-单机包"  # 换成实际路径
  dest=versions/v1.1
  for name in 地下城与勇士 Server-70s3a3 launcher-config.json; do
    if [ -e "$dest/$name" ] || [ -L "$dest/$name" ]; then
      printf '目标已存在，不覆盖：%s\n' "$dest/$name" >&2
      exit 1
    fi
    test -e "$src/$name" || { printf '源文件缺失：%s\n' "$src/$name" >&2; exit 1; }
  done
  cp -a -- "$src/地下城与勇士" "$src/Server-70s3a3" "$src/launcher-config.json" "$dest/"
  (cd "$dest" && sha256sum -c ../../manifest/v1.1.sha256)
)
```

**所有项目都通过再往下走。** 失败先核对路径和上游版本，不要重写清单来绕过检查。

```bash
mkdir -p state/v1.1/{store,seed-store,logs}
ln -sfn versions/v1.1 current
readlink current
readlink -e current/local-run/DNF70-batch-test-FG
```

三条 `local-run` 软链随仓库提供，不用重建。上面的命令显式选择 v1.1；`readlink` 应显示 `versions/v1.1`，解析后的存档路径应指向 `state/v1.1/store`。仓库不附存档。若需要初始角色，在停服状态下把同版本上游 `local-run/seed-store/` 内的初始存档复制到本地 `state/v1.1/seed-store/`；只在 `store/` 为空时再复制一份到 `store/`。没有种子则按上游说明初始化。有自己的存档请先[备份再恢复](#9-备份与清理)。

## 2. 一条命令启动

```bash
# 在仓库根目录；PROTON 改成你的实际安装目录
PROTON="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-14" bash deck/start-dnf.sh all
```

脚本行为：建 prefix → 起两个服务端 → 等 `7002`/`17001` 就绪 → 起客户端 → 客户端退出时收掉服务端。频道服的 stdin 必须保持打开。`servers` 只起服务端并常驻；`client` 只起客户端，不清理另外启动的服务端。无 root，不要求系统 Wine。

若重开时报端口占用，先检查是否还有旧 DNF 服务端。旧启动脚本在 `all` 中用 `exec` 替换了负责清理的 shell，且 Proton 的 `steam.exe` 包装层曾在游戏已关后仍不退出。现在客户端用 `runinprefix` 直接启动，并保留父 shell 的清理逻辑。这是单独的启停问题，不是选角变分辨率的原因。

| 环境变量 | 默认 | 说明 |
| --- | --- | --- |
| `DNF_HOME` | 仓库内 `./current`，否则 `~/DNF70/DNF70-单机包` | 游戏目录（版本目录） |
| `COMPAT` | 仓库内 `./state/compat`，否则 `~/DNF70/compat` | prefix 根目录，prefix 在其下 `pfx/` |
| `PROTON` | 在常见 Steam 目录中寻找 GE-Proton 或 Steam 安装的 Proton | 指向包含可执行 `proton` 的目录。装了多份时请显式指定已验证的 GE-Proton 11-14；自动探测不保证挑最新版。 |
| `WINED3D` | `1` | `1` = WineD3D，`0` = DXVK |
| `SERVER_WINE` | 自动 | 有系统 `wine` 时优先用它，否则用 Proton 自带 Wine。要和 GM Tool 共用 DNF 前缀，请显式设 `SERVER_WINE=proton`。 |
| `SNMP` | `0` | `0` = 客户端禁用 wine 的 `inetmib1`/`snmpapi`（原因见 §7.4）；`1` = 不干预，只有确认所用 wine 的 SNMP 表正常时才这么设 |
| `FONT_FIX` | `1` | `1` = 起客户端前把前缀回退字体里过宽的那颗字形改窄（§7.5），改过即跳过；`0` = 不碰 |
| `ARGS` | 读 `launcher-config.json`，读不到用内置默认值 | 客户端参数串（见 `docs/internals.md`） |

prefix 位置约定见 `docs/prerequisites.md`。默认 `WINED3D=1` 的原因见 §7.1。

## 3. 手工步骤

### 3.1 前缀

```bash
export PROTON=~/.local/share/Steam/compatibilitytools.d/GE-Proton11-14
export WINEARCH=wow64
export STEAM_COMPAT_DATA_PATH=~/DNF70/compat      # prefix 实际在 $STEAM_COMPAT_DATA_PATH/pfx
export SteamAppId=0 SteamGameId=0
python3 "$PROTON/proton" runinprefix wineboot -u
```

Proton 与 Steam Runtime 版本要配对：GE-Proton 11-14 配 Steam Runtime 4，Valve Proton 10.0 配 Runtime 3 (Sniper)；错配报的错与游戏无关。不需要装 VC++ 或 WebView2。

**注意 `proton run` 不进 Steam Linux Runtime 容器**（只有 Steam 启动才会）：宿主缺 32 位 X 库时
`winex11.drv` 会静默降级。SteamOS 就缺 `libXi.so.6`、`libXrender.so.1`、`libXcomposite.so.1`
（这三者在 GE-Proton 自己的 `files/lib/*` 里也没有）。桌面模式下只要窗口能出来就说明够用；
要从 shell 里跑或想和 Steam 一致，语法是（GE-Proton 11-14 用 Runtime 4）：

```bash
"$HOME/.local/share/Steam/steamapps/common/SteamLinuxRuntime_4/_v2-entry-point" \
  --verb=waitforexitandrun -- "$PROTON/proton" waitforexitandrun \
  "$DNF_HOME/地下城与勇士/DNF70_v50.exe" '<参数串>'
```

### 3.2 服务端（stdin 不能是 `/dev/null`）

```bash
cd "$DNF_HOME/local-run"
binw=$(printf 'Z:%s' "$DNF_HOME/Server-70s3a3/build/stable" | tr '/' '\\')
dataw=$(printf 'Z:%s' "$DNF_HOME/Server-70s3a3/data/DNF70-channel-info-CG.etc" | tr '/' '\\')

# 频道服：stdin 必须常开（§7.2）
tail -f /dev/null | wine "$binw\\DNF70-Channel-FG.exe" \
    'logs\channel.log' --batch-store DNF70-batch-test-FG --interactive &

wine "$binw\\DNF70-Entrance-FG.exe" 'logs\entrance.log' \
    --script-response "$dataw" 10 --test-port 17001 --interactive &

sleep 5; ss -lnt | grep -E '7002|17001'      # 两个都在才算就绪
```

`Z:` 是 prefix 里的 Unix 根盘，上面两行即「`Z:` + 绝对路径 + 反斜杠」。
没有系统 wine 时把 `wine` 换成 `"$PROTON/proton" run`（启动器已处理）。日志写到 `state/<版本>/logs/`。

### 3.3 客户端

```bash
export SteamAppId=0 SteamGameId=0
export STEAM_COMPAT_DATA_PATH=~/DNF70/compat
export PROTON_USE_WINED3D=1
python3 "$PROTON/proton" run "$DNF_HOME/地下城与勇士/DNF70_v50.exe" \
    '99?127.0.0.1?17001?1?1?01?1?0?0?0?0?1?9n2b1c8r3w8y?0?0?19847'
```

启动后若被 Wine 桌面菜单挡住，需要先关掉它：客户端起来约 10–15 秒时会同步 `SendMessageW` 给 Wine 的
`Shell_TrayWnd`，Wine 于是在**屏幕左上角弹出一个桌面菜单**（`Control Panel` / `Run...` /
`Exit desktop`）。这个菜单不关掉，调用永不返回，客户端就一直单线程空等（没有窗口、
`LocalLow/DNF` 也不创建）。点一下任意 Wine 窗口（或菜单外任何位置）就解。

判断与自动化脚本要注意：这个菜单**不一定**是 `explorer.exe` 窗口类，实机上也见过类名为
`steam_app_0`；用 `xwininfo -root -tree` 按**尺寸**找最稳（约 `104x66+0+0`）。拿到窗口 id 后
`xdotool windowfocus <id>` 再 `xdotool key Escape`，比"点到菜单外"更可靠：

- **最省事的解法是按 `Esc`**：菜单持有键盘焦点时 Esc 直接取消它（gamescope 全屏下实测有效）。
- **游戏模式（gamescope 全屏）下最稳的做法**：按 **Steam 键** → 在切窗口列表里选中一次
  **地下城与勇士** → 菜单消失、画面回到正常缩放，接着就能选角色、进游戏。见 §4.3。
  这个菜单会被放大成整屏（1280×800 里几乎铺满），没有"菜单外"可点。
- 桌面模式点哪里都行，但要点在 Wine 自己的窗口上：点 Wayland 原生窗口（Konsole/Chrome）不会传给它
  —— 弹窗在 XWayland 侧持有指针 grab。

启动后的点击顺序（正常游戏流程，不是绕过）：

1. 选频道界面 → 点频道卡片 → 点 **游戏开始**：客户端连入口服取频道脚本，再连频道服；
2. 选择角色界面 → 点 **游戏开始** → 进城镇；
3. 城镇里会轮播"请稍后…/公告"等提示框，点右上角 ✕ 逐个关掉。

### 3.4 存档与配置位置

| 内容 | 位置 |
| --- | --- |
| 角色 / 账号 / 经济存档（服务端侧） | `state/<版本>/store/` |
| 种子存档 | `state/<版本>/seed-store/` |
| 服务端日志 | `state/<版本>/logs/` |
| 客户端配置 | `<prefix>/drive_c/users/<user>/AppData/LocalLow/DNF/DNF.cfg` |
| 客户端自报日志 | 同目录 `DNF.trc`（混淆，见 §5） |

## 4. Steam Deck

口径与桌面一致：一个 `DNF_HOME`（版本目录）+ 一个 prefix 根目录。

### 4.1 摆放

在 Deck 桌面模式按[第 1 节](#1-铺包首次-clone-之后)铺包，并按[前置条件](prerequisites.md)装 GE-Proton。下文以仓库放在 `/home/deck/DNF70` 为例；若路径不同，Steam 属性中的路径也要改。

### 4.2 Steam 条目（非 Steam 游戏）

在桌面模式把 `/usr/bin/bash` 加为非 Steam 游戏，名称改为 **DNF70 单机**。在属性里设置：

- **目标**：`/usr/bin/bash`
- **启动位置**：`/home/deck/DNF70`
- **启动选项**（`PROTON` 换成实际安装目录）：

  ```text
  PROTON="/home/deck/.local/share/Steam/compatibilitytools.d/GE-Proton11-14" SERVER_WINE=proton %command% "/home/deck/DNF70/deck/start-dnf.sh" all
  ```

- **兼容性**：不要为这个条目强制选择 Steam Play 工具。目标是 Bash，脚本会自行调用指定的 Proton。

回游戏模式打开这一个条目即可。不用另加服务端条目，也不要把 `DNF70_v50.exe` 单独加进 Steam 当作这条路线的替代：它不会自动起服，并可能另建一个前缀，使字体和 GM 工具设置落到不同位置。高级调试或单独启动组件见[第 2 节](#2-一条命令启动)和[第 3 节](#3-手工步骤)。

### 4.3 游戏模式启动后的托盘菜单（必做一步）

Steam 游戏模式（gamescope 全屏）下启动客户端后，先会看到 §3.3 那个 Wine 桌面菜单，但它是按
1280×800 全屏渲染的，被放大成一整屏盖在主画面上，看不出是菜单。

处理：按 **Steam 键** → 在"切换窗口"里选中一次 **地下城与勇士** → 菜单消失，缩放恢复正常，
之后就能正常选角色、进城镇游玩。

这一步不做就停在启动画面（`LocalLow/DNF` 不创建、客户端单线程空等）。`Esc` 也能取消菜单，
但选中窗口更可靠：它同时把焦点和缩放都交回给游戏。

### 4.4 手柄

游戏只吃键盘（方向键移动、Z/X 攻击、快捷键放技能）。用 Steam Input 的"键盘 (WASD)"社区布局映射方向键与常用键；§3.3 的弹窗流程在桌面模式用鼠标/触屏点更省事。

### 4.5 DXVK

真实显示上试 DXVK：启动器用 `WINED3D=0`，Steam 条目删掉 `PROTON_USE_WINED3D`。
若复现 §7.1 的症状（启动后 10–35 s 自行退出、`steam-0.log` 出现 `XIO: fatal IO error`）再退回 WineD3D。
沙箱里那次 DXVK 失败由无 GLX 的 Xvfb 造成，真实显示上可能不需要退回（未实测，见 `docs/status.md`）。

### 4.6 可选：游戏模式的独立 GM 控制台

**推荐成品 EXE**：继续用原 Steam 条目启动 DNF，再按 [Deck GM Tool 指南](deck-gm-tool.md) 添加独立的 GM 条目。使用「仅保存路径」，不安装服务端补丁，不要求有源码或浏览器。

## 5. 观测点

`DNF.trc` 有混淆：跳过可选 UTF-8 BOM 后逐字节

```python
bytes(((b << 2 & 255 | b >> 6) ^ 0x76) for b in body)     # rotl8(b,2) ^ 0x76
```

工具：`python3 wine-lab/trc-decode.py <prefix>/…/DNF/DNF.trc [起始行]`

`DNF.trc` 开头还有一行客户端自报版本（v1.1 实测 `version - 6.0.77.0`），是比哈希更省事的"同一客户端"锚点。

健康启动的里程碑：

- 客户端侧（最早、也最脆弱的一段）：`getting MAC Address in SNMP - START` → `fail - 0…5:no device`
  → `getting MAC Address SNMP - END` → `getting MAC Address in Guid - START`
  → `success - 0:<12 位十六进制>` → `SYSTEM>> full screen …`（这一步崩的表现见 §7.4）
- 客户端侧：`[CHANNEL LIST]` → `CHANNELTEST::applyScriptData` → `CNEntranceChannel::saveNewChannelScript - 1` → `Resize Read Buffer` → `SEND REALIP CHECK` → `[2-> COMMAND PACKET] Packet : [541] …` 序号递增
- 入口服侧：`opcode 11→12`、`5→6`、`9→10`、`17→18`（v1.1 实测频道列表 `bytes=29174`；内容随版本变化，不要当判据）
- 频道服侧：`CONNECTION_ACCEPTED` → `SENT init opcode=1` → `LOGIN_ACCOUNT` → `ROSTER_SENT`

这些里程碑来自 Windows 成功启动与 Proton 运行的对照。仓库只保留脱敏摘要，不分发原始日志；分享自己的日志前请先删除凭据、账号标识和网卡地址。

## 6. 排错

### 首查三步

```bash
ss -lnt | grep -E '7002|17001'                                  # 服务端到底起来没
python3 wine-lab/trc-decode.py "<prefix>/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.trc" | tail -40
tail -n 40 state/<版本>/logs/channel.log state/<版本>/logs/entrance.log
```

### 症状对照

| 症状 | 首先怀疑 | 处理 |
| --- | --- | --- |
| 客户端十几秒后自己没了，无崩溃弹窗 | DXVK 交换链（§7.1） | `PROTON_USE_WINED3D=1` |
| 客户端起来后没有窗口、单线程空等，`LocalLow/DNF` 都没建 | Wine 托盘菜单没点掉（§3.3） | 在 Wine 窗口上点一下 |
| 客户端十几秒后退出并生成 `minidump.dmp`，`DNF.trc` 停在 `getting MAC Address in SNMP` 的 `fail - 0` | wine 的 SNMP 取 MAC 崩（§7.4） | 保持默认 `SNMP=0` |
| 服务端只有一个端口在听，入口服日志里有 `FileNotFoundError: … local-run/logs/steam-0.log` | 两个服务端抢同一个 `PROTON_LOG` 文件 | 已修（各自 `PROTON_LOG_DIR`）；旧版可用 `PROTON_LOG=0` |
| 停在"选择频道"，点了游戏开始没反应 | 频道服 stdin（§7.2）；或合成点击没按住 | 服务端 stdin 常开；点击加按住时间 |
| 一直 `SEND REALIP CHECK 1`，没有 `[CHANNEL LIST]` | 入口服没连上 / 频道脚本路径不对 | 核对 `--script-response` 的 `Z:\...` 路径与 `17001` |
| 卡在启动画面约 30 s | 客户端硬编码 `http://df.nexon.com/FRM/game/game_script_encrypt.php?from=C&success=1` 在等 DNS | 离线环境属正常等待；要快失败可把 WinINet 指向立刻拒绝的本地代理（`HKCU\...\Internet Settings`：`ProxyEnable=1`、`ProxyServer=127.0.0.1:9`） |
| 大量 `CNImagePackEx::preLoad - open_file failed sprite/interface/*.img` | Windows 上同样出现 | 正常噪声，忽略 |
| `err:acl:failed_to_set_security get_nt_error 1307` 刷屏 | 与卡死无关 | 可 `WINEDEBUG=-all:acl` 降噪 |
| 选角界面下排四个蓝色按钮只有底图没文字 | 回退字体的超宽字形触发客户端的布局溢出（§7.5） | 启动器默认会修前缀回退字体，不需手动处理 |
| 客户端只弹一个 `Run Error` 小窗：请点击安装目录下 `start\DNFchina.exe` 启动游戏 | 启动参数为空（v1.3 的 `launcher-config.json` 是空模板），或 v1.3 客户端补丁没装全 | 启动器已对空参数回落内置值；确认补丁 3 个文件都在（`docs/internals.md` 升级步骤） |
| 声音相关报错刷屏（`cannot find card '0'`） | 沙箱内无声卡 | 真实 PipeWire 环境未实测（`docs/status.md`） |
| 游戏内改过分辨率后，某些区域点不到 / 选不中 | 客户端按窗口尺寸铺 UI，非 800x600 的尺寸会把可点区域挤出画面（§7.6） | 退出游戏后把 `DNF.cfg` 改回 `SCREEN_MODE=3` + `800x600` |

## 7. 已知问题与证据

### 7.1 DXVK 在无 GLX 的 X 显示上会让客户端自行退出

gdb 附着抓到的退出栈：

```
exit () ← _XDefaultIOError ← _XIOError ← XFlush
        ← X11DRV_WindowPosChanged ← set_window_pixel_format
        ← win32u_vkCreateSwapchainKHR ← thunk32_vkCreateSwapchainKHR (DXVK)
```

配套日志 `XIO: fatal IO error 2 (No such file or directory) on X server`。表现：进程活着但 10–35 s 后 `exit_group(1)`，`DNF.trc` 精确停在 `[OPT]bufferTemp_.clear()`。
绕过：`PROTON_USE_WINED3D=1`。
**注意**：该现象在 `Xvfb -screen 0 1280x800x24 +glx=0` 下复现，不能区分"Xvfb 无 GLX"与"DXVK 本身不可用"。真实桌面与 Deck 上是否复现未知（`docs/status.md`）。

### 7.2 频道服 stdin 被 EOF，会话永不建立

`DNF70-Channel-FG.exe --interactive` 以 `</dev/null` 启动时：客户端 connect 进了内核 accept 队列、首包（82 B）也被读走，但 .NET 侧没有 `CONNECTION_ACCEPTED`、不发 `init opcode=1`，频道服只是在 Wine 的 20 ms 空轮询里转。客户端停在"选择频道"，`DNF.trc` 只有 `SEND REALIP CHECK 1` 在刷（Windows 成功侧这条也是持续心跳，共 3450 条，所以它不是错误信号）。

绕过：`tail -f /dev/null | wine … --interactive` 把 stdin 挂住不 EOF。入口服不受影响。
这是上游实现细节，可能在其它上游版本消失。

### 7.3 合成点击需要按住时间与窗口管理器

XTest 的按下/抬起若在同一批事件里发出，DNF 的 UI 收不到（鼠标会动、按钮会高亮，但点了没反应）；留约 150 ms 真实按住时间就通。另外需要一个窗口管理器给焦点（沙箱里用 Openbox）。

另：XWayland 不收 XTEST 合成点击（`XTestFakeMotionEvent` 不动光标），GNOME/Wayland 下 `XGetImage`/x11grab 对 root window 被拒（`BadAccess`）。所以自动点击与录屏都要打进自己的 Xvfb。

### 7.4 wine 的 SNMP 取 MAC 会让客户端空指针崩（Steam Deck 实测）

客户端启动时用 SNMP 枚举网卡取 MAC。Wine 的 `inetmib1.dll`（79 KB，`dlls/inetmib1/main.c`
自实现，走 iphlpapi 拿网卡表）在"第 0 行无 MAC、还要继续查下一行"时，会把一个小整数交给客户端，
而客户端把它当**字符串指针**用：

```
DNF.trc   getting MAC Address in SNMP - START / fail - 0:no device   ← 之后崩溃
崩溃点    DNF70_v50.exe+0x97d556   movzx edx, BYTE PTR [esi+ebx]   esi=0x2（调用者传进来的"指针"）
调用链    +0x97d8d1 ← +0x67a3bd，栈上还有 inetmib1.dll+0x14f0、snmpapi.dll+0x2260
```

绕过：`WINEDLLOVERRIDES="inetmib1=d;snmpapi=d"`（启动器默认的 `SNMP=0` 就是它）。禁用后客户端
正常走兜底路径，用 GUID / 真实网卡 MAC：

```
fail - 0:no device … fail - 5:no device
getting MAC Address SNMP - END
getting MAC Address in Guid - START
success - 0:<已隐去网卡地址> len == 12
SYSTEM>> full screen = false
```

证据与复现记录见 `docs/notes/research-log.md`（Steam Deck 小节）与 `docs/status.md` 的配置矩阵。
已知不受影响的环境变量：`PROTON_NO_NTSYNC=1`、`WINED3D=0`（DXVK）、Steam Runtime 4 容器、
`bwrap --unshare-net`（只有 `lo`）、给 `lo`/`dummy0` 设 MAC、`explorer.exe=d` —— 都照崩。

### 7.5 选角界面四个蓝色按钮没有文字

v1.1 客户端为 12 px 字体扫描整个 Unicode BMP，用最大字宽定字形图集的格子。在复现环境里，
Wine 的 `GetCharABCWidthsW` 对 `U+FDFD` 返回 `abcB=65`，把游戏使用的高度推到 37 px。
四个按钮只有 23 px 高；游戏用无符号右移算居中偏移，把 `23 - 37` 变成了一个巨大的正数，文字被排到屏幕外。
Windows 原生 D3D9 抓帧有四个按钮的文字和阴影四边形，Proton 同一行只有底图和光效。

同一个 Win32 小程序在两边都确认宋体不直接包含这个字符；Windows 10 的回退字宽为 16–17 px，
GE-Proton 11-14 默认是 65 px，仅用 `FONTCONFIG_FILE` 过滤宿主字体不变。差异来自 Proton 前缀
的 `micross.ttf`（Microsoft Sans Serif 回退），不是宋体。那颗字形 bbox 是 7130×944 单位，
而 GDI 的 `ABC_B` 取的就是包围盒宽度。换成自有 Windows 的同名字体，或只把那颗字形改窄，
同一 Proton 下的度量都降到 4 px 上下，**未修改的 v1.1 客户端**恢复四个按钮文字。

**默认做法：启动器自动处理，不需要手动步骤。** `deck/start-dnf.sh` 在起客户端前调用
`tools/prefix-fallback-glyph.py ensure`：前缀里的 `micross.ttf` 还是 Proton 默认软链时，就从
**Proton 安装目录自带的那份**派生出修复版写进前缀（只改那一颗字形，长度不变，不动 loca 偏移），
并把原软链备份到 `$COMPAT/micross.proton-link`；已经改过就跳过。用 `FONT_FIX=0` 可以关掉。

它不需要 Windows 字体、不联网、不改 Proton 安装目录和客户端文件。手动查看或干预：

```bash
export COMPAT=/你的/兼容目录            # 非默认位置才需要
python3 tools/prefix-fallback-glyph.py --compat "$COMPAT" status    # 看现在是软链还是已应用
python3 tools/prefix-fallback-glyph.py --compat "$COMPAT" restore   # 回退成 Proton 默认软链
```

想用自己 Windows 的 `C:\Windows\Fonts\micross.ttf` 派生（而不是 Proton 自带那份）时加
`--from /路径/micross.ttf`。重建前缀或换 Proton 版本后软链会回来，下次启动会自动再应用一次。

**备选：本地客户端修补。** 只跳过 12 px 尺寸扫描中的这个超大值，不改字体文件或其它字号。工具核对 v1.1 原 EXE 的
SHA-256，只写入一个不存在的新文件，不覆盖原包。以**自己的可写客户端副本**为目标，不要将输出写进 `versions/`：

```bash
copy=/无空格路径/客户端副本/地下城与勇士
python3 tools/patch-v11-button-labels.py \
  current/地下城与勇士/DNF70_v50.exe "$copy/DNF70_v50_ui.exe"
```

按 §3.3 手工启动，客户端工作目录选该副本，将命令里的 `DNF70_v50.exe` 换为 `DNF70_v50_ui.exe`；
停用时改回原 EXE。不要把生成的二进制提交进仓库。默认启动器不使用补丁，适用与验证范围见 `docs/status.md`。

### 7.6 游戏内改分辨率后，部分 UI 点不到 / 选不中（改回去的办法）

**现象**：在游戏内把分辨率改成 1280x960（或其它非 800x600 的窗口尺寸）后，界面某些区域无法选中、
点不动，甚至按钮位置错位。

**成因**：客户端只按自己的窗口尺寸铺 UI，`SCREEN_MODE` / `RESIZE_WIDTH/HEIGHT` 一旦不是
「窗口模式 + 800x600」，可点区域就会被挤出可见范围；而它同时**锁死自己的窗口几何**
（外部 `xdotool`、Windows 端的窗口分辨率工具都会被它改回去，见 §4 与 `docs/status.md`），
所以只能改它自己的配置。

**配置在哪**：

```
<prefix>/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.cfg
  CONFIG_COMMON_SCREEN_MODE=3     ← 3 = 窗口模式（正常）；误改后会变成 5 等值
  CONFIG_COMMON_RESIZE_WIDTH=800
  CONFIG_COMMON_RESIZE_HEIGHT=600
```

**改回去（游戏必须完全退出，否则退出时会把旧值写回）**：

```bash
pgrep -af DNF70_v50          # 确认没有残留进程

CFG=~/DNF70/state/compat/pfx/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.cfg
cp -a "$CFG" ~/DNF.cfg.bak-$(date +%Y%m%d-%H%M%S)
sed -i 's/CONFIG_COMMON_SCREEN_MODE=.*/CONFIG_COMMON_SCREEN_MODE=3/;
        s/CONFIG_COMMON_RESIZE_WIDTH=.*/CONFIG_COMMON_RESIZE_WIDTH=800/;
        s/CONFIG_COMMON_RESIZE_HEIGHT=.*/CONFIG_COMMON_RESIZE_HEIGHT=600/' "$CFG"
```

如果是自己在游戏里改坏了设置，可重启原版本验证。曾在 Deck 的 FG652 上用这个办法恢复选角和进房；但如果是**点进频道时自动改回 1280×960**，单改配置只会恢复到频道页，见[§7.9](#deck-character-resolution)回退方案。

**点不到 UI 时的键盘退路**：`Esc` 开/关菜单、方向键选条目、`Z` 确认、`X` 取消 —— 走
设置 → 画面 → 分辨率改回 800x600。

**彻底重置**：实在改不动就删配置，下次启动重建默认值（只丢按键/画面设置，服务端存档不受影响）：

```bash
rm -f <prefix>/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.cfg
```

**Deck 排查时先保持 800×600 窗口模式**。1280×960 也是 4:3；这里的问题不是宽高比本身，不要靠改宽高比或强拉窗口来修。

### 7.7 可选：用原版 Windows 宋体改善小字

不用换 Proton，也不用安装 Protontricks。Fedora 沙箱（v1.3-fg652、GE-Proton 11-14、800×600 / 96 DPI）中，Windows 宋体 `simsun.ttc` 5.23 比 Proton 附带的同名替代字体更容易辨认：选角右上角提示及「秋叶刀」的装备词条都实测有改善。单独关闭 Wine 字体平滑对该选角提示没有像素差异。

**Deck 试用：** 从自己合法使用的 Windows 的 `C:\Windows\Fonts\simsun.ttc` 复制文件到 Deck（仓库不提供字体）。确保 DNF、GM 工具和服务端都已退出；只对 DNF 专用前缀执行：

```bash
cd ~/DNF70
python3 tools/prefix-native-simsun.py apply ~/Downloads/simsun.ttc  # 按实际路径替换
python3 tools/prefix-native-simsun.py status
```

若游戏启动项另设了 `COMPAT`，给上述命令在 `apply` 或 `status` 前加 `--compat "/实际/COMPAT"`，它指向 `pfx` 的上一级，不是 Steam 的游戏 APPID。仍用原游戏条目启动，保留默认的 `FONT_FIX=1` 和原来的 Deck 缩放设置。

这不会改游戏文件或存档，只在前缀内换一份字体并保存 Proton 的原软链。两项修复可并用：沙箱组合实测四个蓝按钮文字正常，秋叶刀的价格和品质也在框内。

**Deck 实机（v1.3-fg652 / GE-Proton 11-12 / 800×600 窗口）**：用版本号 5.23 的 `simsun.ttc`
（`fc-scan` 里 `fontversion=342753`）执行 `apply` 后，选角右上角的频道提示从「笔画发虚、字挤在一起」
变成笔画清楚，城镇里聊天与 UI 小字同样清楚，四个蓝按钮文字仍正常。用 `status` 可确认当前是
「已启用 Windows 宋体」而不是 Proton 软链。字体度量仍会改变换行或字距，战斗、称号、特殊装备等页面
尚未逐个对照。若效果不理想，退出游戏和工具后执行：

```bash
python3 tools/prefix-native-simsun.py restore  # 自定义前缀同样先加 --compat
```

这只撤回宋体，不撤回 §7.5 的蓝按钮修复。重建前缀后需重新执行 `apply`；如果工具报告发现手动装过的字体或备份不匹配，不要强行覆盖。

### 7.8 主窗口黑屏（有声音、聊天窗正常）——`DNF.cfg` 里的窗口位置造成的

**现象**：点了游戏窗口右上角（或拖动/最大化窗口、改过分辨率）之后，主游戏窗口变成纯黑，
但**声音正常、聊天窗口照常渲染**；重启游戏依然黑屏。

**判定**：这不是崩溃，也不是渲染器问题 —— 证据是同一时刻

- `DNF.trc` 一路推进到 `Resize Read Buffer: 1920000`（选频道阶段），没有异常
- 独立聊天窗 `DNF_WND_CHAT` 渲染完全正常（说明 WineD3D/GPU 没坏）
- 换一个**全新前缀**跑同一套客户端，画面完全正常（说明不是 GPU、不是 Proton、不是包）

**成因**：客户端把窗口位置持久化在 `DNF.cfg` 里：

```
<prefix>/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.cfg
  CONFIG_COMMON_WINPOS_X=0
  CONFIG_COMMON_WINPOS_Y=1      ← 就是这类残留值，让客户端按偏移去画 → 主窗口全黑
```

实测：从 `DNF.cfg` 里**只删掉这两行、保留其余全部设置**（按键、频道记忆、聊天过滤等），
窗口位置回到 `(0,0)`，渲染立刻恢复。

**修法（游戏必须先完全退出）**：

```bash
pgrep -af DNF70_v50            # 确认没有进程

CFG=~/DNF70/state/compat/pfx/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.cfg
cp -a "$CFG" ~/DNF.cfg.bak-$(date +%Y%m%d-%H%M%S)
sed -i '/^CONFIG_COMMON_WINPOS_[XY]=/d' "$CFG"     # 只删窗口位置两行

# 再从原入口启动；若进频道时重新变成 1280×960，按 §7.9 排查。
```

删完不用手动补：客户端下次启动会按 `(0,0)` 正常出画并重建配置。

**彻底重置**（连按键/画面设置一起丢，服务端存档不受影响）：

```bash
rm -f <prefix>/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.cfg
```

<a id="deck-character-resolution"></a>

### 7.9 Deck：点频道后自动切到 1280×960，黑屏或选角点不到

**怎么区分：** 频道页以 800×600 显示且可点；确认频道后主窗口变黑但仍有声音。切回「地下城与勇士」窗口有时能恢复画面，但不保证开始按钮可点。若 `DNF.cfg` 同时从 `SCREEN_MODE=3`、800×600 变为 `SCREEN_MODE=5`、1280×960，就是本节排查的切换。它与启动时 Wine 菜单挡住游戏（§3.3）、持久化窗口坐标异常（§7.8）不是同一个问题。

**2026-12-04 实机对照（Steam Deck 桌面模式，GE-Proton 11-12，WineD3D）：**

| 版本 | 同样先恢复 800×600，再点频道 |
| --- | --- |
| `v1.3-fg652` | 确认频道后，客户端重新写入 1280×960 并黑屏。频道服已有 `ROSTER_SENT`（发出角色列表），不是没连上服务端。 |
| `v1.1` | 选角仍为 800×600；能点「游戏开始」并进城。12 月 1 日晚的本机启动日志也在这个版本目录。 |

新版 `v1.3-solo-20261202` 在后续[独立前缀复测](notes/v1.3-solo-20261202.md#steam-deck-桌面模式复测2026-12-04)中也发生类似的尺寸切换；这不证明两版的内部原因相同。FG652 以前在 Deck 上成功过，不能外推为所有机器都失败。Steam 游戏模式未按这次的回退配置复测。

**本机可用回退：** 停掉游戏和服务端，备份配置，按 [§7.6](#76-游戏内改分辨率后部分-ui-点不到--选不中改回去的办法) 恢复 800×600；若留有 `WINPOS_X/Y`，也可按 §7.8 去掉。然后显式启动已铺好的 v1.1，不用回退 Git，也**不要**拿 FG652 客户端连 v1.1 服务端，或把两版的存档混用：

```bash
cd ~/DNF70
DNF_HOME="$PWD/versions/v1.1" \
PROTON="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12-x86_64" \
SERVER_WINE=proton WINED3D=1 bash deck/start-dnf.sh all
```

这台机器的 `Dungeon & Fighter` 条目通过本地 `run-dnf.sh` 固定使用 v1.1。仓库的 `current` 仍指向 FG652；直接跑没有设 `DNF_HOME` 的启动器（包括本机的直启测试条目）不会自动回退。默认 `state/compat` **跨版本共享**，试验新版时请显式用不同的 `COMPAT` 目录，避免再次改坏日常版本的画面配置。日志请到实际启动的 `state/<版本>/logs/` 查。

**已试过但不能当作修复的办法（部分记录来自 solo）：**

| 做法 | 结果 |
| --- | --- |
| 把 `DNF.cfg` 改回 `SCREEN_MODE=3` + 800x600 | 每次进选角又被覆盖成 5/1280x960 |
| `chmod 444` 让配置只读 | 客户端只出一个 1x1 窗口 |
| `xdotool windowsize` 改窗口 | 客户端锁自己的窗口几何，没反应 |
| `xrandr` 把 X 切到 800x600 | XWayland 直接 `BadMatch` |
| Wine 虚拟桌面 `800x600` | 超出部分被裁掉，不缩放 |

**solo 在这台 Deck 上验证通过的绕法：** 按[新版指南](notes/v1.3-solo-20261202.md)铺包后，退出 v1.1，在 KDE 桌面模式运行 `./deck/start-dnf-solo.sh`。它用 **1280×960 的 Wine 虚拟桌面**容纳完整选角画面，再由外层 Gamescope 缩到 **960×720**，保留 4:3、完整显示且可点击。仅用 `GAMESCOPE=1`（没有 Wine 虚拟桌面）仍出现黑屏；单用 Wine 原生 Wayland 又裁掉底部。这个组合没有阻止游戏改写分辨率；在 FG652 和 Steam 游戏模式下均未验证。

## 8. 沙箱（复现与调试）

沙箱用于把启动过程隔离成可重复实验：独立网络命名空间 + 私有 Xvfb + 只 bind 需要的目录。
它是**验证手段，不是运行方式**；沙箱内的结论只说明沙箱内行为（例如 §7.1 的 GLX 前提）。
依赖见 `docs/prerequisites.md`。

`wine-lab/proton-sandbox.sh` 会把 `current` 与对应的 `state/<版本>` 绑定进沙箱，**隔离不等于不写存档**。需要复现实验时请用独立副本和测试存档，不要在正常游戏正在运行时启动同一份状态。

入口与探针的分工见[内部结构](internals.md#沙箱与实验室脚本)，具体环境、运行参数和证据见[历史研究记录](notes/research-log.md)。坐标与时序仅适用于当时的虚拟屏幕，不是 Deck 操作步骤。

## 9. 备份与清理

**先停游戏、GM 工具和服务端**，避免备份一半时存档仍在写。角色、账号和进度都在 `state/<版本>/store/`；`state/compat/pfx` 是客户端环境，不是存档。

### 备份角色存档

在仓库根目录运行，把 `ver` 改成你实际使用的版本（如果设置了 `DNF_HOME`，以它为准）：

```bash
ver=v1.1  # 或 v1.3-fg652
backup="$HOME/dnf-save-${ver}-$(date +%Y%m%d-%H%M%S).tar.gz"
tar --exclude='*.lock' -czf "$backup" "state/$ver/store" && tar -tzf "$backup"
```

需要保留客户端按键和显示设置时，另存 [DNF.cfg](#34-存档与配置位置)。若给前缀换过字体，也保留自己的字体原文件。

### 恢复、重置和换前缀

- **恢复备份：** 先解包到临时空目录，确认里面的版本和存档文件正确。将现有 `state/<版本>/store/` 改名保存，再把备份的整份 `store/` 放回原位。不要往正在使用的存档目录直接解包或混合两份存档。
- **从头开始：** 同样把旧 `store/` 改名留档；有对应版本的种子存档时，复制 `seed-store/` 为新的 `store/`。没有种子存档时，先按上游说明准备，别用其它版本的种子顶替。
- **只排查客户端配置：** 若改分辨率后 UI 点不到，先按 [§7.6](#76-游戏内改分辨率后部分-ui-点不到--选不中改回去的办法)只恢复显示设置。若确需重建前缀，先把整个 `state/compat/` 改名留档（自定义 `COMPAT` 则处理那个目录），然后正常启动。重建会重置前缀中的配置和自装字体，不会删除服务端存档。

换版本而非恢复同版本存档，见[更新包安装与回退](notes/update-pack-1.2.md)。
