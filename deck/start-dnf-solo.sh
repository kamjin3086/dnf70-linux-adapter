#!/usr/bin/env bash
# Steam Deck：用 1280×960 Wine 虚拟桌面运行 solo，再等比缩到内屏。
set -euo pipefail

here=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
version=v1.3-solo-20261202
bundle=$here/versions/$version
base=${XDG_DATA_HOME:-$HOME/.local/share}/dnf70
client_compat=$base/compat-solo-gamescope
server_compat=$base/compat-solo-server
steam=$HOME/.local/share/Steam
proton=${PROTON:-$steam/compatibilitytools.d/GE-Proton11-12-x86_64}
launcher=$here/deck/start-dnf.sh

fail() { echo "$*" >&2; exit 1; }
mkdir -p -- "$base" "$client_compat" "$here/state/$version/logs"
log=$(mktemp "$here/state/$version/logs/solo-launcher-$(date +%F_%H%M%S)-XXXXXX.log")
exec > >(tee -a "$log") 2>&1
echo "solo 日志：$log"

# 游戏模式下 Steam 给非 Steam 游戏分配了外层 Gamescope 的 XWayland DISPLAY。
# 让嵌套 Gamescope 的 SDL 窗口出现在这个 DISPLAY，上层 Steam 才能管理它。
desktop=${XDG_CURRENT_DESKTOP:-}
if [[ ${desktop,,} == gamescope || ${DESKTOP_SESSION:-} == gamescope* ]]; then
    [[ -n ${DISPLAY:-} ]] || fail 'Steam 游戏模式没有提供 DISPLAY，无法创建嵌套窗口。'
    echo "solo：Steam 游戏模式（实验），外层 DISPLAY=$DISPLAY"
    scope_env=(env -u WAYLAND_DISPLAY SDL_VIDEODRIVER=x11 DISABLE_GAMESCOPE_WSI=1)
    scope_output=(-W 1280 -H 800 -f)
    # 频道服需要一个显示来创建交互式控制台，但不能把控制台交给 Steam 当游戏窗口。
    server_scope=(env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY DISABLE_GAMESCOPE_WSI=1
                  gamescope --backend headless -w 800 -h 600 --)
elif [[ ${XDG_CURRENT_DESKTOP:-} == *KDE* && -n ${WAYLAND_DISPLAY:-} ]]; then
    echo 'solo：KDE 桌面模式'
    scope_env=(env -u DISPLAY -u XAUTHORITY SDL_VIDEODRIVER=wayland)
    scope_output=(-W 1024 -H 768)
    server_scope=()
else
    fail '需要 KDE Wayland 桌面模式或 Steam Gamescope 游戏模式。'
fi
[[ -x $proton/proton && -x $proton/files/bin/wineserver ]] || fail "找不到完整的 Proton：$proton（也可显式设置 PROTON）"
[[ -f $bundle/地下城与勇士/DNF70_v50.exe && -d $bundle/local-run ]] || fail "还没铺好 solo：$bundle"
for cmd in gamescope ss flock; do command -v "$cmd" >/dev/null || fail "缺少命令：$cmd"; done

exec 9>"$base/solo-launch.lock"
flock -n 9 || fail '已经有一个 solo 启动器在运行。'
ready() { [[ -n $(ss -Hlnt "sport = :$1") ]]; }
if ready 7002 || ready 17001; then fail '请先完全退出 v1.1 或其他 DNF，solo 使用同一对端口 7002/17001。'; fi

export STEAM_COMPAT_CLIENT_INSTALL_PATH=$steam
# 清掉可能从 Steam 启动选项继承的客户端参数，使用 solo 包自身的配置。
unset ARGS

# 只为独立的 solo 客户端前缀启用虚拟桌面，不改 KDE 显示设置或 v1.1 前缀。
reg() {
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY SteamAppId=0 SteamGameId=0 \
        STEAM_COMPAT_DATA_PATH="$client_compat" STEAM_COMPAT_CLIENT_INSTALL_PATH="$steam" \
        WINEARCH=wow64 WINEDEBUG=-all PROTON_LOG=0 "$proton/proton" runinprefix reg "$@"
}
if [[ ! -f $client_compat/.dnf70-solo-desktop-v1 || ! -f $client_compat/pfx/user.reg ]]; then
    reg add 'HKCU\Software\Wine\Explorer\Desktops' /v DNF70Solo /t REG_SZ /d 1280x960 /f
    reg add 'HKCU\Software\Wine\Explorer' /v Desktop /t REG_SZ /d DNF70Solo /f
    touch "$client_compat/.dnf70-solo-desktop-v1"
