# AGENTS.md — 给 AI agent 的速用说明

本仓库让单机 DNF70 在 Linux / Proton（含 Steam Deck）上跑起来。仓库里只有适配层：启动脚本、沙箱、文档、上游文件哈希基准、进度存档。**客户端与服务端不在仓库里**，需要人从可信来源获取（`docs/prerequisites.md`）。

## 从零跑起来（按顺序执行）

```bash
cd "$(git rev-parse --show-toplevel)"

# 0) 前置检查：上游文件与 Proton 到位（缺任一项就先补，见 docs/prerequisites.md）
ls versions/v1.1/地下城与勇士/DNF70_v50.exe versions/v1.1/Server-70s3a3/build/stable/DNF70-Channel-FG.exe
ls -d ~/.local/share/Steam/compatibilitytools.d/GE-Proton* ~/.steam/debian-installation/compatibilitytools.d/GE-Proton* 2>/dev/null | head -1

# 1) 基准核对（在版本目录内跑，全 "成功" 才算同一版本）
(cd versions/v1.1 && sha256sum -c ../../manifest/v1.1.sha256)

# 2) 状态目录与软链接线（clone 后软链是断的，必须做）
mkdir -p state/v1.1/store state/v1.1/seed-store state/v1.1/logs
ln -sfn ../../../state/v1.1/store      versions/v1.1/local-run/DNF70-batch-test-FG
ln -sfn ../../../state/v1.1/seed-store versions/v1.1/local-run/seed-store
ln -sfn ../../../state/v1.1/logs       versions/v1.1/local-run/logs
ln -sfn versions/v1.1 current

# 3) 起服务端（常驻；stdin 由脚本处理）并确认端口
bash deck/start-dnf.sh servers &
until ss -H -lnt 'sport = :17001' | grep -q .; do sleep 1; done
ss -lnt | grep -E '7002|17001'          # 两个都在才算就绪

# 4) 起客户端（阻塞到游戏退出；退出后自动收掉服务端）
bash deck/start-dnf.sh client
```

一条命令版（服务端 + 客户端一起，客户端退出即清理）：

```bash
PROTON=~/.local/share/Steam/compatibilitytools.d/GE-Proton11-14 bash deck/start-dnf.sh all
```

启动器其它入口：`bash deck/start-dnf.sh help`。环境变量 `DNF_HOME` `COMPAT` `PROTON` `WINED3D` `SERVER_WINE` `FONT_FIX` `ARGS` 见 `docs/proton-linux.md` §2。

## 必须成立的约束（改坏任何一个就跑不通）

- 客户端目录名固定 `地下城与勇士`，整条路径不能有**空格**。
- 版本目录只读；运行期写入全部落在 `state/<版本>/`，接线是 `versions/<版本>/local-run/` 里的三条软链。不要反过来把存档写回版本目录。
- 前缀是 32 位路线：启动器已 `export WINEARCH=wow64`，手工起 Proton 时也要设。
- 渲染默认 `PROTON_USE_WINED3D=1`（WineD3D）。DXVK 在真实显示上未验证，不要默认切。
- 客户端起来约 10–15 秒时要点一下屏幕（关掉 Wine 的 `Shell_TrayWnd` 桌面菜单），否则永远停在启动
  （详见 `docs/proton-linux.md` §3.3）。Steam 游戏模式下这个菜单会铺满整屏：按 Steam 键、在切换窗口里
  选中一次"地下城与勇士"即可（§4.3）。
- 客户端默认 `SNMP=0`（禁用 wine 的 `inetmib1`/`snmpapi`）：不禁用的话客户端会在取 MAC 时空指针崩，
  崩点 `DNF70_v50.exe+0x97d556`（§7.4）。别为了"少一个 override"把它打开。
- 频道服 `DNF70-Channel-FG.exe --interactive` 的 stdin 不能是 `/dev/null`，必须 `tail -f /dev/null | wine …`（否则客户端永远停在"选择频道"）。启动器已处理。
- 组件只监听 `127.0.0.1`：频道服 `7002`、入口服 `17001`，客户端连入口服。不需要 root、不需要动防火墙。
- 客户端参数（`launcher-config.json` 缺失时用启动器内置值）：
  `99?127.0.0.1?17001?1?1?01?1?0?0?0?0?1?9n2b1c8r3w8y?0?0?19847`
- 上游登录器（WebView2）不在本路线上，不要为它装依赖。

## 怎么判断成功

```bash
ss -lnt | grep -E '7002|17001'
python3 wine-lab/trc-decode.py state/compat/pfx/drive_c/users/steamuser/AppData/LocalLow/DNF/DNF.trc | tail -40
tail -n 40 state/v1.1/logs/channel.log state/v1.1/logs/entrance.log
```

健康信号（缺哪一段就查哪一段，细节在 `docs/proton-linux.md` §5–§6）：

- 客户端 trace：`[CHANNEL LIST]` → `CHANNELTEST::applyScriptData` → `Resize Read Buffer` → `SEND REALIP CHECK` → `[2-> COMMAND PACKET] Packet : [541]` 序号递增
- 入口服：`opcode 11→12`、`5→6`、`9→10`、`17→18`
- 频道服：`CONNECTION_ACCEPTED` → `SENT init opcode=1` → `LOGIN_ACCOUNT` → `ROSTER_SENT`
- 落盘：`state/v1.1/store/` 出现 `economy-*.xml`、`progression-*.xml` 等
- Windows 成功侧脱敏里程碑：`docs/proton-linux.md` §5。不要提交原始日志、GM 通道凭据、存档或种子。

首查顺序就是上面三条命令。最常见的三种失败：客户端十几秒自退出（切 WineD3D）；停在"选择频道"（频道服 stdin）；点击无反应（合成点击需要约 150 ms 按住时间 + 一个窗口管理器）。

## 不要做的事

- 不要把上游文件提交进仓库（`.gitignore` 已排除；加大文件会超 GitHub 单文件限制）。
- 不要跨版本共用 `store/`：上游只说明从 v1.2 迁移存档，v1.1 与 v1.3-fg652 各用各的。
- 不要在宿主 Wayland 桌面上做点击/录屏自动化（XWayland 不收 XTEST 合成点击，root 抓屏被拒）。自动化与录屏走沙箱 Xvfb。
- 沙箱（`wine-lab/`）是验证手段不是运行方式：它的结论只说明沙箱内行为（例如 DXVK 那条失败由无 GLX 的 Xvfb 造成）。
- 未验证项不要当已验证写进文档：城镇战斗输入、正常退出读档、真实 PipeWire、真实显示上的 DXVK、Deck 实机、v1.3-fg652。见 `docs/status.md`。

## 改东西时改哪里

- 启动行为 / 参数 / prefix：`deck/start-dnf.sh`（改完跑一次 `bash deck/start-dnf.sh servers` 自检）。
- 步骤、排错、Deck、沙箱：`docs/proton-linux.md`。前提只在 `docs/prerequisites.md`，状态只在 `docs/status.md`，结构只在 `docs/internals.md`；别在别处重复写。
- 换了上游包：重新生成基准 `bash tools/make-manifest.sh versions/<版本> manifest/<版本>.sha256`，并在 `docs/status.md` 更新验证状态。
- 存档相关操作前先备份（`docs/proton-linux.md` §9），沙箱会话可能正在写存档。

## 细节去哪查

`docs/prerequisites.md` 前提 · `docs/proton-linux.md` 操作与排错 · `docs/internals.md` 组件端口与版本管理 · `docs/status.md` 验证边界 · `docs/notes/research-log.md` 研究记录与 Windows 对照机。
