"""Standalone Yozora installer and updater; run the built archive, not this module."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile
from urllib.error import HTTPError
from zipfile import BadZipFile, ZipFile

from deployment import Install, safe
from release import update, version
import system

SELF = Path(sys.argv[0]).absolute()


def apply(args, store, archive, number):
    if store.journal.exists():
        if args.dry_run:
            raise ValueError('Interrupted installation; rerun without --dry-run to recover.')
        store.recover()
    store.load()
    if any(os.getenv(key) for key in ('HYPRLAND_CONFIG', 'QUICKSHELL_CONFIG')):
        raise ValueError('Custom session path detected. Review HYPRLAND_CONFIG and QUICKSHELL_CONFIG.')
    if args.command == 'install' and store.before:
        raise ValueError('Already installed. Use yozora update.')
    if args.command == 'update' and not store.before:
        raise ValueError('Run install first.')
    if version(number) < version(store.old.get('version', '0.0.0')):
        raise ValueError('Refusing a downgrade.')
    use_sddm = args.sddm or store.old.get('sddm', False)
    print('Yozora', number, '· Swiss German keyboard (ch, de_nodeadkeys) · close the desktop before applying.')
    if args.zsh:
        print('Zsh: add Fastfetch at interactive Kitty startup; no login shell change.')
    if use_sddm:
        print('SDDM: install theme and enable at next boot.')
    files = {key: archive.read(key) for key in archive.namelist() if key.startswith(('config/', 'data/'))}
    for path in ('config/hypr/hyprland.lua', 'config/quickshell/shell.qml', 'config/kitty/kitty.conf',
                 'config/fastfetch/config.jsonc', 'data/applications/yozora-settings.desktop'):
        if not files.get(path):
            raise ValueError('Incomplete release: ' + path)
    if store.roots['config'] != Path.home()/'.config':
        for key in ('config/hypr/hyprpaper.conf', 'config/hypr/hyprlock.conf'):
            files[key] = files[key].replace(b'~/.config/', os.fsencode(store.roots['config']) + b'/')
        files['config/fastfetch/config.jsonc'] = files['config/fastfetch/config.jsonc'].replace(
            b'"~/.config/fastfetch/logo.png"', json.dumps(str(store.roots['config']/'fastfetch/logo.png')).encode())
    files['bin/yozora'] = SELF.read_bytes()
    store.plan(number, files, args.zsh, use_sddm)
    if args.dry_run:
        for key, (_, data) in store.changes.items():
            print('Copy' if data is not None else 'Remove obsolete', store.target(key))
    else:
        if store.conflicts:
            system.confirm('Back up and replace all listed conflicts?')
        if args.zsh:
            system.confirm('Enable the Zsh startup hook?')
        if args.sddm and not store.old.get('sddm'):
            system.confirm('Include SDDM in package and login setup?')
    system.dependencies(use_sddm, args.dry_run)
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        if not args.dry_run:
            for key, data in files.items():
                if key.startswith('config/hypr/'):
                    dest = folder/key
                    dest.parent.mkdir(exist_ok=True, parents=True)
                    dest.write_bytes(data)
            system.verify_lua(folder/'config')
        system.services(args.dry_run)
        if use_sddm:
            system.login_theme(archive, folder, args.dry_run)
    if args.dry_run:
        print('Dry run only. No changes made.')
        return
    store.commit()
    print(f'Installed Yozora {number}. Log into Hyprland, then run ~/.local/bin/yozora doctor.')


def main():
    with ZipFile(SELF) as archive:
        number = archive.read('VERSION').decode()
        parser = argparse.ArgumentParser(prog='yozora', description='Standalone desktop for Arch Linux and CachyOS')
        parser.add_argument('--version', action='version', version='Yozora ' + number)
        commands = parser.add_subparsers(dest='command', required=True)
        commands.add_parser('version', help='show the release version')
        commands.add_parser('doctor', help='check dependencies and the current session')
        for name in ('install', 'update'):
            cmd = commands.add_parser(name)
            cmd.add_argument('--dry-run', action='store_true')
            cmd.add_argument('--zsh', action='store_true', help='opt into Fastfetch on Kitty startup')
            cmd.add_argument('--sddm', action='store_true', help='opt into the SDDM login theme and service')
            if name == 'update':
                source = cmd.add_mutually_exclusive_group()
                source.add_argument('--file', type=Path, help='trusted local release executable')
                source.add_argument('--bundled', action='store_true', help='use this executable’s payload')
        args = parser.parse_args()
        if args.command == 'version':
            print('Yozora', number)
            return 0
        if os.geteuid() == 0:
            raise ValueError('Run as the desktop user, not root. Privileged actions use sudo.')
        if platform.freedesktop_os_release()['ID'] not in ('arch', 'cachyos'):
            raise ValueError('Only Arch Linux and CachyOS are supported.')
        store = Install()
        if args.command == 'doctor':
            store.load()
            print('Installed:', store.old.get('version', 'not installed'))
            if store.journal.exists():
                print('FAILED: interrupted transaction; recover before continuing.')
            missing = [key for key in store.old['files'] if not store.target(key).is_file()]
            if missing:
                print('Missing files:', *missing)
            return int(not system.doctor(store.old.get('sddm')) or not store.before or store.journal.exists() or bool(missing))
        if args.command == 'update' and not args.bundled:
            return update(args, store)
        if args.dry_run:
            apply(args, store, archive, number)
        else:
            store.state.mkdir(mode=0o700, parents=True, exist_ok=True)
            with safe(store.state/'lock').open('a') as lock:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                apply(args, store, archive, number)
    return 0


try:
    sys.exit(main())
except HTTPError as error:
    sys.exit(f'GitHub release request failed: HTTP {error.code}. Use update --file with a trusted release.')
except (OSError, ValueError, BadZipFile, KeyError, subprocess.SubprocessError, EOFError, KeyboardInterrupt) as error:
    sys.exit('yozora: ' + (str(error) or 'Cancelled.'))