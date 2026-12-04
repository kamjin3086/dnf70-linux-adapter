#!/usr/bin/env bash
# DNF70 单机包的 Linux/Proton 启动器（Fedora 桌面与 Steam Deck 通用）。
#
#   deck/start-dnf.sh all       # 默认：起服务端 -> 等端口 -> 起客户端，客户端退出后收掉服务端
#   deck/start-dnf.sh servers   # 只起服务端并常驻（给 Steam 单独开一个条目用）
#   deck/start-dnf.sh client    # 只起客户端（要求服务端已在跑）
#
# 环境变量（都有默认值）：
#   DNF_HOME   游戏目录，里面必须有 地下城与勇士/ 和 Server-70s3a3/
#              仓库内默认 ./current（v1.1 客户端底包 + FG652 补丁及配套服务端）。
#   PROTON     Proton 目录（含 proton 脚本）                          默认自动找 GE-Proton，其次 Proton 10.0
#   COMPAT     prefix 根目录，prefix 实际在 $COMPAT/pfx
#              仓库内默认 ./state/compat，否则 ~/DNF70/compat
#   WINED3D    1=WineD3D（已验证），0=DXVK                             默认 1
#   SERVER_WINE wine=用系统 wine（Fedora 验证用这个），proton=用 Proton 自带的   默认自动
#   SNMP       0=客户端禁用 wine 的 inetmib1/snmpapi（Wine 的 SNMP 枚举会让客户端空指针崩，
#              禁用后客户端自动改走 GUID 取 MAC）；1=不干预（发行版 wine 上才需要）  默认 0
#   FONT_FIX   1=启动前把前缀回退字体里过宽的那个字形改窄，修选角界面四个蓝按钮没字（docs/proton-linux.md §7.5）
#              已修过就跳过；0=不碰  默认 1
#   ARGS       客户端参数，默认读 launcher-config.json
#   GAMESCOPE  1=在独立 gamescope 显示中启动客户端（实验选项，默认 0）。
#              用于排查新版 solo 在部分 Deck 环境的选角分辨率问题（docs/proton-linux.md §7.9）。
#              未显式设置 COMPAT 时使用独立前缀 state/compat-gamescope。
#   GAMESCOPE_FULLSCREEN  1=gamescope 全屏（游戏模式/桌面模式都适用）            默认 1
#   GAMESCOPE_INTERNAL    gamescope 内部显示尺寸，默认 1000x750
#
# 前提、铺包、Deck 与排错：docs/prerequisites.md、docs/proton-linux.md
set -euo pipefail

case ${1:-all} in
    help | -h | --help)
        awk 'NR == 1 { next } /^set -euo pipefail$/ { exit } { sub(/^# ?/, ""); print }' "$0"
        exit 0 ;;
esac

here=$(cd -- "$(dirname -- "$0")/.." && pwd)
# 仓库里有 current 软链就优先用它（版本/状态分离的布局），否则退回独立部署路径
if [[ -e $here/current ]]; then
    default_home=$here/current
    default_compat=$here/state/compat
else
    default_home=$HOME/DNF70/DNF70-单机包
    default_compat=$HOME/DNF70/compat
fi
DNF_HOME=${DNF_HOME:-$default_home}
GAMESCOPE=${GAMESCOPE:-0}
GAMESCOPE_FULLSCREEN=${GAMESCOPE_FULLSCREEN:-1}
# gamescope 必须配一个独立前缀：客户端的 wineserver 要在 gamescope 自己的 DISPLAY 上创建，
# 否则会挂到桌面那个 wineserver 上，窗口留在桌面、gamescope 里看不到画面。
if [[ $GAMESCOPE == 1 && -z ${COMPAT:-} ]]; then
    default_compat=$here/state/compat-gamescope
fi
COMPAT=${COMPAT:-$default_compat}
WINED3D=${WINED3D:-1}
SNMP=${SNMP:-0}
FONT_FIX=${FONT_FIX:-1}
RUN=${1:-all}

