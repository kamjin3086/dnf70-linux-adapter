#!/usr/bin/python3
"""Window helpers for the visible (host display) Proton runs.

Uses XTest so clicks go to the window under the pointer, and translates
in-game client coordinates to root coordinates, so the same offsets work no
matter where the window manager placed the window.

usage: winutil.py list
       winutil.py geom NAME
       winutil.py raise NAME
       winutil.py click NAME X Y      # X,Y relative to the window's client area
       winutil.py key NAME KEYSYM
"""
import ctypes as c
import sys

x = c.CDLL('libX11.so.6')
xt = c.CDLL('libXtst.so.6')
x.XOpenDisplay.restype = c.c_void_p
x.XDefaultRootWindow.restype = c.c_ulong
x.XRootWindow.restype = c.c_ulong
x.XQueryTree.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_ulong),
                         c.POINTER(c.c_ulong), c.POINTER(c.c_ulong)]
x.XGetWindowProperty.argtypes = [c.c_void_p, c.c_ulong, c.c_ulong, c.c_ulong,
                                 c.c_int, c.c_ulong, c.POINTER(c.c_ulong),
                                 c.POINTER(c.c_ulong), c.POINTER(c.c_ulong),
                                 c.POINTER(c.c_ulong), c.POINTER(c.c_char_p)]
x.XGetGeometry.argtypes = [c.c_void_p, c.c_ulong, c.POINTER(c.c_ulong),
                           c.POINTER(c.c_int), c.POINTER(c.c_int),
                           c.POINTER(c.c_uint), c.POINTER(c.c_uint),
                           c.POINTER(c.c_uint), c.POINTER(c.c_uint)]
x.XTranslateCoordinates.argtypes = [c.c_void_p, c.c_ulong, c.c_ulong, c.c_int,
                                    c.c_int, c.POINTER(c.c_int), c.POINTER(c.c_int),
                                    c.POINTER(c.c_ulong)]
x.XStringToKeysym.restype = c.c_ulong
x.XKeysymToKeycode.restype = c.c_ubyte
x.XInternAtom.restype = c.c_ulong
x.XInternAtom.argtypes = [c.c_void_p, c.c_char_p, c.c_int]

d = c.c_void_p(x.XOpenDisplay(None))
assert d.value, 'cannot open display'
root = x.XDefaultRootWindow(d)
UTF8 = x.XInternAtom(d, b'UTF8_STRING', 0)
NET_WM_NAME = x.XInternAtom(d, b'_NET_WM_NAME', 0)
WM_NAME = x.XInternAtom(d, b'WM_NAME', 0)


def name_of(win):
    for atom in (NET_WM_NAME, WM_NAME):
        actual_type = c.c_ulong()
        fmt = c.c_int()
        nitems = c.c_ulong()
        after = c.c_ulong()
        prop = c.c_char_p()
        target = atom
        if x.XGetWindowProperty(d, win, target, 0, 1024, 0,
                                UTF8 if atom == NET_WM_NAME else c.c_ulong(31),
                                c.byref(actual_type), c.byref(fmt),
                                c.byref(nitems), c.byref(after),
                                c.byref(prop)) != 0 or not prop:
            continue
        return prop.value.decode('utf-8', 'replace')
    return ''


def walk(win, out, depth=0):
    children = c.c_ulong()
    n = c.c_ulong()
    if x.XQueryTree(d, win, c.byref(c.c_ulong()), c.byref(children), c.byref(n)):
        arr = c.cast(children, c.POINTER(c.c_ulong * max(n.value, 1)))
        for i in range(n.value):
            child = arr.contents[i]
            nm = name_of(child)
            out.append((child, nm))
            if depth < 6:
                walk(child, out, depth + 1)
    if children:
        x.XFree(children)


def find(needle):
    wins = []
    walk(root, wins)
    needle = needle.lower()
    return [w for w, nm in wins if needle in nm.lower()]


def geom(win):
    rw, rx, ry = c.c_ulong(), c.c_int(), c.c_int()
    x.XTranslateCoordinates(d, win, root, 0, 0, c.byref(rx), c.byref(ry),
                            c.byref(rw))
    ded, gx, gy, w, h, bw, depth = (c.c_uint() for _ in range(7))
    x.XGetGeometry(d, win, c.byref(rw), c.byref(gx), c.byref(gy), c.byref(w),
                   c.byref(h), c.byref(bw), c.byref(depth))
    return rx.value, ry.value, w.value, h.value


def main():
    cmd = sys.argv[1]
    if cmd == 'list':
        wins = []
        walk(root, wins)
        for w, nm in wins:
            if nm:
                print(f'0x{w:x} {geom(w)} {nm!r}')
        return
    needle = sys.argv[2]
    wins = find(needle)
    if not wins:
        print(f'no window matching {needle!r}')
        sys.exit(1)
    win = wins[-1]
    if cmd == 'geom':
        print(f'0x{win:x} ' + ' '.join(str(v) for v in geom(win)))
    elif cmd == 'raise':
        x.XMapRaised(d, win)
        x.XSetInputFocus(d, win, 1, 0)  # RevertToParent, CurrentTime
        x.XSync(d, 0)
        print(f'raised 0x{win:x} {geom(win)}')
    elif cmd == 'click':
        rx, ry, _, _ = geom(win)
        px, py = rx + int(sys.argv[3]), ry + int(sys.argv[4])
        xt.XTestFakeMotionEvent(d, 0, px, py, 0)
        x.XSync(d, 0)
        import time
        time.sleep(0.4)
        for state in (1, 0):
            xt.XTestFakeButtonEvent(d, 1, state, 0)
        x.XSync(d, 0)
        print(f'clicked {needle!r} client=({sys.argv[3]},{sys.argv[4]}) root=({px},{py})')
    elif cmd == 'key':
        code = x.XKeysymToKeycode(d, x.XStringToKeysym(sys.argv[3].encode()))
        assert code, 'unknown keysym'
        for state in (1, 0):
            xt.XTestFakeKeyEvent(d, code, state, 0)
        x.XSync(d, 0)
        print(f'key {sys.argv[3]} -> 0x{win:x}')
    else:
        sys.exit(64)


main()
