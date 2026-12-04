# 内部结构

## 组件与端口

| 组件 | 可执行 | 地址 | 必需参数 |
| --- | --- | --- | --- |
| 频道服 | `Server-70s3a3/build/stable/DNF70-Channel-FG.exe` | `127.0.0.1:7002` | `logs\channel.log`、`--batch-store DNF70-batch-test-FG`、`--interactive` |
| 入口服 | `Server-70s3a3/build/stable/DNF70-Entrance-FG.exe` | `127.0.0.1:17001` | `logs\entrance.log`、`--script-response <Z:\…\DNF70-channel-info-CG.etc>`、`10`、`--test-port 17001`、`--interactive` |
| 客户端 | `地下城与勇士/DNF70_v50.exe` | 连接 `127.0.0.1:17001` | 见下 |

客户端参数（上游 `launcher-config.json` 的 `launchArguments`）：

```text
99?127.0.0.1?17001?1?1?01?1?0?0?0?0?1?9n2b1c8r3w8y?0?0?19847
```

字段依次 `serverType?channelIp?entrancePort?f1?f2?b64?channelPort?f3?f4?f5?f6?f7?machineId?f8?f9?seed`。
当 `launcher-config.json` 缺失或 `launchArguments` 为空（更新包 1.2 的配置模板即如此），启动器使用上面的默认参数。

上游登录器（`70S3A3单机登陆器 v3.2-双开.exe`，WebView2）在本路线里不需要：参数可以直接传给客户端。

两个服务端的工作目录是版本目录下的 `local-run/`：相对路径 `logs\…`、`--batch-store DNF70-batch-test-FG`、`seed-store` 都从这里解析。

## 目录布局

```
versions/v1.1/                 # 一版一份完整包（内容由上游提供）
├── 地下城与勇士/                # 客户端，目录名固定
│   └── DNF70_v50.exe
├── Server-70s3a3/
│   ├── build/stable/{DNF70-Channel-FG.exe, DNF70-Entrance-FG.exe, DNF70-Dproto.dll}
│   └── data/DNF70-channel-info-CG.etc
├── local-run/                 # 服务端工作目录，三条都是软链
│   ├── DNF70-batch-test-FG -> ../../../state/v1.1/store
│   ├── seed-store           -> ../../../state/v1.1/seed-store
│   └── logs                 -> ../../../state/v1.1/logs
└── launcher-config.json       # 上游登录器配置（可选，脚本读得到就用）

versions/v1.3-fg652/           # 补丁版：服务端 + 客户端补丁/
current -> versions/v1.3-fg652 # 未指定 DNF_HOME 时选用的版本
state/v1.1/{store,seed-store,logs}
state/compat/pfx               # Wine/Proton prefix（DNF.cfg、DNF.trc 在此）
manifest/v1.1.sha256           # 上游关键文件基准
```

路径可以中文，**不要有空格**。`地下城与勇士` 目录名不能改。

## 版本与状态分离

规则三条：

1. 版本目录只读，运行期写入全部落在 `state/<版本>/`，接线是 `local-run/` 里的软链。
   例外：客户端自己会往版本目录里写 `地下城与勇士/minidump.dmp`（BugTrap 崩溃转储）和
   `地下城与勇士/DNF70_v50_d3d9.log`（DXVK 日志），两者已在 `.gitignore` 里排除，可随时删。
   服务端 `--batch-store` 与日志路径走软链解析到绝对路径，实测可用。
2. 存档按版本分开，不共享。已有 v1.1 存档迁移到 v1.3 的实测记录见[更新包说明](notes/update-pack-1.2.md#可选迁移旧存档)。
3. 前缀默认在 `state/compat/pfx`，客户端画面设置和字体定制不随 `current` 切换。用 `COMPAT="$HOME/.local/share/dnf70/compat-fg652-test"` 等独立目录测试另一版本，避免共用 `DNF.cfg`；`COMPAT` 指 `pfx` 的上一级。排查前缀问题时先备份，不影响独立的服务端存档。

切换版本不会自动迁档，但不会自动重置画面设置。Deck 上如遇到新版自动切到 1280×960，见[实机对照与回退](proton-linux.md#deck-character-resolution)。

## 升级与回滚

操作步骤集中在[更新包 1.2：安装、迁档与回退](notes/update-pack-1.2.md)。日常换版本只改 `current`（或启动项显式设置的 `DNF_HOME`），不回退 Git，也不自动迁档。

## 基准清单

`manifest/<版本>.sha256` 只校验列出的关键文件，不是整包校验。安装用户应使用仓库已有的清单；`tools/make-manifest.sh` 是维护者为已确认的新上游版本建基准用的，不用于绕过校验失败。

## 沙箱与实验室脚本

`wine-lab/` 下是本仓库自己的实验工具：`proton-sandbox.sh`（bubblewrap 会话）、`proton-probe.sh`（会话内的探针，含各 `dismiss-*` 模式）、`probe.sh`/`sandbox.sh`（早期纯 wine 版）、`trc-decode.py`（`DNF.trc` 解码）、`winutil.py`、`acp-check.go`。用法见 `docs/proton-linux.md` §8。
