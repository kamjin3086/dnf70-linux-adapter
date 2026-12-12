# Steam Deck：使用成品 GM Tool

推荐使用成品 **`70CN-GM-Tool-v1.2.0-修复版.zip`** 里的 `70CN-GM-Desktop.exe`。它是独立 Windows 窗口，不需要浏览器、WebView2、Linux .NET SDK 或源码。**GM Tool 1.2.0 和游戏更新包 1.2 是两回事。** 仓库不分发这份 ZIP，请从可信来源自行获取。

## 1. 解压成品

在 Deck 桌面模式用 Ark 将完整 ZIP 解压到 `~/DNF70/gm-tool/`，确认入口在：

```text
/home/deck/DNF70/gm-tool/usable-tool/70CN-GM-Desktop.exe
```

同目录的 `data/`、`Mod/` 等一起保留，不要只复制 EXE。如果解压工具把反斜杠当成文件名的一部分，可用 `unzip` 解到一个空目录；这份 ZIP 在 Info-ZIP 上可能提示 `uses backslashes as path separators`，以实际目录结构为准。工具放在游戏版本目录之外，**不要把 `server-patch/` 里的文件复制进游戏目录**。

## 2. 添加独立 Steam 条目

在桌面模式添加一个非 Steam 游戏，命名 **DNF GM 控制台**：

- **目标**：`/usr/bin/bash`
- **启动位置**：`/home/deck/DNF70`（按实际路径替换）
- **启动选项**：把下例的 Proton 目录改成 **DNF 条目当前使用的同一份 Proton**。请填完整目录名，不用 `*`。

  ```text
  PROTON="/home/deck/.local/share/Steam/compatibilitytools.d/GE-Proton11-14" %command% "/home/deck/DNF70/deck/gm-desktop.sh"
  ```

- **兼容性**：这个条目的目标是 Bash，**不要勾选「强制使用特定的 Steam Play 兼容性工具」**。脚本会自己用 Proton 打开 EXE，复用 DNF 已经初始化的前缀，不让 Steam 为 GM 条目另开前缀。

默认使用仓库的 `current` 和 `state/compat`，不会继承另一条 Steam 启动脚本里的版本覆盖。**GM 的版本必须和正在跑的游戏一致**：玩 v1.1 时在 GM 条目加 `DNF_HOME="/home/deck/DNF70/versions/v1.1"`，并把工具「设置」里的根目录改成 `Z:\home\deck\DNF70\versions\v1.1`；玩 solo 时换成 `versions/v1.3-solo-20261202`。版本对不上时工具读到的是另一份 `store/`，状态看着正常但数据不是这一局。若 DNF 条目设了 `DNF_HOME` 或 `COMPAT`，请把**相同的值**加在 GM 条目中 `%command%` 之前；若工具解压在别处，再加 `GM_EXE="/实际路径/70CN-GM-Desktop.exe"`。确保 DNF 使用 Proton 自带的 Wine 跑服务端（如显式设置，游戏条目用 `SERVER_WINE=proton`，不要用独立的系统 Wine 前缀）。

## 3. 第一次打开

1. 回游戏模式，**先用原 DNF 条目启动游戏**，等频道服和入口服就绪。首次验证建议用 v1.1。
2. 再从库里打开 **DNF GM 控制台**。首次设置填游戏整合包根目录，不是 EXE 路径、存档路径或工具目录。例如：

   ```text
   Z:\home\deck\DNF70\versions\v1.1
   ```

   实际路径看脚本的 `launch.log`。如果切换了 `current` 或 `DNF_HOME`，也要在工具的「设置」里核对已保存的根目录。
3. **点「仅保存路径」**，不要点「开始安装并使用」。后者会尝试停服并覆盖服务端。也不要用工具内的「启动游戏」「启动服务端」和端口清理功能；仍由原 DNF 条目管理。
4. 先确认界面显示「GM 通道就绪」「存档已连接」，角色和余额正确。备份后再用少量金币或点券做第一次写入测试。若回执写着「下次进入城镇生效」，按提示重新进入城镇确认，不要重复点发放。
5. 用 **Steam 键**在 DNF 和 GM 窗口间切换。用完关 GM 窗口即可，不用关闭 DNF。若手柄不好点，为 GM 条目单独配触控板鼠标或用触屏。

