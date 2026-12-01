#!/usr/bin/bash
set -euo pipefail
mkdir -p /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix 2>/dev/null || true  # the host display dir is root-owned
if [[ ${1:-} == dbg-help ]]; then
    shift
    python3 /proton/proton runinprefix winedbg.exe "$@" > /test/dbg-help.txt 2>&1
    echo "=== dbg-help.txt ==="; cat /test/dbg-help.txt
    echo "=== steam-0.log tail ==="; tail -40 /test/steam-0.log
    exit 0
fi
export WINEDEBUG='-all,err+all'
# Log when the X server goes away: the client dies of a libX11 fatal IO error
# (exit(1)) if the display disappears under it, which previously looked like the
# client quitting on its own.
if [[ -z ${HOST_X:-} ]]; then
( Xvfb "$DISPLAY" -screen 0 1280x800x24 -nolisten tcp
  echo "XVFB EXITED rc=$? at $(date +%T)" ) &
xvfb_pid=$!
display_pid=$!
fi
trap 'wineserver -k 2>/dev/null || true; kill "${display_pid:-}" 2>/dev/null || true' EXIT
if [[ -z ${HOST_X:-} ]]; then
    for ((i=0; i<100; i++)); do
        [[ -S /tmp/.X11-unix/X91 ]] && break
        sleep .05
    done
    [[ -S /tmp/.X11-unix/X91 ]]
fi
if [[ $1 == *openbox* ]]; then
    XDG_DATA_DIRS=/wm/usr/share:/usr/share LD_LIBRARY_PATH=/wm/usr/lib64 /wm/usr/bin/openbox --config-file /wm/etc/xdg/openbox/rc.xml >/test/openbox.log 2>&1 &
    wm=$!
    for ((i=0; i<100; i++)); do
        if xprop -root _NET_SUPPORTING_WM_CHECK | grep -q '0x'; then break; fi
        sleep .05
    done
    kill -0 "$wm"
    xprop -root _NET_SUPPORTING_WM_CHECK | grep '0x'
fi
[[ $(ip -o link show | wc -l) == 1 && -z $(ip route show default) && ! -e "$HOST_HOME" ]]  # 断言在隔离沙箱内
ip -br addr
vulkaninfo --summary 2>/dev/null | grep -E 'deviceName|driverName' || true
printf 'Proton build: '; head -1 /proton/version
cd /work/game/local-run
bin='Z:\work\game\Server-70s3a3\build\stable'
# The Windows launcher keeps the server console's stdin open. With </dev/null the
# interactive console reader hits EOF at once, and the channel server then sits in
# Wine's idle loop forever: the client's connect lands in the kernel accept queue
# and its first frame is read, but .NET never runs the session handler, so no
# CONNECTION_ACCEPTED and no init frame are logged. Hold stdin open instead.
tail -f /dev/null | wine "$bin\\DNF70-Channel-FG.exe" 'logs\proton-channel.log' --batch-store DNF70-batch-test-FG --interactive &
channel=$!
wine "$bin\\DNF70-Entrance-FG.exe" 'logs\proton-entrance.log' --script-response "Z:\work\game\Server-70s3a3\data\DNF70-channel-info-CG.etc" 10 --test-port 17001 --interactive </dev/null &
entrance=$!
ready() { ss -H -lnt "sport = :$1" | grep -q .; }
for ((i=0; i<25; i++)); do
    if ready 7002 && ready 17001; then break; fi
    if ! kill -0 "$channel" "$entrance" 2>/dev/null; then break; fi
    sleep 1
