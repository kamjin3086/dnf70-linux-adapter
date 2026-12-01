#!/usr/bin/env python3
"""把 DNF 前缀里那份回退字体中 U+FDFD 的字形缩小，修 v1.1 选角界面四个蓝按钮没有文字。

成因与证据见 docs/proton-linux.md §7.5。要点：Wine 把 U+FDFD 回退到 Proton 自带的
micross.ttf（Microsoft Sans Serif），那颗字形的轮廓包围盒极宽；GDI 的 ABC_B 取的是包围盒
宽度，于是客户端扫描整个 BMP 求最大字宽时得到 65 px，字形格被顶到 37 px，再用无符号右移
给 23 px 高的按钮做居中，负差值溢出成巨大正数，文字被排到屏幕外。

这里把那一颗字形改成一个 1×1 单位的方点（长度与原来一致，不影响 loca 偏移），使它的
包围盒宽度退化成 1 单位。该字符是阿拉伯语合字，DNF 界面不会绘制它；只用其宽度参与扫描。

只读 Proton 安装目录里的字体，输出写进 DNF 自己的前缀；不需要 Windows 字体，也不联网。
"""

import argparse
import hashlib
import struct
import sys
import tempfile
from pathlib import Path

TARGET = 0xFDFD
# 一条 1×1 单位的方形轮廓：4 个点，无指令。
TINY = struct.pack(
    '>hhhhhHH4B2Bb',
    1, 0, 0, 1, 1,          # numberOfContours, xMin, yMin, xMax, yMax
    3, 0,                  # endPtsOfContours[0]=3, instructionLength=0
    0x31, 0x33, 0x35, 0x23,  # flags: (0,0) (+1,0) (0,+1) (-1,0)
    0x01, 0xFF,            # x 增量：+1、-1
    0x01,                  # y 增量：+1
)
MAGIC = b'DNF fallback glyph fix 1'


class FontError(Exception):
    pass


def u16(d, o):
    return struct.unpack_from('>H', d, o)[0]


def s16(d, o):
    return struct.unpack_from('>h', d, o)[0]


def u32(d, o):
    return struct.unpack_from('>I', d, o)[0]


def tables(d):
    if d[:4] not in (b'\x00\x01\x00\x00', b'true', b'OTTO'):
        raise FontError('不是 TrueType/OpenType 字体')
    out = {}
    for i in range(u16(d, 4)):
        tag, _check, off, length = struct.unpack_from('>4sIII', d, 12 + i*16)
        out[tag.decode('latin-1')] = (off, length)
    return out


def glyph_id_format4(d, base, ch):
    seg = u16(d, base + 6) // 2
    end, start = base + 14, base + 16 + seg*2
    delta, rng = start + seg*2, base + 16 + seg*2*3
    for i in range(seg):
        if u16(d, end + i*2) < ch:
            continue
        first = u16(d, start + i*2)
        if first > ch:
            return 0
        offset = u16(d, rng + i*2)
        if offset == 0:
            return (ch + s16(d, delta + i*2)) & 0xFFFF
        gid = u16(d, rng + i*2 + offset + (ch - first)*2)
        return 0 if gid == 0 else (gid + s16(d, delta + i*2)) & 0xFFFF
    return 0


def glyph_id_format12(d, base, ch):
    for i in range(u32(d, base + 12)):
        first, last, gid = struct.unpack_from('>III', d, base + 16 + i*12)
        if first <= ch <= last:
            return gid + (ch - first)
    return 0


def glyph_id(d, tabs, ch):
    base, _ = tabs['cmap']
    for i in range(u16(d, base + 2)):
        pid, eid, off = struct.unpack_from('>HHI', d, base + 4 + i*8)
        if (pid, eid) not in ((3, 1), (3, 10), (0, 3), (0, 4)):
            continue
        sub = base + off
        fmt = u16(d, sub)
        gid = glyph_id_format4(d, sub, ch) if fmt == 4 else glyph_id_format12(d, sub, ch) if fmt == 12 else 0
        if gid:
            return gid
    return 0


def glyph_span(d, tabs, gid):
    head, hl = tabs['head']
    long_loca = s16(d, head + 50) == 1
    loca, _ = tabs['loca']
    if long_loca:
        return u32(d, loca + gid*4), u32(d, loca + (gid+1)*4)
    return u16(d, loca + gid*2)*2, u16(d, loca + (gid+1)*2)*2


def inspect(data):
    tabs = tables(data)
    for need in ('cmap', 'glyf', 'loca', 'head', 'hhea'):
        if need not in tabs:
            raise FontError(f'字体缺少 {need} 表')
    gid = glyph_id(data, tabs, TARGET)
    if not gid:
        return None
    start, end = glyph_span(data, tabs, gid)
    glyf, _ = tabs['glyf']
    off = glyf + start
    box = struct.unpack_from('>hhhh', data, off + 2) if end - start >= 10 else (0, 0, 0, 0)
    return {'gid': gid, 'start': start, 'end': end, 'glyf': glyf, 'bbox': box}


