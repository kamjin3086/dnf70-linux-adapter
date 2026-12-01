#!/usr/bin/bash
set -euo pipefail
lab=$(cd -- "$(dirname -- "$0")" && pwd)
repo=$(cd -- "$lab/.." && pwd)
if [[ -e $repo/current ]]; then
    game_mount=(--bind "$(readlink -f "$repo/current")" /work/game)
else
    game_mount=()
fi
exec bwrap --unshare-all --die-with-parent --new-session --cap-drop ALL --clearenv \
    --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
    --ro-bind /etc/fonts /etc/fonts --ro-bind /etc/alternatives /etc/alternatives \
    --hostname dnf-lab --ro-bind "$lab/hosts" /etc/hosts \
    --dev /dev --proc /proc --tmpfs /tmp \
    --bind "$lab/runtime" /work --ro-bind "$lab/deps" /deps \
    "${game_mount[@]}" \
    --ro-bind "$lab/probe.sh" /probe.sh \
    --setenv HOME /work/home --setenv HOST_HOME "$HOME" --setenv WINEPREFIX /work/prefix-clean --setenv WINEARCH wow64 \
    --setenv PATH /usr/bin --setenv LANG C.UTF-8 --setenv DISPLAY :91 \
    --setenv LIBGL_ALWAYS_SOFTWARE 1 --chdir /work \
    /usr/bin/bash /probe.sh "$@"