done
ss -lnt
if ! ready 7002 || ! ready 17001; then exit 1; fi
args=$(python3 -c 'import json; print(json.load(open("../launcher-config.json",encoding="utf-8-sig"))["launchArguments"])')
cd ../地下城与勇士
case $1 in
    default) WINEDEBUG='-all,err+all,+winsock' ;;
    *-net) WINEDEBUG='-all,err+all,+timestamp,+tid,+pid,+winsock,+seh,+process,+msg,+dnsapi,+wininet,+winhttp,+sync' ;;
    *-quiet) WINEDEBUG='-all' ;;
    *-relay) WINEDEBUG='-all,relay,+timestamp,+pid,tid' ;;
    *-aud) WINEDEBUG='-all' ;;
    *-dbg) WINEDEBUG='-all' ;;
    *-gdb) WINEDEBUG='-all' ;;
    *-town) WINEDEBUG='-all' ;;
    *clickfile) WINEDEBUG='-all' ;;
    steamrt|dismiss-steamrt|dismiss-steamrt-wined3d|dismiss-steamrt-openbox|dismiss-steamrt-files*) WINEDEBUG='-all,err+all,+timestamp,+tid,+pid,+winsock,+seh,+process,+msg' ;;
    trace) WINEDEBUG='-all,err+all,+winsock,+loaddll,+d3d9,+win,+msg,+sync' ;;
    relay|dismiss-relay|dismiss-wm*) WINEDEBUG='-all,err+all,+timestamp,+tid,+pid,+winsock,+relay,+loaddll,+seh,+process' ;;
    wined3d) export PROTON_USE_WINED3D=1; WINEDEBUG='-all,err+all,+winsock,+loaddll,+d3d9';;
    dismiss|dismiss-audio) WINEDEBUG='-all,err+all,+winsock,+loaddll,+d3d9,+msg,+mmdevapi';;
    *) exit 64 ;;
esac
export WINEDEBUG
if [[ $1 == *wined3d* ]]; then export PROTON_USE_WINED3D=1; fi
if [[ $1 == dismiss-audio ]]; then
    export ALSA_CONFIG_PATH=/asound-null.conf
    export WINEDLLOVERRIDES='winepulse.drv='
fi
client_dir=$PWD
if [[ $1 == dismiss-steamrt-files-ascii* ]]; then
    client_dir=$STEAM_COMPAT_DATA_PATH/pfx/drive_c/Games/DNF70
    if [[ ! -e $client_dir ]]; then mkdir -p "${client_dir%/*}"; cp -a --reflink=auto "$PWD" "$client_dir"; fi
    cd "$client_dir"
fi
cp_args=("$PWD/DNF70_v50.exe" "$args")
if [[ $1 == *relay || $1 == dismiss-wm* ]]; then
    WINEDEBUG=-all python3 /proton/proton runinprefix reg.exe add 'HKCU\Software\Wine\Debug' /v RelayInclude /t REG_SZ /d 'user32.SendMessageA;user32.SendMessageW;user32.SendMessageTimeoutA;user32.SendMessageTimeoutW;user32.FindWindowA;user32.FindWindowW;user32.FindWindowExA;user32.FindWindowExW;user32.CreateWindowExA;user32.CreateWindowExW;kernel32.WaitForSingleObject;kernelbase.WaitForSingleObjectEx;ws2_32.WSAStartup;kernel32.ExitProcess;kernelbase.ExitProcess;ntdll.RtlExitUserProcess;kernel32.TerminateProcess;kernelbase.TerminateProcess;user32.MessageBoxA;user32.MessageBoxW;user32.MessageBoxExA;user32.MessageBoxExW;d3d9.Direct3DCreate9' /f
    ulimit -f 32768
fi
xclick() {
    # Input only to the private Xvfb; its 1280x800 screen matches the captures.
    python3 - "$1" "$2" <<'PYEOF'
import ctypes as c, sys
x, xt = c.CDLL('libX11.so.6'), c.CDLL('libXtst.so.6')
x.XOpenDisplay.restype = c.c_void_p
display = c.c_void_p(x.XOpenDisplay(None))
assert display.value
import time
assert xt.XTestFakeMotionEvent(display, 0, int(sys.argv[1]), int(sys.argv[2]), 0)
x.XSync(display, 0)
time.sleep(0.05)
# Press and release have to be separated by real time: sent back to back they
# land inside one poll of the client's input loop and the click is dropped.
assert xt.XTestFakeButtonEvent(display, 1, 1, 0)
x.XSync(display, 0)
time.sleep(0.15)
assert xt.XTestFakeButtonEvent(display, 1, 0, 0)
x.XSync(display, 0)
PYEOF
}

xmove() {
    python3 - "$1" "$2" <<'PYEOF'
import ctypes as c, sys
x, xt = c.CDLL('libX11.so.6'), c.CDLL('libXtst.so.6')
x.XOpenDisplay.restype = c.c_void_p
display = c.c_void_p(x.XOpenDisplay(None))
assert display.value
assert xt.XTestFakeMotionEvent(display, 0, int(sys.argv[1]), int(sys.argv[2]), 0)
x.XSync(display, 0)
PYEOF
}

