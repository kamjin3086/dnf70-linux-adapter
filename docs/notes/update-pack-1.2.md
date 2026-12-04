# 更新包 1.2：安装、迁档与回退

**你需要一份完整的 v1.1 客户端，以及 `70s3a3 v1.2-fg652.zip`。** 更新包内自述版本为 v1.3，因此仓库把它放在 `versions/v1.3-fg652/`。这不是 GM Tool 1.2.0，也不是一份新的完整客户端。

更新包提供新版服务端和客户端补丁。用 v1.1 客户端作为底包，换其中的 EXE、manifest 和 `Script.pvf`；美术资源不用重新下载。**不要直接覆盖旧版本，也不要让两个版本指向同一份存档。**

> **Deck 注意：** FG652 以前在实机上跑通过，但也复现过点频道后自动切到 1280×960、黑屏或选角点不到。建议先保留可用的 v1.1；遇到此现象按[实测回退步骤](../proton-linux.md#deck-character-resolution)处理。

## 安装更新包

关闭游戏、GM 工具和服务端。先[备份存档](../proton-linux.md#9-备份与清理)。解压 ZIP 到仓库以外，定位到含 `Server-70s3a3/`、`客户端补丁/`、`launcher-config.json` 的 `DNF70-单机包/`；如果文件名乱码，用支持 GBK/CP936 的解压器。

在仓库根目录执行以下命令。它适用于**尚未把游戏文件放入 `versions/v1.3-fg652/`** 的情况。如果已经铺过，不要覆盖，先核对那份现有安装。

```bash
(
  set -e
  src="$HOME/Downloads/70s3a3 v1.3/DNF70-单机包"  # 改成实际解包目录
  dest=versions/v1.3-fg652
  for path in 地下城与勇士 Server-70s3a3 客户端补丁 launcher-config.json; do
    if [ -e "$dest/$path" ] || [ -L "$dest/$path" ]; then
      printf '目标已存在，不覆盖：%s\n' "$dest/$path" >&2
      exit 1
    fi
  done
  test -f versions/v1.1/地下城与勇士/DNF70_v50.exe
  for path in Server-70s3a3 客户端补丁 launcher-config.json; do
    test -e "$src/$path" || { printf '源文件缺失：%s\n' "$src/$path" >&2; exit 1; }
  done
  cp -a -- "$src/Server-70s3a3" "$src/客户端补丁" "$src/launcher-config.json" "$dest/"
  (cd "$dest" && sha256sum -c ../../manifest/v1.3-fg652.sha256)
  pvf="$dest/Server-70s3a3/build/stable/Script.pvf"
  printf '%s  %s\n' 6a38434ec73beaa7638c1e0f8a7c27d9cb70df9f18b1968c0a58b386d3d51470 "$pvf" | sha256sum -c
  client="$dest/地下城与勇士"
  cp -a -- versions/v1.1/地下城与勇士 "$client"
  cp -a -- "$dest/客户端补丁/DNF70_v50.exe" "$dest/客户端补丁/DNF70_v50.exe.manifest" "$pvf" "$client/"
  mkdir -p state/v1.3-fg652/{store,seed-store,logs}
  test "$(readlink -e "$dest/local-run/DNF70-batch-test-FG")" = "$(realpath state/v1.3-fg652/store)"
)
```

清单校验包内的关键文件；额外那条校验确保使用正确的服务端 PVF，并将**同一份**复制给客户端。`local-run` 软链已由仓库提供。校验失败不要切换 `current`，先查下错包还是路径放错。脚本若中途停止，可能已经复制了一部分文件，不要盲目重跑或删除已有存档。

## 可选：迁移旧存档

不迁移可以跳过这一节。想使用更新包自带的初始存档，可在停服状态下把该包的种子存档复制到 `state/v1.3-fg652/seed-store/`，再复制一份到空的 `store/`；不要把包里的 `local-run/` 整目录盖到仓库上。

要迁移 v1.1，只在**目标存档目录为空**时复制整份旧存档。已有 v1.3 存档时先备份并移开整目录，不要把两套 XML 混合覆盖。

```bash
(
  set -e
  dest=state/v1.3-fg652/store
  test -d "$dest"
  if [ -n "$(ls -A -- "$dest")" ]; then
    printf '目标存档目录非空，不合并：%s\n' "$dest" >&2
    exit 1
  fi
  cp -a -- state/v1.1/store/. "$dest/"
)
```

上游说明只明确提到 v1.2 → v1.3；本仓库另外验证过一份 v1.1 存档能读取三个角色、选角并进房间。这不等于所有旧存档或所有功能都已验证。

## 现在怎么切过去

确认安装、校验以及可选迁档完成，再切换：

```bash
ln -sfn versions/v1.3-fg652 current
readlink current
```

接着从原来的 **DNF70 单机** Steam 条目启动。也可以在仓库根目录运行 `bash deck/start-dnf.sh all`；装了多份 Proton 时，[指定和 Steam 条目同一份 Proton](../proton-linux.md#2-一条命令启动)。这个包的 `launchArguments` 可以为空，启动器会使用内置本地参数。如果 Steam 条目显式设置了 `DNF_HOME`，它优先于 `current`，请同步改路径。

## 回退到更新之前

先退出游戏、GM 工具和服务端，然后只切回旧目录：

```bash
ln -sfn versions/v1.1 current
readlink current
```

不用回退 Git、覆盖客户端文件或删除 v1.3 存档；旧进度仍在 `state/v1.1/store/`，而 v1.3 上新增的进度不会自动倒回 v1.1。若 Steam 条目显式设置了 `DNF_HOME`，也把它改回 v1.1。

## Steam Deck 实测

SteamOS + GE-Proton 11-14 + WineD3D：从选频道到选角色、进房间，服务端写盘；复制 v1.1 存档后三个角色可见，选中其中一名能进房间。测试通过从未改过的 v1.1 副本装补丁，两个版本的状态目录保持独立。[完整验证范围](../status.md)
