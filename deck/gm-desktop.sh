#!/usr/bin/env bash
# Open the packaged Windows GM console alongside an already-running DNF server.
set -euo pipefail

if [[ ${1:-} == --help ]]; then
    printf '用法: PROTON=/路径/GE-Proton bash %s [70CN-GM-Desktop.exe 路径]\n' "$0"
    printf '可选：COMPAT、DNF_HOME（与游戏条目一致），GM_EXE（默认 ~/DNF70/gm-tool/usable-tool/70CN-GM-Desktop.exe）。\n'
    printf '      GM_GAMESCOPE=0 不套 Gamescope；GM_WINDOW=宽x高 改虚拟显示尺寸（默认 1440x1040）。\n'
    exit 0
fi

umask 077
here=$(cd -- "$(dirname -- "$0")/.." && pwd)
log_dir=${XDG_STATE_HOME:-$HOME/.local/state}/dnf-gm-desktop
mkdir -p -- "$log_dir"
log=$log_dir/launch.log
: > "$log"
fail() { printf 'GM: %s\n' "$*" | tee -a "$log" >&2; exit 1; }
[[ $# -le 1 ]] || fail '只能指定一个 EXE 路径，见 --help。'

if [[ -e $here/current ]]; then
    default_home=$here/current
    default_compat=$here/state/compat
else
    default_home=$HOME/DNF70/DNF70-单机包
    default_compat=$HOME/DNF70/compat
fi
root=$(realpath -e -- "${DNF_HOME:-$default_home}") || fail '找不到游戏目录；DNF_HOME 必须和游戏条目一致。'
compat=$(realpath -e -- "${COMPAT:-$default_compat}") || fail '找不到 DNF 前缀；先启动游戏，或设置和游戏条目一致的 COMPAT。'
[[ -f $compat/pfx/system.reg ]] || fail '没有找到已经初始化的 DNF 前缀；不会为 GM 工具创建新前缀。'
# Require an explicit runner: opening an active prefix with a different Proton
# can break the shared wineserver or upgrade the prefix unexpectedly.
[[ -n ${PROTON:-} && -x $PROTON/proton ]] || fail '请把 PROTON 设为游戏条目正在使用的同一 Proton 目录。'
proton=$(realpath -e -- "$PROTON/proton") || fail '找不到 Proton 启动器。'
exe=$(realpath -e -- "${1:-${GM_EXE:-$HOME/DNF70/gm-tool/usable-tool/70CN-GM-Desktop.exe}}") ||
    fail '找不到 GM EXE；需要先解压完整的修复版工具包，见 docs/deck-gm-tool.md。'
[[ -f $exe && ${exe##*/} == 70CN-GM-Desktop.exe ]] || fail '请指定成品工具的 70CN-GM-Desktop.exe。'
[[ -f $root/Server-70s3a3/build/stable/DNF70-Channel-FG.exe &&
   -s $root/local-run/DNF70-batch-test-FG/TestTools/service.xml ]] ||
    fail '找不到这份整合包的 GM 通道；请先用原游戏条目启动服务端。'
for port in 7002 17001; do
    if ! ss -H -lnt "sport = :$port" | grep -F '127.0.0.1:' >/dev/null; then
        fail "本机服务端端口 $port 未就绪；先启动 DNF，不要从 GM 工具内启动服务端。"
    fi
done

export SteamAppId=0 SteamGameId=0
export STEAM_COMPAT_DATA_PATH=$compat
export STEAM_COMPAT_CLIENT_INSTALL_PATH=${STEAM_COMPAT_CLIENT_INSTALL_PATH:-$(dirname "$(dirname "$PROTON")")/..}
# Inherit no unrelated Steam shortcut prefix. Proton sets WINEPREFIX itself.
unset WINEPREFIX
export WINEARCH=${WINEARCH:-wow64} WINEDEBUG=${WINEDEBUG:--all}
export PROTON_LOG=${PROTON_LOG:-1} PROTON_LOG_DIR=$log_dir
if [[ ${WINED3D:-1} == 1 ]]; then export PROTON_USE_WINED3D=1; else unset PROTON_USE_WINED3D; fi

win_root=$(printf 'Z:%s' "$root" | tr '/' '\\')
{
    printf 'GM EXE: %s\nProton: %s\nCOMPAT: %s\n' "$exe" "$proton" "$compat"
    printf '首次设置：手动填整合包路径 %s，点「仅保存路径」。不要安装补丁。\n' "$win_root"
} | tee -a "$log"
cd -- "$(dirname "$exe")"
# 成品窗口是 1440x1040 的 WPF 固定布局。Deck 内屏只有 1280x800 时，窗口被摆到
# (-80,-120)，四周各裁掉 80/120 px，工具栏和右下按钮就点不到。给它一个 1440x1040
# 的虚拟显示，再等比例缩到屏幕；窗口在虚拟显示里会自己居中到 (0,0)。
#   GM_GAMESCOPE=0   关掉（自己拖窗口）
#   GM_WINDOW=宽x高  改虚拟显示尺寸（默认 1440x1040，即窗口自身尺寸）
gm_window=${GM_WINDOW:-1440x1040}
[[ $gm_window =~ ^[1-9][0-9]*x[1-9][0-9]*$ ]] || fail 'GM_WINDOW 必须为 宽x高（例如 1440x1040）'
# 取「Screen 0: ... current 1280 x 800」里的实际分辨率。
# 不能拿模式列表里带 * 的那行：Deck 的 gamescope Xwayland 会报成 800x1280（right 旋转），
# 那样会得到 -W 800 -H 1280，窗口反而被压成一小块。
screen=$(xrandr --current 2>/dev/null |
    sed -n 's/^Screen [0-9][0-9]*: .*current \([0-9][0-9]*\) x \([0-9][0-9]*\).*/\1x\2/p' | head -1)
[[ $screen =~ ^[1-9][0-9]*x[1-9][0-9]*$ ]] || screen=1280x800
scope=()
if [[ ${GM_GAMESCOPE:-1} != 0 ]] && command -v gamescope >/dev/null 2>&1; then
    scope=(gamescope --backend sdl -w "${gm_window%x*}" -h "${gm_window#*x}" \
        -W "${screen%x*}" -H "${screen#*x}" -S fit -r 60)
    [[ ${XDG_CURRENT_DESKTOP:-} == gamescope ]] && scope+=(-f)
    printf 'Gamescope: %s -> %s（虚拟显示里的窗口位置由应用自己居中）\n' "$gm_window" "$screen" | tee -a "$log"
else
    printf '提示：未经 Gamescope，1440x1040 的窗口在 %s 屏幕上会超出四周；建议 GM_GAMESCOPE=1。\n' "$screen" \
        | tee -a "$log" >&2
fi

# Direct Wine invocation via Proton's existing-prefix mode, not Steam's
# waitforexitandrun, which would wait on the running game's wineserver.
if ((${#scope[@]})); then
    # gamescope 要把 SDL 窗口建在宿主 X 上；内层 Wine 拿到的是它自己的 DISPLAY。
    exec env -u WAYLAND_DISPLAY SDL_VIDEODRIVER=x11 DISABLE_GAMESCOPE_WSI=1 \
        "${scope[@]}" -- "$proton" runinprefix "$exe" >>"$log" 2>&1
fi
exec "$proton" runinprefix "$exe" >>"$log" 2>&1
