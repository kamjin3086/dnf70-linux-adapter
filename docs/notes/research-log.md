# 研究记录（按时间）

从解包、Windows 对照机，到 Linux/Proton 下走到城镇的完整排除过程。仓库定位见 `../README.md`，
跑通步骤见 `../proton-linux.md`，已验证与未验证见 `../status.md`。

## 包与组装取舍

v1.1 不依赖外层另一个 `70服务端v1.1.rar` 来组装。`state/` 与 `versions/` 的分工见 `docs/internals.md`。额外的 ImagePacks2 压缩包内有一个同名、但内容不同的 `sprite_interface_newwindowui.NPK`；基线保留客户端内原来的文件，未覆盖。也未加画质、连发或 GM 工具。`70s3a3 v1.2-fg652.zip` 的包内说明标为 v1.3、登录器为 v3.3，放在 `staging/fg652/`，未混用；该升级说明只描述了从 v1.2 迁移旧存档，不保证支持 v1.1 存档。

Windows 参照机与本地介质见文末附录。

## Fedora Wine 试跑结果

- Wine 11.21 Staging、独立 WoW64 前缀、Bubblewrap（仅回环网络、不挂载个人目录）、Xvfb 和软件渲染。这轮 Wine 的游戏与前缀写入落在 `wine-lab/runtime/`，原包及镜像保留不变。Proton 对照见下节。
- Wine Mono 11.3.0 加入独立前缀后，v1.1 频道服和入口服分别监听 `127.0.0.1:7002`、`127.0.0.1:17001`，频道日志显示成功加载 `DNF70-Dproto.dll`。可以用 `timeout 45s bash wine-lab/sandbox.sh server` 重跑就绪检查。
- 登录器最初弹窗称找不到 WebView2。把微软官方离线安装包装入该前缀后，已找到 WebView2 运行时；登录器仍不显示可用界面，Wine 日志报 stack overflow。加 `--disable-gpu` 仍复现。
- 跳过登录器，直接使用 v1.1 配置中的客户端参数启动：`DNF70_v50.exe` 进程存活直到测试超时，但没有看到游戏界面，也没有连接入口服。Wine 虚拟桌面、中文 LANG、复制到前缀内 `C:\Games\DNF70` 的独立试验均未改善。未判定客户端卡住的根因。
- 日志：`wine-lab/logs/launcher-software.log`、`wine-lab/logs/game-cdrive.log`，以及 `wine-lab/runtime/game/local-run/logs/wine-{channel,entrance}.log`。`wine-lab/` 是诊断环境，不是可玩的发行包。

## Fedora Proton 对照试跑

- 在同一个断网沙箱里，保留通过 Wine 运行的双服务端，仅更换客户端运行器。Valve Proton `10.0-4b` 使用 llvmpipe，GE-Proton `11-14` 试了本机 AMD Radeon 8060S（RADV），各自使用独立前缀和 Xvfb。只挂载 Steam 的两份 `steamclient.so`，没有运行或接入登录中的 Steam 客户端。Proton 在项目中的副本上运行，未改 Steam 库。
- 两轮都看到 `DNF70_v50.exe` 进程启动并存活至 43 秒超时，但都未出现游戏界面，入口服也没有游戏连接记录。GE 的 DXVK 确实枚举到了 AMD GPU，但这是同次启动的 `xalia.exe` 日志；没有游戏自身的 DXVK 日志证明创建了渲染设备。没有测到角色选择、进城或存档。
- 复测：`timeout 75s bash wine-lab/proton-sandbox.sh valve software` 或 `timeout 75s bash wine-lab/proton-sandbox.sh ge gpu`。`gpu` 配置针对本机 `/dev/dri/renderD128`。结果在 `wine-lab/logs/proton-*.log` 和 `wine-lab/proton/{valve-software,ge-gpu}/`。这两轮是直接调用，Steam Linux Runtime 对照见下文，尚未测试 Steam Deck 实机游戏模式。

### 与实际 Windows 游戏进程对照

