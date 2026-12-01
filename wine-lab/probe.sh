#!/usr/bin/bash
set -euo pipefail
mkdir -p "$HOME" /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix
wine_debug='-all,err+all'
export WINEDEBUG="$wine_debug"
Xvfb "$DISPLAY" -screen 0 1280x800x24 -nolisten tcp &
display_pid=$!
trap 'wineserver -k 2>/dev/null || true; kill "$display_pid" 2>/dev/null || true' EXIT
for ((i=0; i<100; i++)); do
    [[ -S /tmp/.X11-unix/X91 ]] && break
    sleep .05
done
[[ -S /tmp/.X11-unix/X91 ]]
[[ $(ip -o link show | wc -l) == 1 && -z $(ip route show default) && ! -e "$HOST_HOME" ]]  # 断言在隔离沙箱内
ip -br addr
if [[ ! -f $WINEPREFIX/drive_c/windows/syswow64/kernel32.dll ]]; then
    WINEDLLOVERRIDES='mscoree,mshtml=' wine wineboot -u
fi
if [[ ${1-} == init ]]; then exit; fi
if [[ ${1-} == mono ]]; then
    wine msiexec /i 'Z:\deps\wine-mono-11.3.0-x86.msi' /qn /l*v 'Z:\work\mono-install.log'
    wineserver -w
    test -d "$WINEPREFIX/drive_c/windows/mono"
    exit
fi
if [[ ${1-} == webview ]]; then
    timeout 100s wine 'Z:\deps\webview2-x64.exe' /silent /install &
    installer=$!
    sleep 15
    import -window root -strip /work/webview.png
    status=0
    wait "$installer" || status=$?
    echo "Installer exit: $status"
    find "$WINEPREFIX/drive_c" -iname 'msedgewebview2.exe' -print
    exit "$status"
fi
cd /work/game
if [[ ${1-} == launcher ]]; then
    if [[ ${2-} == software ]]; then
        export WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS='--disable-gpu'
    fi
    timeout 30s wine './70S3A3单机登陆器 v3.2-双开.exe' &
    launcher=$!
    sleep 12
    import -window root -strip /work/launcher.png
    wait "$launcher"
elif [[ ${1-} == server || ${1-} == game ]]; then
    cd local-run
    bin='Z:\work\game\Server-70s3a3\build\stable'
    timeout 70s wine "$bin\\DNF70-Channel-FG.exe" 'logs\wine-channel.log' --batch-store DNF70-batch-test-FG --interactive </dev/null &
    channel=$!
    timeout 70s wine "$bin\\DNF70-Entrance-FG.exe" 'logs\wine-entrance.log' --script-response "$bin\\DNF70-channel-info-CG.etc" 10 --test-port 17001 --interactive </dev/null &
    entrance=$!
    ready() { ss -H -lnt "sport = :$1" | grep -q .; }
    for ((i=0; i<25; i++)); do
        if ready 7002 && ready 17001; then break; fi
        if ! kill -0 "$channel" "$entrance" 2>/dev/null; then break; fi
        sleep 1
    done
    ss -lnt
    for f in logs/wine-{channel,entrance}.log; do [[ ! -f $f ]] || tail -8 "$f"; done
    ready 7002 && ready 17001 || exit 1
    if [[ $1 == server ]]; then exit; fi
    args=$(python3 -c 'import json; print(json.load(open("../launcher-config.json",encoding="utf-8-sig"))["launchArguments"])')
    cd ../地下城与勇士
    case ${2-} in
        desktop) command=(wine explorer /desktop=DNF,1024x768 ./DNF70_v50.exe "$args") ;;
        zh) export LANG=zh_CN.UTF-8; command=(wine ./DNF70_v50.exe "$args") ;;
        cdrive)
            target=$WINEPREFIX/drive_c/Games/DNF70
            mkdir -p "$target"
            if [[ ! -e $target/DNF70_v50.exe ]]; then cp -a --reflink=auto . "$target"; fi
            cd "$target"
            command=(wine 'C:\Games\DNF70\DNF70_v50.exe' "$args")
            ;;
        *) command=(wine ./DNF70_v50.exe "$args") ;;
    esac
    WINEDEBUG='-all,err+all,+winsock,+d3d' timeout 42s strace -f -s 220 -e trace=openat,connect -o /work/client-syscalls.log "${command[@]}" >/work/client-trace.log 2>&1 &
    client=$!
    for delay in 10 22; do
        sleep "$delay"
        import -window root -strip "/work/game-$delay.png"
        ss -nt
        ps -eo pid,stat,pcpu,comm | grep -Ei 'DNF|wineserver' || true
        tail -12 /work/client-trace.log
    done
    wait "$client"
else
    exit 64
fi