# ---------------------------------------------------------------- Proton ----
find_proton() {
    local base d
    for base in "$HOME/.steam/debian-installation" "$HOME/.steam/root" "$HOME/.local/share/Steam"; do
        for d in "$base"/compatibilitytools.d/GE-Proton*; do
            [[ -x $d/proton ]] && { printf '%s' "$d"; return; }
        done
        for d in "$base"/steamapps/common/Proton*; do
            [[ -x $d/proton ]] && { printf '%s' "$d"; return; }
        done
    done
    return 1
}
PROTON=${PROTON:-$(find_proton || true)}
[[ -n $PROTON && -x $PROTON/proton ]] || { echo "找不到 Proton，设 PROTON=/路径/GE-ProtonXX"; exit 1; }

GAME_DIR=$DNF_HOME
CLIENT_DIR=$GAME_DIR/地下城与勇士
SERVER_DIR=$GAME_DIR/Server-70s3a3/build/stable
RUN_DIR=$GAME_DIR/local-run
LOG_DIR=$RUN_DIR/logs
SERVER_EXE_WIN=$(printf 'Z:%s' "$SERVER_DIR" | tr '/' '\\')

for d in "$CLIENT_DIR" "$SERVER_DIR" "$RUN_DIR"; do
    [[ -d $d ]] || { echo "目录不存在：$d
缺上游文件：客户端与服务端由上游分发，按 docs/prerequisites.md 获取后铺到 versions/<版本>/
（铺包步骤见 docs/proton-linux.md §1），或用 DNF_HOME 指向已有的游戏目录"; exit 1; }
done
mkdir -p "$LOG_DIR" "$COMPAT"

# 客户端参数：优先读上游的 launcher-config.json（BOM 也要能吃掉）；
# 该文件由上游提供，可能不存在；缺失时用同一串默认值。
if [[ -z ${ARGS:-} ]]; then
    if [[ -f $GAME_DIR/launcher-config.json ]]; then
        # v1.3 的 launcher-config.json 是等登录器填的空模板（launchArguments 为空串），
        # 直接拿来用会以空参数启动客户端，客户端只弹 “Run Error”。空值一律回落内置值。
        ARGS=$(python3 - "$GAME_DIR/launcher-config.json" <<'PYARGS'
import json, sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8-sig")).get("launchArguments") or "")
except (OSError, ValueError):
    print()
PYARGS
)
    fi
    if [[ -z ${ARGS:-} ]]; then
        ARGS='99?127.0.0.1?17001?1?1?01?1?0?0?0?0?1?9n2b1c8r3w8y?0?0?19847'
        echo "提示：launcher-config.json 缺失或 launchArguments 为空（上游模板），用内置默认参数" >&2
    fi
fi

# Steam 兼容层需要的变量
export SteamAppId=0 SteamGameId=0
export STEAM_COMPAT_DATA_PATH=$COMPAT
export STEAM_COMPAT_CLIENT_INSTALL_PATH=${STEAM_COMPAT_CLIENT_INSTALL_PATH:-$(dirname "$(dirname "$PROTON")")/..}
export WINEDEBUG=${WINEDEBUG:--all}
export WINEARCH=${WINEARCH:-wow64}   # 与验证环境一致，见 docs/proton-linux.md §3.1
export PROTON_LOG=${PROTON_LOG:-1}
export PROTON_LOG_DIR=${PROTON_LOG_DIR:-$LOG_DIR}
if [[ $WINED3D == 1 ]]; then export PROTON_USE_WINED3D=1; else unset PROTON_USE_WINED3D || true; fi

# 有系统 wine 就用它跑服务端（Fedora 上的验证路径），否则退回 Proton 自带的
if [[ -z ${SERVER_WINE:-} ]]; then
    if command -v wine >/dev/null 2>&1; then SERVER_WINE=wine; else SERVER_WINE=proton; fi
fi
run_win() {
    if [[ $SERVER_WINE == wine ]]; then wine "$@"
    else "$PROTON/proton" run "$@"; fi
}

boot_prefix() {
    "$PROTON/proton" runinprefix wineboot -u >/dev/null 2>&1 || true
}

# v1.1 客户端扫描整个 BMP 求最大字宽定字形格；Proton 自带回退字体把 U+FDFD 的包围盒
# 算成 65 px，格子顶到 37 px，给 23 px 高的按钮做居中时负差值溢出，四个蓝按钮的文字
# 被排到屏幕外（docs/proton-linux.md §7.5）。这里只把那一颗字形改窄，改过一次就跳过。
ensure_fallback_glyph() {
    [[ $FONT_FIX == 1 ]] || return 0
    local src=$PROTON/files/share/fonts/micross.ttf args=(--compat "$COMPAT")
    [[ -f $src ]] && args+=(--from "$src")
    if ! python3 "$here/tools/prefix-fallback-glyph.py" "${args[@]}" ensure; then
        echo "提示：回退字体修复没做成，游戏照常启动，但选角界面四个蓝按钮可能没字" >&2
    fi
    return 0
}

ready() { ss -H -lnt "sport = :$1" 2>/dev/null | grep -q .; }

start_servers() {
    cd "$RUN_DIR"
    # 频道服的 stdin 必须常开：EOF 会让 --interactive 的控制台线程提前退出，
    # 之后 accept 进来的客户端连接永远不会被 .NET 侧处理（见 docs/proton-linux.md §6.2）
    # 两个服务端各自一个 PROTON_LOG_DIR：共用时会抢同一个 steam-0.log，
    # Proton 删旧日志那步撞车，入口服会直接起不来（FileNotFoundError）
    mkdir -p "$LOG_DIR/proton-channel" "$LOG_DIR/proton-entrance"
    exec {chan_stdin}< <(exec tail -f /dev/null)
    chan_feed=$!
    PROTON_LOG_DIR=$LOG_DIR/proton-channel \
        run_win "$SERVER_EXE_WIN\\DNF70-Channel-FG.exe" \
        'logs\channel.log' --batch-store DNF70-batch-test-FG --interactive <&"$chan_stdin" &
    chan=$!
    exec {chan_stdin}<&-
    PROTON_LOG_DIR=$LOG_DIR/proton-entrance \
    run_win "$SERVER_EXE_WIN\\DNF70-Entrance-FG.exe" \
        'logs\entrance.log' \
        --script-response "$(printf 'Z:%s' "$GAME_DIR/Server-70s3a3/data/DNF70-channel-info-CG.etc" | tr '/' '\\')" \
        10 --test-port 17001 --interactive </dev/null &
    ent=$!
    for _ in $(seq 60); do
        ready 7002 && ready 17001 && break
        kill -0 "$chan" "$ent" 2>/dev/null || { echo "服务端进程已退出，看 $LOG_DIR"; exit 1; }
        sleep 1
    done
    ready 7002 && ready 17001 || { echo "7002/17001 未就绪"; exit 1; }
    echo "服务端就绪：127.0.0.1:7002 127.0.0.1:17001"
}

stop_servers() {
    [[ -n ${chan:-} ]] && kill "$chan" 2>/dev/null || true
    [[ -n ${ent:-} ]] && kill "$ent" 2>/dev/null || true
    [[ -n ${chan_feed:-} ]] && kill "$chan_feed" 2>/dev/null || true
    if [[ $SERVER_WINE == proton ]]; then
        WINEPREFIX="$COMPAT/pfx" "$PROTON/files/bin/wineserver" -k 2>/dev/null || true
        WINEPREFIX="$COMPAT/pfx" "$PROTON/files/bin/wineserver" -w 2>/dev/null || true
    else
        wineserver -k 2>/dev/null || true
    fi
}

# 起客户端前必须做的环境设置：SNMP 开关 + 托盘菜单提示。
# all / client 两条路都要走这里（all 分支原本直接调 proton，会漏掉禁用 SNMP 那步，
# 客户端就会崩在取 MAC，见 docs/proton-linux.md §7.4）。
client_env() {
    if [[ $SNMP == 0 ]]; then
        export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}inetmib1=d;snmpapi=d"
    fi
    echo "提示：客户端出现画面后约 10–15 秒会出现 Wine 桌面菜单（Control Panel / Run... / Exit desktop），" >&2
    echo "      按 Esc 或点一下屏幕关掉它，否则会一直停在启动画面（见 docs/proton-linux.md §3.3）。" >&2
    echo "      Steam 游戏模式下这个菜单会铺满整屏：按 Steam 键、在切换窗口里选中一次游戏即可（§4.3）。" >&2
}