- Win10 离线客体内确认 v1.1 可进赛丽亚房间。以只读 PowerShell 查询确认：`DNF70_v50.exe` 和双服都是 v3.2 登录器的子进程，客户端参数和 `launcher-config.json` 相同。入口服使用 `Server-70s3a3/data/DNF70-channel-info-CG.etc`；与原测试的 `build/stable` 下同名文件 SHA-256 一致，复测脚本已对齐实际路径。
- `ge gpu relay` 定位到客户端同步调用 `SendMessageW`，向 `Shell_TrayWnd` 发送 `WM_COMMAND`（`0x19f`）。虚拟显示中 Wine Explorer 打开菜单，调用不返回；这解释了之前的启动超时。
- `ge gpu dismiss` 在私有 Xvfb 中点击菜单外部，确认同步调用收到回复，客户端继续创建窗口并加载更多组件，随后退出（Proton 返回 1），入口服仍无游戏连接。根因未定，不能据此归因于某个 DLL。未修改游戏文件、Windows 存档或 Steam 库。日志：`wine-lab/logs/proton-ge-dismiss.log` 与 `wine-lab/logs/proton-ge-dismiss-relay-trace.log`。

### 官方 Steam Linux Runtime 对照

- 项目级安装 `.agents/skills/windows-games-linux/`（上游 `j0ruge/skills` 提交 `7e623fe62fa09473a8d2ebfd49b75099fe2c2bcc`），采用其分层日志和 A/B 方法，未执行 Lutris 专用脚本。
- 根据 Proton 的 `toolmanifest.vdf` 配对运行时：GE-Proton 11-14 → Steam Runtime 4；Valve Proton 10.0-4b → Steam Runtime 3 (Sniper)。GE 在 Sniper 的 Python 3.9 下不能启动，不把这个错误归给 DNF。运行时使用 Steam 文件的项目内副本，套在仅回环的 Bubblewrap 环境中。
- 两套配对都复现：关闭任务栏菜单后 DNF 继续，生成自身的 `DNF70_v50_d3d9.log`，GE/DXVK 可创建 D3D9 交换链，但客户端进程在入口服收到游戏连接之前以 1 结束。`strace` 记录了该 PID 自己发出 `exit_group(1)`，早于 Proton 启动层返回，不是测试超时先杀进程。更换为 WineD3D 则活到测试超时，仍无游戏画面和入口服连接。Openbox 正常加载后的对照也没有改变 DXVK 的结论。录屏没捕获可读错误窗，当前没有证据指向具体模块。
- 复测：`timeout 82s bash wine-lab/proton-sandbox.sh ge gpu dismiss-steamrt-openbox`；其他模式：`dismiss-steamrt` 或（GE）`dismiss-steamrt-wined3d`。日志及录屏在 `wine-lab/proton/{ge,valve}-gpu-steamrt/`，各 GE 结果保存在 `wine-lab/proton/ge-gpu-steamrt/compare/`。将相同的启动材料用于真实游戏模式仍需实机验证。

## Fedora Windows 虚拟机对照试跑