xkey() {
    python3 - "$1" <<'PYEOF'
import ctypes as c, sys
x, xt = c.CDLL('libX11.so.6'), c.CDLL('libXtst.so.6')
x.XOpenDisplay.restype = c.c_void_p
x.XStringToKeysym.restype = c.c_ulong
x.XKeysymToKeycode.restype = c.c_ubyte
display = c.c_void_p(x.XOpenDisplay(None))
assert display.value
code = x.XKeysymToKeycode(display, x.XStringToKeysym(sys.argv[1].encode()))
assert code
for state in (1, 0):
    assert xt.XTestFakeKeyEvent(display, code, state, 0)
x.XSync(display, 0)
PYEOF
}

# Move first and let the client render the hover state, then press: DNF's UI
# ignores a button event that arrives in the same batch as the pointer warp.
xhoverclick() { xmove "$1" "$2"; sleep 0.4; xclick "$1" "$2"; }

dismiss_tray_menu() { xclick 450 350; }

if [[ $1 == *steamrt* ]]; then
    if [[ $1 == *-aud || $1 == *-aud-* || $1 == *-aud* ]]; then
        # The container has no sound card and no Pulse socket, so Wine's dsound
        # finds no device (ALSA spams "cannot find card '0'"). Give it a null
        # device instead and keep winepulse out of the picture, then see whether
        # the client still bails out at the same spot.
        cat > /test/asound-null.conf <<'ALSACFG'
