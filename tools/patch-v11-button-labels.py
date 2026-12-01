#!/usr/bin/env python3
"""Generate a separate, version-locked v1.1 executable with the 12px font scan fix."""

import argparse
import hashlib
import struct
import sys
from pathlib import Path

BASE_SHA256 = 'fff339f5a51402518e1fcf48ce3ef6a937a70e62f18a1fb72da050d849a19bea'
PATCH_RVA = 0xD1F630
KEEP_MAX_RVA = 0xD1F658
NORMAL_RVA = 0xD1F636
NORMAL = bytes.fromhex('8d 85 c4 fe ff ff')  # lea eax, [ebp-0x13c]
PAGE = 4096


def u16(data, pos):
    return struct.unpack_from('<H', data, pos)[0]


def u32(data, pos):
    return struct.unpack_from('<I', data, pos)[0]


def jmp(site, dest):
    return b'\xe9' + struct.pack('<i', dest - site - 5)


def patch(source):
    digest = hashlib.sha256(source).hexdigest()
    if digest != BASE_SHA256:
        raise ValueError(f'unsupported executable SHA-256: {digest}')
    data = bytearray(source)
    pe = u32(data, 0x3c)
    coff = pe + 4
    opt = coff + 20
    total = u16(data, coff + 2)
    section_table = opt + u16(data, coff + 16)
    header = section_table + total * 40
    rva = u32(data, opt + 56)
    if (
        data[pe:pe + 4] != b'PE\0\0'
        or u16(data, coff) != 0x14c
        or u16(data, opt) != 0x10b
        or u32(data, opt + 32) != PAGE
        or u32(data, opt + 36) != PAGE
        or len(data) % PAGE or rva % PAGE
        or header + 40 > u32(data, opt + 60)
        or any(data[header:header + 40])
    ):
        raise ValueError('unexpected PE layout')
    for i in range(total):
        virtual_size, start, raw_size, offset = struct.unpack_from('<IIII', data, section_table + i*40 + 8)
        if start <= PATCH_RVA < start + min(virtual_size, raw_size):
            site = offset + PATCH_RVA - start
            break
    else:
        raise ValueError('font scan site missing')
    if data[site:site + len(NORMAL)] != NORMAL:
        raise ValueError('unexpected font scan instruction')

    # The fallback scanner enters here only after ABC_B >= 38. Keep the old
    # maximum for U+FDFD in the 12px group, exactly as in the sandbox test.
    # All other sizes and glyphs run the original capped-width path.
    stub = bytes.fromhex(
        '81 fe fd fd 00 00'      # cmp esi, 0xfdfd
        '75 11'                 # jne normal (offset 25)
        '83 7d 10 0c'           # cmp dword ptr [ebp+0x10], 12
        '75 0b'                 # jne normal
        '8d 85 c8 fe ff ff'     # lea eax, [ebp-0x138] (existing maximum)
    )
    stub += jmp(rva + len(stub), KEEP_MAX_RVA)
    assert len(stub) == 25
    stub += NORMAL
    stub += jmp(rva + len(stub), NORMAL_RVA)

    struct.pack_into('<8sIIIIIIHHI', data, header,
                     b'.uifont', len(stub), rva, PAGE, len(data), 0, 0, 0, 0, 0x60000020)
    struct.pack_into('<H', data, coff + 2, total + 1)
    struct.pack_into('<I', data, opt + 4, u32(data, opt + 4) + PAGE)
    struct.pack_into('<I', data, opt + 56, rva + PAGE)
    struct.pack_into('<I', data, opt + 64, 0)  # clear the stale checksum
    data[site:site + len(NORMAL)] = jmp(PATCH_RVA, rva) + b'\x90'
    data.extend(stub.ljust(PAGE, b'\0'))
    return data


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('original', type=Path)
    ap.add_argument('output', type=Path, help='new file only; original is never changed')
    args = ap.parse_args()
    try:
        data = patch(args.original.read_bytes())
        with args.output.open('xb') as out:
            out.write(data)
    except (OSError, ValueError) as exc:
        print(f'{ap.prog}: {exc}', file=sys.stderr)
        return 1
    print(f'{args.output}: {hashlib.sha256(data).hexdigest()}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
