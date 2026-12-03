# 安装前要准备什么

只想玩游戏，先准备下表三项。不需要原 Windows 登录器、WebView2、GM Tool 或实验室工具。

| 要准备 | 怎么确认 |
| --- | --- |
| **上游单机包** | 从可信来源自行获取。装 v1.1 要有 `地下城与勇士/`、`Server-70s3a3/` 和 `launcher-config.json`，位于同一级。客户端约 3.5 GB；仓库不提供游戏文件。 |
| **GE-Proton 11-14** | 从 [GE-Proton Releases](https://github.com/GloriousEggroll/proton-ge-custom/releases) 取得，解压到 Steam 的 `compatibilitytools.d/`（常见路径 `~/.local/share/Steam/compatibilitytools.d/`）。记下**包含 `proton` 文件的完整目录**；安装目录名可能带 `-x86_64`。 |
| **Steam Deck / Linux** | 使用 SteamOS 或支持 Proton 的 Linux 环境。脚本需要 Bash、Python 3、`ss`（iproute2）和常见命令行工具。正常运行无需 root 或改防火墙；服务端只供本机访问。 |

**`70S3A3 V1.3.zip`（单机 2026-12-02）**：它和下文的旧 FG652 包不同。目录同样包含服务端和客户端补丁，但不能混用文件。直接按[新版安装说明](notes/v1.3-solo-20261202.md)操作。

## 解包后看哪一级

不要按 ZIP 文件名猜目录。找到**直接包含下面这些项目**的内层目录；这一级就是铺包命令中 `src` 要指向的位置。外层有同名目录或额外压缩包时，不要把它们整层复制到 `versions/`。

```text
v1.1 底包                        更新包 1.2（包内自述 v1.3）
├── 地下城与勇士/                ├── 客户端补丁/
│   ├── DNF70_v50.exe            │   ├── DNF70_v50.exe
│   ├── Script.pvf               │   └── DNF70_v50.exe.manifest
│   └── ImagePacks2/              │
├── Server-70s3a3/               ├── Server-70s3a3/
├── launcher-config.json         ├── launcher-config.json
└── 其他：登录器、说明等          └── 其他：登录器、说明、安装脚本等
```

| 包里看到的东西 | 做什么用 | 这条 Linux / Deck 路线怎么处理 |
| --- | --- | --- |
| `地下城与勇士/` | 客户端 EXE、`Script.pvf` 游戏数据、`ImagePacks2/` 等资源。 | **底包需要完整复制这个目录**，不要只拿 EXE 或单独的资源补丁；目录名不改。 |
| `Server-70s3a3/` | 频道服、入口服及其依赖与数据；单机模式也要运行它们。 | **复制与目标版本配套的整目录**。更新包的服务端另带 `build/stable/Script.pvf`，新版客户端要用同一份。 |
| `launcher-config.json` | 上游启动参数；更新包可能只有空模板。 | 两版都复制：仓库清单会校验它。启动器可在参数为空时回退到本地默认值，不必手改。 |
| `客户端补丁/` | 更新包提供的新 EXE 和 manifest，**不是完整客户端**。 | 只在装更新包时用，和新版服务端的 `Script.pvf` 一起装到 **v1.1 客户端副本**，不覆盖原版。 |
| `local-run/` 内的种子或初始存档（若有） | 给新游戏提供初始状态，与正在玩的进度不是一回事。 | 只在需要时单独拿同版本种子；不要整目录覆盖仓库的 `local-run/`，那里已有指向 `state/` 的软链。 |
| 原 Windows 登录器、`.bat` / `.ps1`、上游说明 | Windows 一键启动、补丁安装和使用参考。 | 启动和铺包用仓库自己的步骤；可读上游说明，**不用运行或复制这些 Windows 入口**。 |

**怎么选：** 首装 v1.1 按[铺包步骤](proton-linux.md#1-铺包首次-clone-之后)；已有完整 v1.1 客户端、想上 `70s3a3 v1.2-fg652.zip`，按[更新包指南](notes/update-pack-1.2.md#安装更新包)并排安装。[版本名对应表](../versions/README.md)可用来核对压缩包名和目录名。额外资源补丁或独立 GM 工具都不是首装所需文件。

## 只在需要时准备

- **改善中文小字：** 自己合法使用的 Windows 中的 `simsun.ttc`，见[字体选项](proton-linux.md#77-可选用原版-windows-宋体改善小字)。日常默认的缺字修复不需要这份文件。
- **使用 GM Tool：** 另行取得成品工具 ZIP，见 [Deck GM Tool](deck-gm-tool.md)。平时启动 DNF 不需要它。
- **复现实验：** [沙箱运行说明](proton-linux.md#8-沙箱复现与调试)另需 bubblewrap、Xvfb、ImageMagick、ffmpeg、openbox；特定跟踪用 gdb 或 strace。实验环境不是正常部署的依赖。

## prefix 位置约定

前缀是 Wine/Proton 存客户端设置和字体的目录。启动脚本默认使用 `state/compat/pfx`；若设了 `COMPAT=/某目录`，用的就是 `/某目录/pfx`。**为 DNF 单独保留这份前缀，不与其他游戏共用。** 不要把 Steam 自动生成的 `compatdata/<appid>/pfx` 和这里的前缀混用。

原版客户端走 WoW64（启动器已设置）；Fedora 沙箱与 Deck 实机的验证范围见[状态页](status.md)。用系统 Wine 起服是高级用法，依赖随发行版而异；Deck 上优先让脚本用 Proton 自带的 Wine。

准备好了：[首次铺包](proton-linux.md#1-铺包首次-clone-之后)。
