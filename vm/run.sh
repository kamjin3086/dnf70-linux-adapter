#!/usr/bin/bash
set -euo pipefail
umask 077
here=$(cd -- "$(dirname -- "$0")" && pwd)
disk=$here/win10.qcow2
case ${1-} in
    install)
        media=${2:-$HOME/下载/zh-cn_windows_10_consumer_editions_version_22h2_updated_oct_2025_x64_dvd_38efd00d.iso}
        boot=order=c,once=d,menu=on
        ;;
    play)
        media=$here/../media/DNF70-v1.1.iso
        boot=order=c,menu=on
        ;;
    runtime)
        media=$here/../media/DNF70-runtime.iso
        boot=order=c,menu=on
        ;;
    *) printf '用法: bash %s install [Windows ISO] | play | runtime\n' "$0" >&2; exit 64 ;;
esac

# Default to outbound NAT. Use VM_NET=off for isolated reference runs.
case ${VM_NET:-user} in
    user) net=(-nic user,model=e1000e) ;;
    off) net=(-nic none) ;;
    *) printf 'VM_NET 必须是 user（默认，NAT 联网）或 off（离线）。\n' >&2; exit 64 ;;
esac

# GTK's host-side OpenGL display avoids audio stutter when the window is scaled.
# This does not change the guest's VGA device. Set VM_DISPLAY=gtk to fall back.
case ${VM_DISPLAY:-gtk-gl} in
    gtk-gl) display=gtk,gl=on ;;
    gtk) display=gtk,gl=off ;;
    sdl) display=sdl,gl=off ;;
    *) printf 'VM_DISPLAY 必须是 gtk-gl（默认）、gtk 或 sdl。\n' >&2; exit 64 ;;
esac

# Request extra audio headroom. Set 0 to use QEMU's original default again.
latency_ms=${VM_AUDIO_LATENCY_MS:-30}
[[ $latency_ms =~ ^(0|[1-9][0-9]{0,2})$ ]] || {
    printf 'VM_AUDIO_LATENCY_MS 必须是 0–999 的整数（毫秒；0 使用 QEMU 默认值）。\n' >&2; exit 64;
}
audio=pipewire,id=gameaudio
if ((latency_ms > 0)); then
    audio+=",out.latency=$((latency_ms * 1000))"
fi

[[ -r $media ]] || { printf '读不到镜像: %s\n' "$media" >&2; exit 1; }
if [[ ! -e $disk && $1 == install ]]; then
    qemu-img create -f qcow2 "$disk" 64G
fi
[[ -f $disk ]] || { printf '请先安装 Windows。\n' >&2; exit 1; }
exec qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 6144 \
    -display "$display" -vga std "${net[@]}" -boot "$boot" \
    -drive "if=ide,index=0,format=qcow2,file=$disk" \
    -drive "if=ide,index=2,media=cdrom,readonly=on,format=raw,file=$media" \
    -audiodev "$audio" \
    -device ich9-intel-hda -device hda-output,audiodev=gameaudio \
    -device qemu-xhci -device usb-tablet
