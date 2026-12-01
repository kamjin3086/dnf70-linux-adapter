#!/usr/bin/bash
set -euo pipefail
umask 077
lab=$(cd -- "$(dirname -- "$0")" && pwd)
repo=$(cd -- "$lab/.." && pwd)
# 实验室直接跑版本包（current 软链），不再维护 wine-lab/runtime/game 那份 3.6 G 副本；
# 存档/日志在 state/<版本>，通过包内软链解析到容器里的 /state/<版本>
if [[ -e $repo/current ]]; then
    ver=$(basename "$(readlink -f "$repo/current")")
    game_mount=(--bind "$(readlink -f "$repo/current")" /work/game --bind "$repo/state/$ver" "/state/$ver")
else
    game_mount=()
fi
variant=${1:-valve}
render=${2:-software}
steam="$HOME/.local/share/Steam"
case $variant in
    valve) proton="$steam/steamapps/common/Proton 10.0" ;;
    ge) proton="$steam/compatibilitytools.d/GE-Proton11-14-x86_64" ;;
    *) exit 64 ;;
esac
case $render in
    software) gpu=(--setenv VK_ICD_FILENAMES /usr/share/vulkan/icd.d/lvp_icd.x86_64.json:/usr/share/vulkan/icd.d/lvp_icd.i686.json) ;;
    gpu)
        pci=$(readlink -f /sys/class/drm/renderD128/device)
        gpu=(--dir /dev/dri --dev-bind /dev/dri/renderD128 /dev/dri/renderD128
             --ro-bind /sys/class/drm /sys/class/drm --ro-bind /sys/dev/char /sys/dev/char --ro-bind "$pci" "$pci"
             --setenv VK_ICD_FILENAMES /usr/share/vulkan/icd.d/radeon_icd.x86_64.json:/usr/share/vulkan/icd.d/radeon_icd.i686.json)
        ;;
    *) exit 64 ;;
esac
mode=${3:-default}
base="$lab/proton/$variant-$render"
extra=()
if [[ $mode == *steamrt* ]]; then
    if [[ $variant == ge ]]; then runtime="$lab/steamrt4"; else runtime="$lab/sniper"; fi
    base+=-steamrt
    extra=(--bind "$runtime" /steamrt --ro-bind /etc/os-release /etc/os-release
           --ro-bind /etc/ld.so.cache /etc/ld.so.cache --ro-bind /etc/ld.so.cache /var/cache/ldconfig/ld.so.cache
           --ro-bind "$runtime/passwd" /etc/passwd --ro-bind "$runtime/group" /etc/group
           --setenv PRESSURE_VESSEL_FILESYSTEMS_RW /work:/proton:/test
           --setenv PRESSURE_VESSEL_FILESYSTEMS_RO /fake-steam)
fi
# HOST_X=<display> HOST_XAUTH=<cookie file> puts the window on the user's real
# desktop instead of the private Xvfb. KEEPALIVE=1 keeps the session alive after
# the calling shell exits, which is what an interactive or debug session needs.
dp=(--die-with-parent)
hostx=()
if [[ -n ${HOST_X:-} ]]; then
    dp=()
    hostx=(--bind /tmp/.X11-unix /tmp/.X11-unix
           --ro-bind "${HOST_XAUTH:?HOST_XAUTH is required with HOST_X}" /xauth
           --setenv HOST_X 1 --setenv DISPLAY "$HOST_X" --setenv XAUTHORITY /xauth)
elif [[ -n ${KEEPALIVE:-} ]]; then
    dp=()
fi
dur=${DUR:-60}
maxwait=${MAXWAIT:-60}
mkdir -p "$base"/{compat,home}
engine="$lab/proton/engine-$variant"
if [[ ! -x $engine/proton ]]; then
    staged=$(mktemp -d "$lab/proton/engine-$variant.XXXXXX")
    cp -a --reflink=auto "$proton/." "$staged/"
    mv -T -- "$staged" "$engine"
fi
exec bwrap --unshare-all "${dp[@]}" --new-session --cap-drop ALL --clearenv \
    --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
    --ro-bind /etc/fonts /etc/fonts --ro-bind /etc/alternatives /etc/alternatives \
    --hostname dnf-lab --ro-bind "$lab/hosts" /etc/hosts \
    --dev /dev --proc /proc --tmpfs /tmp "${gpu[@]}" "${extra[@]}" \
    --bind "$lab/runtime" /work --bind "$engine" /proton --bind "$base" /test \
    "${game_mount[@]}" \
    --ro-bind "$lab/proton-probe.sh" /probe.sh --ro-bind "$lab/asound-null.conf" /asound-null.conf --ro-bind "$lab/deps/wm" /wm --dir /fake-steam \
    "${hostx[@]}" \
    --ro-bind "$steam/linux32/steamclient.so" /fake-steam/linux32/steamclient.so \
    --ro-bind "$steam/linux64/steamclient.so" /fake-steam/linux64/steamclient.so \
    --dir /test/home/.steam --tmpfs /test/home/.steam \
    --symlink /fake-steam/linux32 /test/home/.steam/sdk32 \
    --symlink /fake-steam/linux64 /test/home/.steam/sdk64 \
    --setenv HOME /test/home --setenv HOST_HOME "$HOME" --setenv WINEPREFIX /work/prefix-clean \
    --setenv WINEARCH wow64 \
    --setenv PATH /usr/bin --setenv LANG C.UTF-8 --setenv DISPLAY "${HOST_X:-:91}" \
    --setenv STEAM_COMPAT_CLIENT_INSTALL_PATH /fake-steam --setenv STEAM_COMPAT_DATA_PATH /test/compat \
    --setenv DUR "$dur" --setenv MAXWAIT "$maxwait" \
    --setenv SteamAppId 0 --setenv SteamGameId 0 --setenv PROTON_LOG 1 --setenv PROTON_LOG_DIR /test \
    --setenv PROTON_NO_STEAMINPUT 1 --setenv DXVK_LOG_PATH /test --setenv PROTON_NO_ESYNC 1 \
    --chdir /work /usr/bin/bash /probe.sh ${@:3}