pcm.!default {
    type null
}
ctl.!default {
    type null
}
ALSACFG
        export HOST_AUDIO_NULL=1
    fi
    if [[ $1 == *-relay ]]; then
        # Narrow relay tracing to the exit paths only, so the log stays readable.
        /steamrt/run -- /usr/bin/bash -ec "WINEDEBUG=-all /proton/proton runinprefix reg.exe add 'HKCU\\Software\\Wine\\Debug' /v RelayInclude /t REG_SZ /d 'kernel32.ExitProcess;kernelbase.ExitProcess;ntdll.RtlExitUserProcess;kernel32.TerminateProcess;user32.MessageBoxW;user32.EndDialog' /f"
    fi
    if [[ $1 == *-zh || $1 == *-net || $1 == *-relay ]]; then
        export LOCPATH=/test/locales
        mkdir -p "$LOCPATH"
        if [[ ! -s $LOCPATH/zh_CN.UTF-8/LC_CTYPE ]]; then
            i18n=(/steamrt/*_platform_*/files/share/i18n)
            [[ -d /test/i18n-src/locales ]] || cp -a --reflink=auto "${i18n[0]}" /test/i18n-src
            gzip -dc /test/i18n-src/charmaps/UTF-8.gz > /test/i18n-src/charmaps/UTF-8
            /steamrt/run -- /usr/bin/env I18NPATH=/test/i18n-src localedef --no-archive -i /test/i18n-src/locales/zh_CN -f /test/i18n-src/charmaps/UTF-8 "$LOCPATH/zh_CN.UTF-8"
        fi
        export LANG=zh_CN.UTF-8 HOST_LC_ALL=zh_CN.UTF-8
        /steamrt/run -- /usr/bin/bash -ec 'export LOCPATH=/test/locales LC_ALL=zh_CN.UTF-8; locale charmap; WINEDEBUG=-all /proton/proton runinprefix wineboot -u; WINEDEBUG=-all /proton/proton runinprefix /test/acp-check.exe'; grep -x 'Win32 GetACP: 936' /test/acp-result.txt
        if [[ $1 == *-net ]]; then
            # The client blocks ~29 s on a DNS lookup that can never be answered in
            # this netns. Point WinINet at a refused local port so it fails fast
            # instead, which is what an offline Windows box does.
            is='HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
            /steamrt/run -- /usr/bin/bash -ec "WINEDEBUG=-all /proton/proton runinprefix reg.exe add '$is' /v ProxyEnable /t REG_DWORD /d 1 /f; WINEDEBUG=-all /proton/proton runinprefix reg.exe add '$is' /v ProxyServer /t REG_SZ /d '127.0.0.1:9' /f"
        fi
    fi
    dur=${DUR:-150}
    ffmpeg -hide_banner -loglevel warning -y -f x11grab -framerate 24 -video_size 1280x800 -i "$DISPLAY" -t "$dur" -an -c:v libx264 -threads 2 -preset ultrafast /test/launch-steamrt.mp4 >/test/record.log 2>&1 &
    recorder=$!
    run_cmd=(/steamrt/run -- /usr/bin/bash -c 'grep PRETTY_NAME /etc/os-release; if [[ ${HOST_LC_ALL-} == zh_CN.UTF-8 ]]; then export LOCPATH=/test/locales LC_ALL=zh_CN.UTF-8; fi; if [[ -n ${HOST_AUDIO_NULL-} ]]; then export ALSA_CONFIG_PATH=/test/asound-null.conf WINEDLLOVERRIDES=winepulse.drv=; fi; exec /usr/bin/python3 /proton/proton run "$@"' steamrt "${cp_args[@]}")
    if [[ $1 == *-quiet* || $1 == *-relay* || $1 == *-aud* ]]; then
        # No strace, no Wine debug channels: tracing slows the asset load enough
        # that the client's own ~30 s watchdog can kill it before it dials the server.
        timeout "$((dur + 20))s" "${run_cmd[@]}" >/test/client-quiet.log 2>&1 &
    elif [[ $1 == *-clickfile ]]; then
        # Interactive driver: this script writes clicks that are read out of
        # /test/click.txt, so the session can be steered from outside while it
        # runs ("x y" per line, "key Return", "shot"). Each change is consumed
        # and followed by a fresh screenshot.
        timeout "$((dur + 60))s" "${run_cmd[@]}" >/test/client-quiet.log 2>&1 &
        ( while sleep 0.5; do
            printf '%s ' "$(date +%T)"
            { ss -H -tn 2>/dev/null | grep -E '17001|7002' | tr '\n' ';'; } || true
            pgrep -x DNF70_v50.exe >/dev/null && printf ' game=alive' || printf ' game=gone'
            printf '\n'
          done ) >/test/town-net.log 2>&1 &
        sleep 12; dismiss_tray_menu
        : >/test/click.txt
        last=$(stat -c %Y /test/click.txt 2>/dev/null || echo 0)
        t=0
        while ((t < dur)); do
            sleep 2
            t=$((t + 2))
            cur=$(stat -c %Y /test/click.txt 2>/dev/null || echo "$last")
            if [[ $cur != "$last" ]]; then
                last=$cur
                while read -r a b _; do
                    case $a in
                        key) xkey "$b" ;;
                        shot) import -window root -strip /test/shot.png ;;
                        *) [[ -n ${b:-} ]] && xhoverclick "$a" "$b" ;;
                    esac
                done </test/click.txt
                : >/test/click.txt
                sleep 2
                import -window root -strip /test/after-click.png
            fi
            if ((t % 20 == 0)); then
                import -window root -strip "/test/shot-$t.png" 2>/dev/null || true
            fi
        done
    elif [[ $1 == *-town* ]]; then
        # WineD3D gets the client to "select channel". Click the recommended
        # channel card and then the start button to reach the channel server.
        timeout "$((dur + 60))s" "${run_cmd[@]}" >/test/client-quiet.log 2>&1 &
        ( while sleep 0.5; do
            printf '%s ' "$(date +%T)"
            { ss -H -tn 2>/dev/null | grep -E '17001|7002' | tr '\n' ';'; } || true
            pgrep -x DNF70_v50.exe >/dev/null && printf ' game=alive' || printf ' game=gone'
            printf '\n'
          done ) >/test/town-net.log 2>&1 &
        if [[ -n ${HOST_X:-} ]]; then
            # Visible session: the tray-menu popup still blocks the client before
            # it maps its window, so clear it, then leave the mouse to the user.
            sleep 12; dismiss_tray_menu
            for ((t = 20; t < dur; t += 20)); do
                sleep 20
                import -window root -strip "/test/host-$t.png" 2>/dev/null || true
            done
        else
        sleep 10; dismiss_tray_menu
        sleep 35; import -window root -strip "/test/town-45.png"
        xhoverclick 222 217
        sleep 3;   xhoverclick 396 546
        sleep 25;  import -window root -strip "/test/town-75.png"
        xhoverclick 396 546
        sleep 25;  import -window root -strip "/test/town-100.png"
        xhoverclick 396 546
        sleep 30;  import -window root -strip "/test/town-130.png"
        sleep 30;  import -window root -strip "/test/town-160.png"
        fi

        # WineDbg in GE-Proton has no debug symbols and rejects "module.Func"
        # names; its attach-mode breakpoints also got disabled right after
        # "continue". gdb with raw addresses (module base from /proc/<pid>/maps
        # plus export RVAs read from the prefix PE files) is more reliable.
        cat > /test/gdb-supervise.sh <<'GBD'