## 窗口比屏幕大、有些地方点不到

成品窗口是**固定 1440×1040**（`WM_NORMAL_HINTS` 里 min = max）。Deck 内屏只有 1280×800 时，Wine 把它居中到
`(-80,-120)`：左侧 80 px、上方 120 px 连同右下角 160/240 px 全在屏外，于是工具栏、左侧导航和右下按钮都点不到。

`deck/gm-desktop.sh` 现在启动后等窗口出现，把它**按屏幕尺寸重设并挪到 (0,0)**。实测 WPF 接受这个尺寸，
并把自身 min/max 改成 `1280×800`，位置也留在左上角。这样整窗都在屏内，且是原生像素（不做缩放，字不糊）。

- 关掉自动调整：`GM_FIT=0`（自己拖窗口，仍会缺边角）。
- 需要 `xdotool`；没装时脚本会在日志里提示，窗口保持 1440×1040。
- 屏幕尺寸取自 `xrandr --current` 里的 `current W x H`；**不要**用模式列表里带 `*` 的那行——Deck 的
  gamescope Xwayland 会报成 `800x1280`（`right` 旋转），照它算会把窗口压成一小块。
- 启动日志里应有一行 `窗口 0x… -> 1280x800 @ (0,0)`。
- **2026-12-12 实机确认：** Steam 游戏模式、1280×800，调整后整窗可见，原先点不到的工具栏和右下按钮都能点。
- **不要再套 Gamescope。** 试过用 `gamescope -w 1440 -h 1040 -W 1280 -H 800 -S fit` 包一层，WPF 窗口在
  嵌套 Wayland 里被 unmap，Wine 报 `X Error: BadWindow (X_UnmapWindow)`、gamescope 报
  `xwm: waylandres but no win`，工具直接退出——这条路上工具打不开。

## 排查与验证范围

- 窗口没开或启动瞬退：看 `~/.local/state/dnf-gm-desktop/launch.log` 和同目录的 `steam-0.log`（设置了 `XDG_STATE_HOME` 时以它为准）。先核对工具路径、两个服务端口以及两条 Steam 条目的 Proton / `COMPAT` 是否一致。
- 若工具提示装补丁、未找到 GM 通道、角色不对或界面显示不全，先停止写入，别点安装。可回桌面模式试窗口，并核对工具配置的游戏目录与前缀。
- Fedora 隔离环境已验证新脚本能用 GE-Proton 11-14 的 `runinprefix` 打开成品并连上原版 v1.1 服务端。成品在副本存档上实测金币 `0 → 137`、点券 `10,000 → 10,023`，没有换服务端文件。
- **Deck 桌面模式实机**（v1.3-fg652、GE-Proton 11-12、1280×800）：成品解压到
  `~/DNF70/gm-tool/usable-tool/`，首次设置填 `Z:\home\deck\DNF70\repo\versions\v1.3-fg652`
  后点「仅保存路径」，五项状态全绿（GM 通道就绪 / 频道服 7002 / 入口服 17001 / 角色在线 / 存档已连接），
  能读到 Lv4 角色与金币、点券余额，未装服务端补丁。Steam 非 Steam 条目用
  `Exe=/usr/bin/bash`、`StartDir=/home/deck/DNF70/repo`、
  `LaunchOptions=PROTON="…/GE-Proton11-12-x86_64" %command% "…/deck/gm-desktop.sh"`，
  用 `steam -applaunch <appid>` 实测可直接拉起窗口。
- **仍待验证：** Deck **游戏模式**（gamescope 全屏）下的布局与窗口切换、手柄操作。窗口尺寸问题的处理方式见上一节：套一层 Gamescope 后逻辑窗口是 1440×1040、`(0,0)`，整窗可见；实际点击手感待实机确认。