run_client_exe() {
    if [[ $GAMESCOPE == 1 ]]; then
        command -v gamescope >/dev/null 2>&1 || {
            echo "GAMESCOPE=1 但系统里没有 gamescope，去掉这个变量再启动" >&2; exit 1; }
        # 客户端按“屏幕宽度”挑分辨率（实测：内部 1200 宽时它选 1024x768，1280 宽时选 1280x960）。
        # 想让它停在 800x600，gamescope 的内部宽度必须 < 1024。
        local internal=${GAMESCOPE_INTERNAL:-1000x750}
        [[ $internal =~ ^[1-9][0-9]*x[1-9][0-9]*$ ]] || {
            echo "GAMESCOPE_INTERNAL 必须为 宽x高（例如 1000x750）" >&2; return 64; }
        local args=(-w "${internal%x*}" -h "${internal#*x}")
        [[ $GAMESCOPE_FULLSCREEN == 1 ]] && args+=(-f)
        echo "gamescope 启动客户端（请求尺寸：$internal）；Proton 前缀：$COMPAT" >&2
        # gamescope 会给子进程设置自己的 DISPLAY，这里先清掉，避免连到桌面的 X。
        env -u DISPLAY -u XAUTHORITY gamescope "${args[@]}" -r 60 -- \
            "$PROTON/proton" runinprefix "$CLIENT_DIR/DNF70_v50.exe" "$ARGS"
    else
        # 前缀已初始化。直接等游戏进程，不经过 Proton run 的 steam.exe 包装，
        # 后者实测在游戏退出后仍阻塞，导致 all 分支的服务端无法收尾。
        # 不用 exec：all 模式下父 shell 要保留 EXIT trap。
        "$PROTON/proton" runinprefix "$CLIENT_DIR/DNF70_v50.exe" "$ARGS"
    fi
}