#!/usr/bin/bash
lp=; k32=; kb=; nt=
# Re-resolve the pid every pass: a transient match (the preloader that is about
# to exec) disappears before its maps can be read.
for _ in $(seq 600); do
    for cand in $(pgrep -x DNF70_v50.exe); do
        [[ -e /proc/$cand/maps ]] || continue
        m=$(cat "/proc/$cand/maps" 2>&1 | tr -s ' ')
        k32=$(printf '%s\n' "$m" | awk '/kernel32\.dll$/ {print $1; exit}' | cut -d- -f1)
        kb=$(printf '%s\n' "$m" | awk '/kernelbase\.dll$/ {print $1; exit}' | cut -d- -f1)
        nt=$(printf '%s\n' "$m" | awk '/ntdll[^.]*\.dll$/ {print $1; exit}' | cut -d- -f1)
        if [[ -n $k32 && -n $kb ]]; then lp=$cand; break; fi
    done
    [[ -n $lp ]] && break
    sleep 0.25
done
echo "linux pid=$lp"
echo "---- maps sample ----"
printf '%s\n' "$m" | grep -iE 'kernel32|kernelbase|ntdll' | head -8
printf '%s\n' "$m" | head -4
echo "---- end sample ----"
echo "marker k32=$k32 kb=$kb nt=$nt"
# gdb reads the PE export tables of the Wine modules, so the process-end entry
# points can be named directly. Wine uses SIGUSR1/SIGRTMIN internally, so they
# must not stop the session (see Wine's own wine.gdb).
cmds=( -ex 'set architecture i386' -ex 'set confirm off'
       -ex 'handle SIGSEGV nostop noprint pass'
       -ex 'handle SIGUSR1 nostop noprint pass'
       -ex 'handle SIGUSR2 nostop noprint pass'
       -ex 'handle SIG32 nostop noprint pass'
       -ex 'handle SIG33 nostop noprint pass'
       -ex 'handle SIG34 nostop noprint pass'
       -ex 'handle SIGPIPE nostop noprint pass'
       -ex 'break RtlExitUserProcess'
       -ex 'break NtTerminateProcess'
       -ex 'break ExitProcess'
       -ex 'break TerminateProcess'
       -ex 'break exit'
       -ex 'break abort' )