def patched(data):
    """返回替换后的字节；不需要改动时返回 None。"""
    info = inspect(data)
    if info is None:
        return None
    x_min, y_min, x_max, y_max = info['bbox']
    if x_max - x_min <= 8:
        return None                      # 已经足够窄，不必动
    length = info['end'] - info['start']
    if length < len(TINY):
        raise FontError(f'字形数据只有 {length} 字节，放不下 {len(TINY)} 字节的替换轮廓')
    out = bytearray(data)
    at = info['glyf'] + info['start']
    out[at:at+len(TINY)] = TINY
    out[at+len(TINY):at+length] = b'\0' * (length - len(TINY))
    # 前进宽度也归一到一个 em：原值按包围盒算出来是几十个像素，没必要留着。
    tab = tables(data)
    upem = u16(data, tab['head'][0] + 18)
    hmtx, _ = tab['hmtx']
    if info['gid'] < u16(data, tab['hhea'][0] + 34):
        struct.pack_into('>H', out, hmtx + info['gid']*4, upem)
    # 改完自己再解析一遍，确认包围盒确实变小了
    check = inspect(bytes(out))
    if check is None or check['bbox'][2] - check['bbox'][0] > 2:
        raise FontError('替换后自检失败')
    return bytes(out)


def describe(path, data):
    info = inspect(data)
    if info is None:
        print(f'{path}: 不含 U+{TARGET:04X}，无需处理')
        return
    x0, y0, x1, y1 = info['bbox']
    print(f'{path}: gid={info["gid"]} bbox={x1-x0}x{y1-y0} 单位，字形数据 {info["end"]-info["start"]} 字节')


def main():
    here = Path(__file__).resolve().parent.parent
    compat = here / ('state/compat' if (here / 'current').exists() else '')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--compat', default=None, help='前缀根目录（默认与启动器一致）')
    parser.add_argument('--from', dest='source', default=None,
                        help='用自己的 micross.ttf 派生（默认用 Proton 安装目录里那份）')
    sub = parser.add_subparsers(dest='cmd', required=True)
    sub.add_parser('status')
    sub.add_parser('ensure', help='启动器用：没应用就应用一次，已应用就跳过')
    sub.add_parser('apply')
    sub.add_parser('restore')
    args = parser.parse_args()

    compat = Path(args.compat).expanduser().resolve() if args.compat else \
        Path(__import__('os').environ.get('COMPAT') or compat).expanduser().resolve()
    prefix = compat / 'pfx'
    font = prefix / 'drive_c/windows/Fonts/micross.ttf'
    backup = compat / 'micross.proton-link'
    stamp = compat / 'micross.proton-link.sha256'

    def show():
        if not font.exists() and not font.is_symlink():
            print(f'{font}: 不存在（前缀还没初始化？）')
        elif font.is_symlink():
            print(f'{font}: Proton 默认软链 -> {Path(font.readlink())}')
        else:
            digest = hashlib.sha256(font.read_bytes()).hexdigest()
            state = '已应用' if stamp.exists() and stamp.read_text().strip() == digest else '普通文件（不是本工具写的）'
            print(f'{font}: {state} sha256={digest[:16]}')
            describe(font, font.read_bytes())
        have = backup.exists() or backup.is_symlink()
        print(f'备份：{backup if have else "无"}')

    if args.cmd == 'status':
        if not prefix.exists():
            sys.exit(f'前缀不存在：{prefix}（先跑一次启动器初始化）')
        show()
        return 0

    if not prefix.exists():
        sys.exit(f'前缀不存在：{prefix}（先跑一次启动器初始化）')

    if args.cmd == 'restore':
        if not (backup.exists() or backup.is_symlink()):
            sys.exit(f'没有备份可回退：{backup}')
        if font.is_symlink():
            sys.exit('回退字体已经是软链，不需要 restore')
        font.unlink()
        backup.rename(font)
        stamp.unlink(missing_ok=True)
        show()
        return 0

    # apply / ensure
    if not args.cmd == 'ensure' and font.is_symlink() and (backup.exists() or backup.is_symlink()):
        sys.exit(f'备份已存在：{backup}')

    if font.is_symlink():
        source = Path(args.source).expanduser() if args.source else Path(font.readlink())
    elif stamp.exists():
        if args.cmd == 'ensure':
            digest = hashlib.sha256(font.read_bytes()).hexdigest()
            if stamp.read_text().strip() == digest:
                return 0                 # 已经是我们写的文件，跳过
        source = Path(args.source).expanduser() if args.source else None
        if source is None:
            sys.exit(f'{font} 不是 Proton 默认软链也不是本工具写的文件，保持现状不动')
    else:
        sys.exit(f'{font} 不是 Proton 默认软链也不是本工具写的文件，保持现状不动')

    if not source.exists():
        sys.exit(f'读不到源字体：{source}')
    data = source.read_bytes()
    result = patched(data)
    if result is None:
        return 0                          # 源字体已经没问题

    fd, tmp = tempfile.mkstemp(dir=str(font.parent), prefix='.micross.')
    try:
        with __import__('os').fdopen(fd, 'wb') as out:
            out.write(result)
        if font.is_symlink():
            backup.unlink(missing_ok=True)
            backup.symlink_to(font.readlink())   # 备份的是软链目标，便于 restore
        else:
            font.unlink()
        Path(tmp).replace(font)
    finally:
        if Path(tmp).exists():
            Path(tmp).unlink()
    stamp.write_text(hashlib.sha256(result).hexdigest() + '\n')
    print(f'已写入修复后的回退字体（源：{source}）')
    show()
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except FontError as exc:
        sys.exit(f'字体处理失败：{exc}')
