#!/usr/bin/python3
"""Decode a DNF client trace file (DNF.trc).

The client writes a UTF-8 BOM then XOR-obfuscates the body with rotl8(b, 2) ^ 0x76.
Usage: trc-decode.py FILE [START_LINE]
"""
import sys
from pathlib import Path

data = Path(sys.argv[1]).read_bytes()
body = data[3:] if data[:3] == b"\xef\xbb\xbf" else data
plain = bytes(((b << 2 & 255 | b >> 6) ^ 0x76) for b in body)
text = plain.decode("utf-8", "replace")
if len(sys.argv) > 2:
    lines = text.splitlines()
    start = int(sys.argv[2])
    print("\n".join(lines[start:]))
    print(f"### total lines: {len(lines)}")
else:
    print(text)