if [[ -n $nt ]]; then
    for pair in 'NtTerminateProcess:0xd384' 'RtlExitUserProcess:0x22540'; do
        addr=$(printf '0x%x' $(( 0x$nt + ${pair##*:} )))
        echo "address ntdll-${pair%%:*}=$addr"
        cmds+=( -ex "x/2i $addr" -ex "break *$addr" )
    done
fi
( for _ in $(seq 400); do
    printf '%s xvfb=%s game=%s\n' "$(date +%T.%N | cut -c1-12)" "$(pgrep -xc Xvfb)" "$(pgrep -xc DNF70_v50.exe)"
    sleep 0.5
  done ) >/test/gdb-alive.log 2>&1 &
echo "gdb $(gdb --version | head -1)"
gdb -q -p "$lp" -batch "${cmds[@]}" \
    -ex 'info breakpoints' -ex 'continue' \
    -ex 'echo \n====BACKTRACE====\n' -ex 'bt 30' \
    -ex 'info registers eip esp eax ebx ecx edx ebp' -ex 'x/8i $eip' \
    -ex 'detach' 2>&1
GBD
        dnis='HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        /steamrt/run -- /usr/bin/bash -ec "WINEDEBUG=-all /proton/proton runinprefix reg.exe add '$dnis' /v ProxyEnable /t REG_DWORD /d 0 /f" >/test/gdb-pre.log 2>&1 || true
        timeout "$((dur + 120))s" "${run_cmd[@]}" >/test/client-quiet.log 2>&1 &
        ( sleep 10; dismiss_tray_menu ) >/test/gdb-dismiss.log 2>&1 &
        timeout "$((dur + 120))s" /usr/bin/bash /test/gdb-supervise.sh >/test/gdb.log 2>&1

    elif [[ $1 == *-dbg* ]]; then
        # The client leaves no exception and no log line behind, so the caller of
        # the exit is the only clue left. Restore the slow DNS path to buy time,
        # then attach WineDbg to the running client and catch the exit call.
        cat > /test/dbg-supervise.sh <<'SUP'
#!/usr/bin/bash
# GE-Proton ships no debug symbols, so WineDbg cannot resolve "module.Func"
# names ("No symbols found"). Export RVAs read out of the prefix PE files on
# the host are combined with the runtime module bases instead.
#   syswow64/kernel32.dll  ExitProcess     +0xc3c8   TerminateProcess +0xf028
#   syswow64/kernelbase.dll ExitProcess    +0xd6667
#   syswow64/ntdll.dll     RtlExitUserProcess +0x22540
export PROTON_LOG=
# wait for the client, then look up its wine pid as fast as possible
for _ in $(seq 60); do
    ps -eo comm 2>/dev/null | grep -qx 'DNF70_v50.exe' && break
    sleep 0.5
done
pid=
for _ in $(seq 5); do
    pid=$(WINEDEBUG=-all /usr/bin/python3 /proton/proton runinprefix tasklist.exe /fi 'IMAGENAME eq DNF70_v50.exe' /nh /fo csv 2>/dev/null | tr -d '"' | awk -F, 'tolower($1) ~ /v50/ {print $2}' | head -1)
    [[ -n $pid ]] && break
    sleep 1
done
echo "wpid=$pid"
rm -f /test/dbg.in
mkfifo /test/dbg.in
{
    printf 'info share\n'
    k32=; kb=; nt=
    for _ in $(seq 60); do
        k32=$(grep -aE '^PE-Wine [0-9a-f]+-[0-9a-f]+ +[A-Za-z]+ +kernel32$' /test/dbg.log | head -1 | awk '{print $2}' | cut -d- -f1)
        kb=$(grep -aE '^PE-Wine [0-9a-f]+-[0-9a-f]+ +[A-Za-z]+ +kernelbase$' /test/dbg.log | head -1 | awk '{print $2}' | cut -d- -f1)
        nt=$(grep -aE '^PE-Wine [0-9a-f]+-[0-9a-f]+ +[A-Za-z]+ +ntdll$' /test/dbg.log | head -1 | awk '{print $2}' | cut -d- -f1)
        [[ -n $k32 && -n $kb && -n $nt ]] && break
        sleep 0.5
    done
    echo "marker k32=$k32 kb=$kb nt=$nt"
    if [[ -n $k32 && -n $kb && -n $nt ]]; then
        # Every process end goes through ntdll NtTerminateProcess, so break on
        # all the entry points that can reach it: ExitProcess (kernel32 thunk and
        # the kernelbase implementation), TerminateProcess, and the raw syscalls.
        a1=$(( 0x$k32 + 0xc3c8 )); a2=$(( 0x$kb + 0xd6667 ))
        a3=$(( 0x$k32 + 0xf028 )); a4=$(( 0x$kb + 0x67d40 ))
        a5=$(( 0x$nt + 0xd384 )); a6=$(( 0x$nt + 0x22540 ))
        printf 'break *0x%x\nbreak *0x%x\nbreak *0x%x\nbreak *0x%x\nbreak *0x%x\nbreak *0x%x\n' \
            $a1 $a2 $a3 $a4 $a5 $a6
        printf 'x/1i *0x%x\nx/1i *0x%x\nx/1i *0x%x\n' $a5 $a6 $a2
    fi
    printf 'info break\ncontinue\n'
    sleep 150
    printf 'echo ====BACKTRACE====\nbt 24\ninfo registers\nquit\n'
} > /test/dbg.in &
WINEDEBUG=-all /usr/bin/python3 /proton/proton runinprefix winedbg.exe "$pid" < /test/dbg.in
SUP
        # Restore the slow DNS path first: the ~29 s stall is the window the
        # debugger needs to attach and set its breakpoints. Doing the registry
        # write while the client is booting races the prefix, so it happens here.
        dnis='HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        /steamrt/run -- /usr/bin/bash -ec "WINEDEBUG=-all /proton/proton runinprefix reg.exe add '$dnis' /v ProxyEnable /t REG_DWORD /d 0 /f" >/test/dbg-pre.log 2>&1
        timeout "$((dur + 120))s" "${run_cmd[@]}" >/test/client-quiet.log 2>&1 &
        # The client blocks on a tray-menu SendMessage early on, so it has to be
        # dismissed even though the usual monitor loop has not started yet.
        ( sleep 10; dismiss_tray_menu ) >/test/dbg-dismiss.log 2>&1 &
        timeout "$((dur + 120))s" /usr/bin/bash /test/dbg-supervise.sh >/test/dbg.log 2>&1
    else
        trace=(-k --stack-trace-frame-limit=12 -e trace=execve,exit_group)
        if [[ $1 == *-files* ]]; then trace=(-s 320 -yy -e trace=openat,chdir,execve,connect,exit_group); fi
        timeout "$((dur + 20))s" strace -f -tt "${trace[@]}" -o /test/process-steamrt.log "${run_cmd[@]}" &
    fi
elif [[ $1 == dismiss-wm* ]]; then
    ffmpeg -hide_banner -loglevel warning -y -f x11grab -framerate 20 -video_size 1280x800 -i "$DISPLAY" -t 18 -an -c:v libx264 -threads 2 -preset ultrafast /test/launch-wm.mp4 >/test/record.log 2>&1 &
    recorder=$!
    timeout 43s strace -f -tt -e trace=execve,exit,exit_group,kill,tgkill,wait4 -o /test/process-wm.log python3 /proton/proton run "${cp_args[@]}" &
else
    timeout 43s python3 /proton/proton run "${cp_args[@]}" &
fi
client=$!
: >/test/net.log
( while sleep 1; do
    printf '%s ' "$(date +%T)"
    { ss -H -tn 2>/dev/null | grep -E '17001|7002' | tr '\n' ';'; } || true
    pgrep -f 'DNF70_v50' >/dev/null && printf ' game=alive' || printf ' game=gone'
    pgrep -x Xvfb >/dev/null && printf ' xvfb=alive' || printf ' xvfb=GONE'
    printf '\n'
  done ) >/test/net.log 2>&1 &
monitor=$!
for delay in 10 20; do
    sleep "$delay"
    import -window root -strip "/test/game-$delay.png"
    if [[ $1 == dismiss* && $delay == 10 ]]; then
        # Input only to the private Xvfb: click outside the Explorer popup.
        python3 - <<'PY'
import ctypes as c
x, xt = c.CDLL('libX11.so.6'), c.CDLL('libXtst.so.6')
x.XOpenDisplay.restype = c.c_void_p
display = c.c_void_p(x.XOpenDisplay(None))
assert display.value
assert xt.XTestFakeMotionEvent(display, 0, 450, 350, 0)
for state in (1, 0):
    assert xt.XTestFakeButtonEvent(display, 1, state, 0)
x.XSync(display, 0)
PY
        for shot in 1 2 3; do
            sleep .5
            import -window root -strip "/test/after-dismiss-$shot.png"
        done
    fi
    ss -nt
    ps -eo pid,stat,pcpu,comm | grep -Ei 'DNF|wineserver' || true
    if ! kill -0 "$client" 2>/dev/null; then break; fi
done
status=0
wait "$client" || status=$?
echo "Proton wrapper exit: $status"
# The wrapper can return while DNF70_v50.exe is still alive. Keep the display
# up until the game itself is gone, otherwise we tear down X under its feet and
# mistake our own teardown for a client crash.
for ((i=0; i<${MAXWAIT:-120}; i++)); do
    pgrep -f 'DNF70_v50' >/dev/null || break
    sleep 1
done
echo "game process gone after ${i}s"
kill "$monitor" 2>/dev/null || true
if [[ -n ${recorder-} ]]; then wait "$recorder" || true; fi
echo "Proton client exit: $status"
tail -n 12 -- /work/game/local-run/logs/proton-entrance.log
exit "$status"
