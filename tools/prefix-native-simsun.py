#!/usr/bin/env python3
"""Opt in to your own Windows SimSun in a dedicated DNF Proton prefix."""

import argparse
import hashlib
import os
from pathlib import Path
import tempfile

TESTED_SHA256 = '120a51d2b14eb588700a21e15fc301f0ea55d7c1a4e1f3ae61db83b7c8d42cd6'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--compat', type=Path, default=Path(__file__).resolve().parents[1] / 'state/compat')
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('status')
    commands.add_parser('restore')
    commands.add_parser('apply').add_argument('font', type=Path, help='自己的 Windows simsun.ttc')
    args = parser.parse_args()
    try:
        run(args)
    except (OSError, ValueError) as error:
        parser.exit(1, f'SimSun: {error}\n')


def run(args):
    compat = args.compat.expanduser().resolve(strict=True)
    fonts = (compat / 'pfx/drive_c/windows/Fonts').resolve(strict=True)
    if not fonts.is_relative_to(compat) or not (compat / 'pfx/system.reg').is_file():
        raise ValueError('不是已初始化的独立 DNF Proton 前缀')
    target = fonts / 'simsun.ttc'
    saved = compat / 'dnf-native-simsun'
    link = saved / 'original-link'
    stamp = saved / 'sha256'

    if saved.is_symlink():
        raise ValueError(f'备份目录不应是软链：{saved}')
    if saved.exists():
        if (not link.is_symlink() or stamp.is_symlink() or not stamp.is_file() or
                target.is_symlink() or not target.is_file() or
                digest(target.read_bytes()) != stamp.read_text(encoding='ascii').strip()):
            raise ValueError(f'字体或备份已被外部改动；拒绝覆盖，请先检查 {saved} 和 {target}')
        if args.command == 'restore':
            os.replace(link, target)
            stamp.unlink()
            saved.rmdir()
            print(f'已恢复 Proton 软链：{target} -> {target.readlink()}')
        elif args.command == 'apply' and digest(args.font.expanduser().read_bytes()) != digest(target.read_bytes()):
            raise ValueError('已应用另一份字体，请先 restore')
        else:
            print(f'已启用 Windows 宋体：{target}')
        return

    if not target.is_symlink() or not target.readlink().as_posix().endswith('/share/fonts/simsun.ttc'):
        raise ValueError(f'没有找到预期的 Proton 宋体软链；不覆盖现有文件：{target}')
    if args.command != 'apply':
        print(f'未启用 Windows 宋体：{target} -> {target.readlink()}')
        return

    data = args.font.expanduser().read_bytes()
    if (not data.startswith(b'ttcf') or
            not any(name in data for name in (b'SimSun', 'SimSun'.encode('utf-16-be')))):
        raise ValueError('请指定自己的 Windows Fonts/simsun.ttc（未识别到 SimSun 字体集合）')
    sha = digest(data)
    if sha != TESTED_SHA256:
        print('提示：这份字体与 Fedora 实测的 Windows 宋体文件哈希不同，请在游戏中复核效果。')
    saved.mkdir(mode=0o700)
    staged = None
    try:
        link.symlink_to(target.readlink())
        stamp.write_text(sha + '\n', encoding='ascii')
        with tempfile.NamedTemporaryFile(dir=fonts, prefix='.dnf-simsun-', delete=False) as tmp:
            staged = Path(tmp.name)
            tmp.write(data)
        os.replace(staged, target)
    except OSError:
        if staged is not None:
            staged.unlink(missing_ok=True)
        link.unlink(missing_ok=True)
        stamp.unlink(missing_ok=True)
        saved.rmdir()
        raise
    print(f'已启用 Windows 宋体：{target}\nSHA-256: {sha}')


if __name__ == '__main__':
    main()