start_client() {
    cd "$CLIENT_DIR"
    client_env
    run_client_exe
}

if [[ $RUN == servers || $RUN == all ]] && { ready 7002 || ready 17001; }; then
    echo "7002/17001 已有端口在使用；请先退出旧的 DNF 服务端。" >&2
    exit 1
fi

case $RUN in
    servers)
        trap stop_servers EXIT; trap 'exit 130' INT; trap 'exit 143' TERM HUP
        boot_prefix; start_servers
        echo "服务端常驻中（Ctrl-C 退出）。日志：$LOG_DIR"
        wait
        ;;
    client)
        ready 17001 && ready 7002 || { echo "服务端没在跑，先跑 deck/start-dnf.sh servers"; exit 1; }
        boot_prefix; ensure_fallback_glyph; start_client
        ;;
    all)
        trap stop_servers EXIT; trap 'exit 130' INT; trap 'exit 143' TERM HUP
        boot_prefix; ensure_fallback_glyph; start_servers
        client_env
        # start_servers 把 cwd 切到了 local-run；客户端必须在自己的目录里跑，
        # 否则游戏报「安装文件发生错误(Init)」。
        cd "$CLIENT_DIR"
        run_client_exe
        ;;
    *) echo "用法: $0 [all|servers|client]"; exit 64 ;;
esac
