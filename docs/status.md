# 实测范围

这里区分 **Steam Deck 实机**、**Fedora 隔离沙箱**和**Windows 对照**。能进房间，不代表战斗、挂起恢复或所有补丁都已在实机验证。

## 已验证

| 项目 | 环境 | 实际看到的结果 |
| --- | --- | --- |
| v1.1 启动 | Steam Deck · GE-Proton 11-14 + WineD3D | Proton 自带 Wine 起服；选频道、选角、进城镇、方向键移动，服务端写盘。需要保留默认 `SNMP=0`，启动时若遇到 Wine 托盘菜单，按 Steam 键切回游戏窗口。 |
| v1.3-fg652 启动与旧档（较早实测） | Steam Deck · GE-Proton 11-14 + WineD3D | 曾选频道、选角、进房间并写盘。在副本上复制一份 v1.1 存档，三个角色可见，选中一名能进房间。见[更新包记录](notes/update-pack-1.2.md#steam-deck-实测)；后续复现见下。 |
| v1.1 / v1.3-fg652 服务端与客户端 | Fedora · GE-Proton 11-14 + WineD3D · 隔离沙箱 | 独立起服、不经原登录器；两端口就绪，客户端进城镇或房间，服务端记录角色列表并在外置存档目录写盘。v1.3 服务端和客户端 PVF 一致。 |
| 默认蓝按钮字形修复 | Fedora 隔离沙箱；另有 Windows 10 VM 对照 | 同一 v1.1 EXE，修正前缀回退字形后四个按钮恢复文字。不需要改客户端 EXE。见[机制与证据](proton-linux.md#75-选角界面四个蓝色按钮没有文字)。 |
| 可选 Windows 原版宋体 | Fedora 隔离沙箱 · v1.3-fg652 | 选角提示与「秋叶刀」词条小字更易辨认；配合默认字形修复时蓝按钮仍显示。见[应用与回退](proton-linux.md#77-可选用原版-windows-宋体改善小字)。 |
| 可选 Windows 原版宋体（Deck 实机） | Steam Deck · v1.3-fg652 · GE-Proton 11-12 · 800×600 窗口 | 用版本号 5.23 的 `simsun.ttc`（`fc-scan` 的 `fontversion` 342753）应用后，选角右上角频道提示与城镇聊天/UI 小字由发虚变得笔画清楚；四个蓝按钮文字仍正常。见[应用与回退](proton-linux.md#77-可选用原版-windows-宋体改善小字)。 |
| GM Tool 成品 EXE | Fedora 隔离沙箱 · 原版 v1.1 | 同一 Proton 前缀内选「仅保存路径」后连上服务端；副本角色金币从 0 到 137、账号点券从 10,000 到 10,023。未装服务端补丁。见 [Deck GM Tool 指南](deck-gm-tool.md)。 |
| GM Tool 成品 EXE（Deck 实机） | Steam Deck 桌面模式 · v1.3-fg652 · GE-Proton 11-12 · 1280×800 | 解压到 `~/DNF70/gm-tool/usable-tool/`，从 Steam 非 Steam 条目启动同一个前缀后：「GM 通道就绪 / 频道服 7002 / 入口服 17001 / 角色在线 / 存档已连接」五项全绿，读到 Lv4 角色与金币、点券余额。只点了「仅保存路径」，没装服务端补丁。 |

## Deck 选角分辨率：仍在排查

- 2026-12-04，Deck 桌面模式、GE-Proton 11-12 + WineD3D：FG652 在确认频道后重写为 1280×960 并黑屏；同机同 Proton 的 v1.1 保持 800×600，可选角并进城。见[对照与回退](proton-linux.md#deck-character-resolution)，不是所有 Deck 上的 FG652 都必然失败。
- `v1.3-solo-20261202`（`70S3A3 V1.3.zip`）：关键文件已校验。Fedora Proton 沙箱以 800×600 通过选频道、选角和进房。Deck 内屏上以 1280×960 Wine 虚拟桌面配合 Gamescope 缩放到 960×720，已验证桌面模式选角进城；同一路径按游戏模式参数（嵌套全屏 Gamescope + headless 服务端）在桌面会话内模拟也能选角进城。真实游戏模式会话、手柄映射和旧档迁移未验证。见[启动步骤和实测记录](notes/v1.3-solo-20261202.md)。

## 未验证

- **游戏体验：** 技能、攻击等战斗输入，正常退出后完整读档回归，Steam Input 手感，挂起恢复、真实 PipeWire 音频，以及 v1.3 的商店等扩展功能。solo 的真实 Steam 游戏模式会话（含 Steam 输入映射）也未验证。
- **渲染和字体：** Fedora 真实桌面上的 DXVK；Deck 上四个选角按钮的专项像素对照、可选宋体在战斗/称号等其他页面的换行与布局。沙箱 DXVK 的无 GLX 故障不能外推到实机。
- **GM：** 成品 EXE 在 Deck **游戏模式**（gamescope 全屏）的布局与窗口切换；桌面模式与 `v1.3-fg652` 已在实机验证。

仓库默认 `current` 指向 `v1.3-fg652`，需先铺装 v1.1 客户端底包和配套 FG652 更新包。测试过程、日志和早期失败尝试留在[研究记录](notes/research-log.md)，不要求安装用户逐项复现。