1. 用微软官方 [Windows 11 x64 ISO](https://www.microsoft.com/software-download/windows11) 准备一个专用虚拟机。用 QEMU/KVM 或 GNOME Boxes，事先确认没有可复用的 Windows 虚拟机。先完成干净系统安装，确认 WebView2 可用，再做快照。
2. **启动来源包内的程序前**，关闭虚拟机网络、共享文件夹、共享剪贴板和 USB 转发。不要使用个人账号或把宿主机个人目录映射进去。用虚拟光驱挂载 `media/DNF70-v1.1.iso`；不需要用共享目录传文件。
3. 在 Windows 客体内，把光盘里的 `DNF70-单机包` **整个复制**到可写目录（例如 `C:\Games\DNF70-单机包`）。不要从只读光盘启动，也不要改客户端子目录名 `地下城与勇士`。
4. 用普通用户打开实际文件名为 `70S3A3单机登陆器 v3.2-双开.exe` 的登录器，只测单开：先启动服务端，等待频道 `7002` / 入口 `17001` 就绪，再启动客户端。配置里的客户端目标是 `DNF70_v50.exe`，连接地址为客体内的 `127.0.0.1`；不用映射或开放宿主机端口。
5. 首轮验收：离线进角色界面和城镇，正常退出客户端，再停止服务端；重新启动后检查存档。若有杀软告警、要求联网或异常提权，停止测试，不加白名单。如果只遇到白窗或黑屏，记录是登录器还是游戏窗口，分别排查 WebView2 和虚拟显卡；不要先换包或叠补丁。

## 备份和 Steam Deck

- 停止客户端和服务端之后，备份完整的 `local-run\DNF70-batch-test-FG` 目录。`seed-store` 是初始备份，不是当前游玩进度。需要保留设置时，另存 `launcher-config.json`。先在相同版本上恢复，不测试跨版本覆盖。
- 迁移时保留 v1.1 ISO、校验文件和存档备份，不必复制解包缓存或整个 Windows 镜像。先在 Fedora 上跑通，之后再验证 SteamOS：Steam Input 适合做键鼠到手柄的映射，但不解决运行兼容性。包里是 64 位登录器加 32 位 Windows 客户端和 .NET 服务端，登录器还依赖 WebView2；不能假设把 EXE 加到 Steam 就能跑。若验证 Proton，整套应使用同一个专用前缀，且前缀不是安全沙箱。

## 2026-11-28 定位收窄（客户端自报日志 + Windows 参照）

工具（都是只读，不改游戏文件）：

- `wine-lab/trc-decode.py <DNF.trc>`：客户端自报日志 `%LOCALAPPDATA%\..\LocalLow\DNF\DNF.trc` 是 UTF-8 BOM + `rotl8(b,2)^0x76` 混淆，解密后就是启动阶段逐步日志。比 `strace` 直接得多。
- 离线读取客体内文件：`sudo qemu-nbd -r -c /dev/nbd0 --image-opts driver=qcow2,file.driver=file,file.locking=off,file.filename=vm/win10.qcow2` + `sudo mount -o ro /dev/nbd0p2 /mnt/dnf-c`。只读挂载，运行中的客机和磁盘都不受影响。
- 沙箱新增模式（`wine-lab/proton-sandbox.sh ge gpu <mode>`）：`dismiss-steamrt-net`（+DNS/注册表修正与逐秒 `net.log` 连接监测）、`dismiss-steamrt-quiet`（无 strace、无 WINEDEBUG）、`dismiss-steamrt-relay`、`dismiss-steamrt-openbox-quiet`。`DUR`/`MAXWAIT` 控制观察窗口。
- 脚本已修掉一个假象：Proton 包装层会先于游戏进程返回，原来脚本此时销毁 Xvfb，游戏被我们自己的 teardown 打死（`XIO: fatal IO error` + 进程组 abort），曾被误读成"客户端自己 1 退出"。现在保持显示存活到 `DNF70_v50.exe` 真正消失。

已确认：

1. 硬编码外网检查：客户端调用 wininet `GET http://df.nexon.com/FRM/game/game_script_encrypt.php?from=C&success=1`。沙箱内无解析器时它向 `127.0.0.1:53` 重试约 29 秒。前缀内设置 `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings` 的 `ProxyEnable=1` / `ProxyServer=127.0.0.1:9` 后 25 ms 失败返回（离线 Windows 就是这个行为）。这不改变最终结果，但排除了"卡在 DNS"这条。
2. 退出不是超时，是固定代码点：加满跟踪 35 s 退出、全部关掉 13 s 退出，`DNF.trc` 结尾完全相同。期间无异常（Wine `+seh` 对游戏进程只记录到 2 次 `0x406d1388` OutputDebugString）、无错误弹窗、无 `err:`；Winsock 只有 1 次 `WSAStartup`，**从头到尾没有 socket/connect**，所以入口服 `17001` 收不到连接是"还没开始连"而不是连不上。客户端自带 BugTrap（`bdcap32.dll`/`bdvid32.dll`/`bugtrace.dll` + `dbghelp.dll`），真异常会被它吞掉，但本轮没有异常记录。
3. Windows 参照已拿到（在客体内操作）：`taskkill /im DNF70_v50.exe /f` 停掉城镇里的实例，再用 `Start-Process` 以 `launcher-config.json` 的参数单独启动，客体内约 50 s 走到"选择频道/角色选择"。这说明**登录器不是必需**，参数里 `19847` 是常量（`v1.3` 的 `local-run/one-click.ps1` 里同一个常量）。
4. 两侧日志逐行比对：Windows 与 Proton 在 `SYSTEM>>`、`_hHTTPConnection`、`하드웨어 사양 : 63`、18 条 `CNImagePackEx::preLoad - open_file failed sprite/interface/*.img`、`PC Enabled`、两条 `[OPT]bufferTemp_.clear()` 完全一致——这些 preload 失败是正常噪声。Windows 紧接着是：
   ```
   Error occured on loading TutorialInfo.etc
   ERROR! ScanType - TYPE mismatch. NONE:5142, token = '[sera shop]'
   ...
   Local IP : [127.0.0.1]
   [CHANNEL LIST] ...
   ```
   Proton 侧永远停在两条 `bufferTemp_.clear()`，**从不进入 `.etc` 脚本装载阶段**（`strace` 里也没有任何 `.etc` 打开尝试）。卡点就在这里这一段没有日志的空档里。
5. 退出前客户端已加载 `fmodex.dll`、`dsound.dll`/`winepulse.drv`、`ijl15.dll`、`xinput1_3.dll`、`dpnet.dll`，并读过自身的 `DNF.exe`、`audio.xml`，创建了 800x600 windowed D3D9 交换链并 present 过（DXVK 日志），随后打开 `ImagePacks2/sprite_interface2_nowloading.NPK`（读条画面）后 130 ms 内结束。Openbox 真实窗口管理器、无跟踪、不同运行时都不改变这一结果。

下一步候选（按代价排序）：`winedbg --auto` 或 gdb 断在 `RtlExitUserProcess` 取调用点模块+偏移（GE-Proton 的 relay 被编译关掉，relay 路线无效）；或用已知良好的 Windows 侧 `DNF.cfg`（客体内 1045 B，含 `DNF_CFG_LOCATION`/`DNF_IMG_LOCATION`/`CFG_GRAPHICS_*`）覆盖前缀内那份（Proton 侧只有 641 B、键位更少）做一次 A/B。

客机现状：城镇里的旧客户端实例被强制结束（角色重登即可，存档未动），当前客机内有一个独立启动的客户端停在"选择频道"界面，服务端 `7002`/`17001` 仍在运行。

## 2026-11-28 Proton 真凶：DXVK 交换链创建时 X 连接被断（改用 WineD3D 即通）

用 gdb 附着到 `DNF70_v50.exe`（GE-Proton 的 WineDbg 无调试符号，`module.Func` 断点全部报"未定义"；gdb 能读 PE 导出表，`handle SIGUSR1/SIG32…` 后按地址下断即可），抓到进程真正退出点：

```
#0  exit ()                                  <- libX11 的致命 IO 错误处理直接 exit(1)
#1  _XDefaultIOError ()   libX11.so.6
#2  _XIOError ()          libX11.so.6
#3  require_socket ()     libX11.so.6
#4  _XFlush ()  #5 XFlush ()
#6  X11DRV_WindowPosChanged ()  winex11.so
#7  apply_window_pos ()  #8 update_window_state ()  #9 set_window_pixel_format ()
#10 win32u_vkCreateSwapchainKHR ()   win32u.so
#11 thunk32_vkCreateSwapchainKHR ()  winevulkan.so
```

配套的 `steam-0.log`：`XIO: fatal IO error 2 (No such file or directory) on X server ":91"`。

结论（推翻本节上面的推测）：

- 客户端不是自己判定失败退出，而是在创建 D3D9 交换链、winex11 设置窗口像素格式并 `XFlush` 时 **X 连接已断**，libX11 的默认处理直接 `exit(1)`。这正是 strace 里看到的 `exit_group(1)`，也解释了 `DNF.trc` 为什么每次都停在 `[OPT]bufferTemp_.clear()`（读条画面刚出来）。
- Xvfb 进程本身还活着（`pgrep Xvfb` 在游戏退出时仍为 1），断的是连接/套接字，因此不是 Xvfb 崩溃；这台沙箱是容器内的无 GLX Xvfb。
- 换成 `PROTON_USE_WINED3D=1`（不用 DXVK）后，客户端不再退出，完整跑通入口服握手，并停在"选择频道"界面（`game-20.png`）：
  ```
  ACCEPTED session=1
  FRAME opcode=11  -> SENT opcode=12
  FRAME opcode=5   -> SENT opcode=6
  FRAME opcode=9   -> SENT opcode=10 bytes=29174     # 频道列表，与 Windows 成功侧字节数一致
  FRAME opcode=17  -> SENT opcode=18
  ```
  `DNF.trc` 侧同步出现 `[CHANNEL LIST] …`、`CHANNELTEST::applyScriptData - 스크립트 성공`、`CNEntranceChannel::saveNewChannelScript - 1`。之后停在选频道界面等点击，和 Windows 独立启动客户端的表现一致（不是故障）。
- 复现：`DUR=70 MAXWAIT=30 bash wine-lab/proton-sandbox.sh ge gpu dismiss-steamrt-wined3d-quiet`；截图 `wine-lab/proton/ge-gpu-steamrt/game-20.png`，服务端日志 `wine-lab/runtime/game/local-run/logs/proton-entrance.log`。
- 沙箱脚本新增 `dismiss-steamrt-gdb` 模式（gdb 附着抓退出点）与 Xvfb 存活记录（`net.log` 增加 `xvfb=`，Xvfb 退出会打印 `XVFB EXITED rc=`）。

待办：DXVK 路线要继续的话，先给 Xvfb 加 GLX（`+extension GLX +render`）或在真实显示（Fedora 桌面 / Deck 的 XWayland）上复测——现在没有证据说明这是 Deck 上会遇到的问题。WineD3D 路线继续：用 XTest 点"游戏开始"进频道服（7002）与城镇，验证存档与退出，再上 Deck。

## 2026-11-28 Proton 进城成功：两处坑（DXVK 交换链 + 频道服 stdin）

在 GE-Proton11-14 + Steam Runtime 4 下，客户端已经从选频道 → 选择角色（Lv.1 yayo 鬼剑士，角色列表来自频道服）→ 进入城镇，画面/血蓝球/技能栏/NPC 全渲染，服务端侧存档落盘（`local-run/DNF70-batch-test-FG/action-point-role-1.xml`、`economy-account1-yoyo-FG.xml`）。截图 `wine-lab/proton/ge-gpu-steamrt/town-final.png`。

两个必须绕过的点：

1. `PROTON_USE_WINED3D=1`（不用 DXVK）。沙箱里 Xvfb 无 GLX，DXVK 在 `vkCreateSwapchainKHR → winex11 set_window_pixel_format → XFlush` 时 X 连接被断，libX11 直接 `exit(1)`，看起来像"客户端启动后自己退出"。
2. 频道服 `DNF70-Channel-FG.exe` 的 stdin 不能是 `/dev/null`。`--interactive` 的控制台读线程遇到 EOF 后，主线程留在 Wine 的 20 ms 空轮询里：客户端的 connect 进了内核 accept 队列、首包也被读走，但 .NET 侧永远不进入会话处理（没有 `CONNECTION_ACCEPTED`、不发 `init opcode=1`）。改成 `tail -f /dev/null | wine ...` 保持 stdin 常开后立刻正常。入口服不受影响。
3. 注入点击必须给按下/抬起之间留真实时间（150 ms）。XTest 事件同一批发出时 DNF 的 UI 收不到点击；另外需要一个窗口管理器（沙箱里用 Openbox）保证焦点。

测试桌面是 Wayland GNOME：XWayland 不接收 XTEST 合成点击（`XTestFakeMotionEvent` 不动光标），所以自动点击只能在沙箱 Xvfb 内做；沙箱窗口投到宿主桌面（`HOST_X`）可以显示，但 root 抓屏被拒（`BadAccess`），只能看不能录。

沙箱新增 `KEEPALIVE=1`（会话不随调用 shell 退出）和 `dismiss-steamrt-openbox-wined3d-clickfile`（从 `wine-lab/proton/ge-gpu-steamrt/click.txt` 读指令：`x y` 点击、`key Return` 按键、`shot` 截图，每条改动后自动回一张 `shot.png`）。复现：

```bash
cd "$(git rev-parse --show-toplevel)"
p=wine-lab/proton/ge-gpu-steamrt
KEEPALIVE=1 DUR=900 MAXWAIT=60 \
  setsid nohup bash wine-lab/proton-sandbox.sh ge gpu dismiss-steamrt-openbox-wined3d-clickfile >"$p/compare/town/clickfile.log" 2>&1 &
sleep 72
printf '222 217\n' > "$p/click.txt"; sleep 6     # 选频道卡片
printf '396 546\n' > "$p/click.txt"; sleep 20    # 游戏开始 → 选择角色
printf '396 546\n' > "$p/click.txt"; sleep 20    # 游戏开始 → 进城
printf 'shot\n'   > "$p/click.txt"; cp "$p/shot.png" "$p/town-final.png"
```

剩余待办见 `../status.md`。

## 附录：Windows 参照机与本地介质

- 参照机：`vm/run.sh`（`install` / `play` / `runtime` 三种模式），一次性 Windows 10 对照环境，
  用来确认"上游包在 Windows 上的正常表现"，不参与 Proton 路线。
- 只读读取运行中 VM 的磁盘（不唤醒 VM）：

```bash
sudo modprobe nbd max_part=16
sudo qemu-nbd -r -c /dev/nbd0 --image-opts driver=qcow2,file.driver=file,file.locking=off,file.filename=vm/win10.qcow2
sudo mount -o ro /dev/nbd0p2 /mnt/dnf-c
sudo umount /mnt/dnf-c && sudo qemu-nbd -d /dev/nbd0
```

- 参照证据：Windows 下成功进城，客户端、入口服和频道服均记录了对应里程碑。原始日志不随仓库分发；关键事件见[运行手册的脱敏摘要](../proton-linux.md#5-观测点)。
- 介质：`media/DNF70-v1.1.iso`（v1.1 只读数据盘）、`media/DNF70-runtime.iso`（VC++ 与 WebView2 离线包，本路线不用）；
  传输校验 `cd media && sha256sum -c SHA256SUMS`。`staging/` 为上游原始下载包。
- 客户端 bulk 铺法：挂 ISO 后 `cp -a /mnt/地下城与勇士 versions/v1.1/`，再按 `manifest/v1.1.sha256` 核对。

## 2026-11-28 Steam Deck 实机（SteamOS 7.x 内核 / GE-Proton 11-14 / KDE Wayland）

环境：Steam Deck OLED、SteamOS（内核 7.2.7-valve2，ntsync 可用），桌面会话 KDE Wayland + XWayland `:0`，
屏幕 1280x800。上游包 v1.1 与 `manifest/v1.1.sha256` 全部匹配。前缀 `state/compat/pfx`（wow64）。

1. 服务端：无系统 wine，启动器自动 `SERVER_WINE=proton`，两个端口都监听，日志与 Fedora 侧一致。
   期间发现两个服务端共用 `PROTON_LOG=1` 的 `steam-0.log` 会抢文件，入口服偶发
   `FileNotFoundError: …/local-run/logs/steam-0.log` 起不来（启动器已改为各自 `PROTON_LOG_DIR`）。
2. 客户端第一关：起来约 12 s 后单线程空等，无窗口，`LocalLow/DNF` 不创建——就是 §29 那个
   `SendMessageW → Shell_TrayWnd`；桌面上能看到 Wine 在其左上角弹出的桌面菜单。点一下即解。
   注意：点 Wayland 原生窗口（Konsole/Chrome）无效，弹窗在 XWayland 侧持有 grab，要点在 Wine 自己的窗口上。
3. 客户端第二关（新）：点完立刻崩，`DNF.trc` 停在 `getting MAC Address in SNMP - START / fail - 0:no device`，
   客户端目录生成 `minidump.dmp`。解析 minidump（`~/DNF70/diag/mdmp-stack.py`）：异常 `0xc0000005`，
   指令 `DNF70_v50.exe+0x97d556`=`movzx edx,BYTE PTR [esi+ebx]`，`esi`（参数 1）值为 `0x2`，
   调用者 `+0x97d8d1`，栈上还有 `inetmib1.dll+0x14f0`、`snmpapi.dll+0x2260`。
   即：wine 的 SNMP 表在"第 0 行无 MAC、继续查下一行"时回了小整数，客户端当指针用。
   成功侧的对照日志为前两次查询失败、随后查询成功；地址已隐去。
4. 排除项（崩点都不变）：GE-Proton 11-12 / 11-14 / Valve Proton 10.0；WineD3D / DXVK；
   宿主直跑 / Steam Runtime 4 容器；`bwrap --unshare-net` 只有 `lo`；挡掉 `/sys/class/net`；
   给 `lo` 或 `dummy0` 设 MAC（netns 内重挂 sysfs 让 wine 真看见）；`explorer.exe=d`；`PROTON_NO_NTSYNC=1`。
5. 结论与解法：`WINEDLLOVERRIDES="inetmib1=d;snmpapi=d"`（启动器 `SNMP=0` 默认）。禁用后
   `fail 0..5 → SNMP END → MAC Address in Guid → success - 0`，之后
   `[CHANNEL LIST]`、`CHANNELTEST::applyScriptData`、`CNEntranceChannel::saveNewChannelScript - 1`、
   `Resize Read Buffer: 1920000` 全部出现，进城成功，方向键移动有效，服务端存档落盘。
   GUID 兜底返回了真实网卡地址；这里不保留具体值。
6. 遗留：`minidump.dmp` 与 `DNF70_v50_d3d9.log` 会写进版本目录（已加 `.gitignore`）；
   游戏模式（gamescope）里托盘菜单被全屏盖住，需要盲点一下；挂起/恢复、Steam Input、PipeWire 声音未验证。

7. Steam 条目等价路线（Steam Runtime 4 容器 + 独立 prefix + gamescope）复测：`SNMP=0` 下
   `fail 0..5 → MAC Address in Guid → success - 0`，`[CHANNEL LIST]` /
   `applyScriptData` / `saveNewChannelScript` 共 344 行，客户端停在选频道界面。说明 Steam 自管
   Proton（`compatdata/<appid>/pfx`）这条路和从 shell 直跑的表现一致，prefix 不同不影响。
   容器首跑要等 pressure-vessel 建 ld.so 缓存，约 30–40 s 才出画面。
8. gamescope 全屏下托盘菜单会被放大成整屏，没有"菜单外"可点；**按 `Esc` 直接取消菜单有效**
   （角色随后正常启动）。启动器现在起客户端前会打印这条提示。
## 2026-11-28 选角界面按钮文字（Fedora 沙箱 + Windows 对照机）

问题：选角界面下排四个蓝色按钮（创建角色 / 删除 / 选择频道 / 结束游戏）在 Proton 下只有底图没有文字。

1. 复现：GE-Proton 11-14 + WineD3D，沙箱（bubblewrap / Xvfb / Openbox）跑到选角界面，四个按钮空白；
   截图与 Windows 侧同一时刻对比。
2. Windows 对照：`vm/win10.qcow2` 上用写时复制快照 + 独立副本（不动基线盘）跑同一个 v1.1 包，
   这四个按钮文字正常 → 差异在 Wine 侧，不是包缺东西。
3. 资源侧先否掉：`ImagePacks2` 1307 个 NPK 与原 zip 逐个 CRC 一致；解出
   `sprite_interface_newwindowui.NPK` 与原包只差 `bindcube.img` 一项（此前怀疑它，已撤回）；
   解出 `sprite_interface2_selectcharacter.NPK`：里面有按钮底图和烘死的"游戏开始"，
   但没有这四个按钮的字 → 它们是运行期画的。
4. 逐项 A/B（每项一份独立客户端副本 + 独立前缀 + 独立存档副本，互不影响）：
   中文区域/代码页（`GetACP: 936`）、WineD3D 与 DXVK（软件 Vulkan）、Windows 原版 `simsun.ttc`
   （14.22，带 `EBDT`/`EBLC`）、按 Windows 值改 `hhea`/`OS/2` 度量、`FontSmoothing=0`、
   `WINEDLLOVERRIDES=d3dx9_43=n`、`VideoVendorID=0x10de` 伪装显卡 —— 全部仍空白。
   注：前缀里 `C:\windows\fonts\simsun.ttc` 是指向包内字体目录的软链，所以换字体文件确实生效（已核 md5）。
5. 正向证据：`WINEDEBUG=-all,err+all,+font` 跟一整轮，进入选角界面后的日志里
   `NtGdiGetGlyphOutline` 出现 `521b 5efa 5220 9664 9009 62e9 9891 9053 7ed3 675f`（创建删除选择频道结束游戏），
   每个都是"查尺寸 + 取位图"两次，与能显示的字（鬼 `9b3c`、剑 `5251`、士 `58eb`、角 `89d2`、色 `8272`）
   形态一致；`font_GetCharABCWidths` 返回的 `abc` 也非零。取字成功，缺的是把字形贴到按钮上的那一步。
6. 想用裸 Wine（系统 wine-11.21 Staging，无 Proton）做对照，结论是这条路到不了界面：
   服务端两个端口正常，`DNF70_v50.exe` 进程活着但 0% CPU、X 里没有任何窗口（宿主 Xvfb + Openbox 下
   `_NET_CLIENT_LIST` 为空），只留一个 Wine 开始菜单的残影。为了从宿主观察，把 Xvfb/Openbox 放到宿主
   （`:95`）再让沙箱挂 `/tmp/.X11-unix` 进去，截图与 XTest 点击都能在沙箱外做；这套办法可复用。
   `XQueryTree` 在这台 libX11 + ctypes 上会段错误，窗口状态改用 `xprop _NET_CLIENT_LIST` 与截图包围盒。
7. v1.3 / `fg652`（v1.1 客户端 + v1.3 补丁 exe + v1.3 服务端）在沙箱里首跑全程黑屏（shot-20/40/60 都一样），
   没进界面，所以无法用它验证按钮问题。v1.3 需要单独一轮验证。

## 2026-11-29 蓝按钮缺字：根因与两种不依赖重新打包的修法（Fedora 沙箱）

1. Windows 正对照：同一 SHA-256 的客户端在独立 qcow2 快照里（无网络，写时复制）用 32 位 apitrace 抓一帧。
   四个蓝按钮各有 14 个字的前景 + 阴影共 28 个字形四边形。用顶点缓冲 Lock/Unlock 快照解码了该帧 169 次绘制。
2. Wine 侧：用 gdb 在游戏的文字绘制入口读参，四个按钮文案正确但 Y 是 `0x80000211`（阴影 `0x80000212`）。
   按钮 `77×23`，游戏拿去居中的高度是 `37`；`23 - 37` 被无符号右移后变成巨大正数。
3. 37 从哪来：客户端为 12 px 字体扫描整个 BMP 取最大字宽。`GetCharABCWidthsW` 对 `U+FDFD` 返回 `abcB=65`，
   把格子推到上限。把这一笔跳过（只在这处、只对 12 px、只对 `U+FDFD`），四个按钮立刻恢复。
4. 只把无符号右移改成有符号：字出现在按钮上沿而不是底部，说明单防溢出不够，还得把位置算对。
5. 为什么 Windows 没这问题：写了个独立 Win32 小程序直接调 `GetCharABCWidthsW`，在 Windows 与 Wine 各跑一次。
   两边宋体都不直接包含 `U+FDFD`，都走回退字体；Windows 回退后是 16–17 px，GE-Proton 11-14 默认是 65 px。
6. 定位到具体文件：不是宋体，是 Proton 前缀里的 `micross.ttf`（Microsoft Sans Serif，Wine 的固定回退）。
   Proton 用它自己的 2.008 版；自有 Windows 的是 7.00 版。用 `FONTCONFIG_FILE` 过滤宿主字体无效。
7. 只换前缀里的这一份字体（把软链换成普通文件，备份软链），**不改客户端**：GDI 测得 20–21 px，
   原版 `DNF70_v50.exe` 四个按钮恢复文字并能进城。连续启动两次 Proton 后替换仍保持。
   后来确认不必依赖自有 Windows 字体：那颗字形 bbox 是 7130×944 单位，GDI 的 `ABC_B` 取包围盒宽度。
   用标准库把 `glyf` 里这一颗字形换成 1×1 的方点（长度不变，loca 偏移不动），同一 Proton 下 `ABC_B` 65 → 4，
   原版客户端四个按钮恢复；工具 `tools/prefix-fallback-glyph.py`，启动器启动前自动调用（已应用即跳过）。
   伪造 PROTON 验过启动器顺序与幂等：首次写入、二次跳过、`FONT_FIX=0` 不动。
8. 备选：`tools/patch-v11-button-labels.py` 只跳过 12 px 扫描里的这一个值，核对原 EXE 的 SHA-256，
   只输出新文件。两条路线都在 Fedora 沙箱验证过；Deck 与其它 Proton 版本未验证（见 `docs/status.md`）。
