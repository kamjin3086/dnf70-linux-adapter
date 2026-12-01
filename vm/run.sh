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
[[ -r $media ]] || { printf '读不到镜像: %s\n' "$media" >&2; exit 1; }
if [[ ! -e $disk && $1 == install ]]; then
    qemu-img create -f qcow2 "$disk" 64G
fi
[[ -f $disk ]] || { printf '请先安装 Windows。\n' >&2; exit 1; }
exec qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 6144 \
    -display gtk,gl=off -vga std -nic none -boot "$boot" \
    -drive "if=ide,index=0,format=qcow2,file=$disk" \
    -drive "if=ide,index=2,media=cdrom,readonly=on,format=raw,file=$media" \
    -audiodev pipewire,id=gameaudio \
    -device ich9-intel-hda -device hda-output,audiodev=gameaudio \
    -device qemu-xhci -device usb-tablet
