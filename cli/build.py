"""Maintainer-only: build one self-contained release from tracked suite files."""
import argparse
from pathlib import Path
import re
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def build(version, output):
    if not re.fullmatch(r'\d+\.\d+\.\d+', version):
        raise ValueError('Expected a stable version such as 1.0.0')
    paths = subprocess.check_output(['git', 'ls-files', '-z', '--', 'hypr', 'quickshell', 'fastfetch',
        'kitty', 'flameshot', 'applications', 'Tokyonight-Moon', 'sddm/yozora'], cwd=ROOT, text=True)
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open('xb') as stream:
        stream.write(b'#!/usr/bin/python3 -I\n')
        with zipfile.ZipFile(stream, 'w', zipfile.ZIP_DEFLATED) as archive:
            archive.writestr('VERSION', version)
            for module in ('__main__.py', 'deployment.py', 'system.py', 'release.py'):
                archive.write(ROOT/'cli'/module, module)
            for name in sorted(paths.rstrip('\0').split('\0')):
                if name.endswith('/.gitignore') or name == 'hypr/hyprland.conf':
                    continue
                source = (ROOT/name).resolve(strict=True)
                if not source.is_relative_to(ROOT/name.split('/')[0]):
                    raise ValueError(f'Outside component: {name}')
                if name.startswith('hypr/fonts/'):
                    target = 'data/' + name[5:]
                elif name.startswith('Tokyonight-Moon/'):
                    target = 'data/themes/' + name
                elif name.startswith('applications/'):
                    target = 'data/' + name
                elif name.startswith('sddm/'):
                    target = name
                else:
                    target = 'config/' + name
                archive.write(source, target)
    output.chmod(0o755)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('version')
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    build(args.version, args.output)