fi

# 客户端走 runinprefix，跳过了 Proton 建前缀时的那步字体软链，这个前缀一直没有任何字体，
# 文字只能用 Wine 自己的回退字形，比 v1.1 的前缀糊。这里补上，再用自己的 Windows 宋体。
# 但补上字体后，Micross 里那颗超宽的 U+FDFD 会回来，选角界面四个蓝按钮又会没字，
# 所以客户端的 FONT_FIX 必须保持 1（docs/proton-linux.md §7.5）。
ensure_client_fonts() {
    local fonts=$client_compat/pfx/drive_c/windows/Fonts f dir src
    mkdir -p -- "$fonts"
    if [[ ! -e $fonts/simsun.ttc ]]; then
        for dir in "$proton/files/share/fonts" "$proton/files/share/wine/fonts"; do
            for f in "$dir"/*.ttf "$dir"/*.ttc; do
                if [[ -f $f ]]; then ln -sfn "$f" "$fonts/${f##*/}"; fi
            done
        done
        echo 'solo：已补齐 Proton 字体软链'
    fi
    src=${DNF_SIMSUN:-$here/state/compat/pfx/drive_c/windows/Fonts/simsun.ttc}
    if [[ -d $client_compat/dnf-native-simsun ]]; then return 0; fi
    if [[ ! -f $src ]]; then
        echo "提示：没找到自己的 Windows 宋体（可用 DNF_SIMSUN=… 指定），按 Proton 自带宋体运行" >&2
        return 0
    fi
    python3 "$here/tools/prefix-native-simsun.py" --compat "$client_compat" apply "$src" || \
        echo '提示：宋体没装上，游戏照常启动，字体仍用 Proton 自带那份' >&2
    return 0
}
ensure_client_fonts

cleanup() {
    if [[ -n ${scope_pid:-} ]]; then kill "$scope_pid" 2>/dev/null || true; fi
    if [[ -n ${scope_pid:-} || ${client_started:-0} == 1 ]]; then
        WINEPREFIX="$client_compat/pfx" "$proton/files/bin/wineserver" -k 2>/dev/null || true
        WINEPREFIX="$client_compat/pfx" "$proton/files/bin/wineserver" -w 2>/dev/null || true
    fi
    if [[ -n ${servers_pid:-} ]]; then
        kill "$servers_pid" 2>/dev/null || true
        if ((${#server_scope[@]})); then
            # 此时 PID 属于无窗口的 Gamescope，而不是服务端启动脚本。
            WINEPREFIX="$server_compat/pfx" "$proton/files/bin/wineserver" -k 2>/dev/null || true
            WINEPREFIX="$server_compat/pfx" "$proton/files/bin/wineserver" -w 2>/dev/null || true
        fi
        wait "$servers_pid" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

"${server_scope[@]}" env DNF_HOME="$bundle" PROTON="$proton" COMPAT="$server_compat" SERVER_WINE=proton \
    GAMESCOPE=0 PROTON_ENABLE_WAYLAND=0 bash "$launcher" servers 9>&- &
servers_pid=$!
for ((i=0; i<90; i++)); do
    kill -0 "$servers_pid" 2>/dev/null || fail "solo 服务端启动失败，见 $log"
    if ready 7002 && ready 17001; then break; fi
    sleep 1
done
ready 7002 && ready 17001 || fail "solo 服务端未就绪，见 $log"

"${scope_env[@]}" gamescope --backend sdl -w 1280 -h 960 "${scope_output[@]}" -S fit -r 60 -- \
    env DNF_HOME="$bundle" PROTON="$proton" COMPAT="$client_compat" \
    GAMESCOPE=0 PROTON_ENABLE_WAYLAND=0 WINED3D=1 FONT_FIX=1 bash "$launcher" client 9>&- &
scope_pid=$!
client_started=1
status=0
wait "$scope_pid" || status=$?
scope_pid=
echo "solo：Gamescope 退出（状态 $status）"
exit "$status"
