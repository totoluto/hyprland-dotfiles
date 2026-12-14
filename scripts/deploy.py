#!/usr/bin/env python3
"""Stage Yozora config changes, then publish the migration state last."""

import argparse
import ctypes
import fcntl
import hashlib
import json
import os
from pathlib import Path
import posixpath
import shutil
import stat
import subprocess
import sys
import tempfile


REPO = Path(__file__).resolve().parents[1]
LUA = 'config/hypr/hyprland.lua'
INCLUDE = 'config/hypr/yozora/baseline.lua'
THEME = 'Tokyonight-Moon'
SHELL = 'config/quickshell'
SETTINGS_ENTRY = 'applications/yozora-settings.desktop'
BASELINE = ('hypr/hyprland.lua', 'hypr/hyprtoolkit.conf')
REQUIRED = (*BASELINE, 'hypr/hyprlock.conf', 'hypr/hyprpaper.conf',
            'hypr/images/wallpaper.png', 'quickshell/shell.qml', 'kitty/kitty.conf')
VERSION = 1


class Conflict(Exception):
    pass


def git(*args):
    return subprocess.check_output(['git', '-C', str(REPO), *args])


def kind(path):
    try:
        mode = path.lstat().st_mode
    except FileNotFoundError:
        return None
    if stat.S_ISLNK(mode):
        return 'link'
    if stat.S_ISDIR(mode):
        return 'dir'
    if stat.S_ISREG(mode):
        return 'file'
    raise Conflict(f'Unsupported file type: {path}')


def directory(path):
    for part in (*reversed(path.parents), path):
        if kind(part) not in (None, 'dir'):
            raise Conflict(f'Expected a real directory, not a file or link: {part}')


def signature(path):
    entry = kind(path)
    if entry == 'file':
        return ['file', stat.S_IMODE(path.stat().st_mode), digest(path.read_bytes())]
    if entry == 'link':
        return ['link', os.readlink(path)]
    if entry == 'dir':
        return ['dir', stat.S_IMODE(path.stat().st_mode),
                {child.name: signature(child) for child in sorted(path.iterdir())}]
    return None


def digest(data):
    return hashlib.sha256(data).hexdigest()


def fingerprint(file):
    data, mode = file
    return ['link', os.fsdecode(data)] if mode is None else ['file', mode, digest(data)]


def baseline(name):
    committed = git('ls-tree', 'HEAD', '--', name).split()
    if committed:
        if committed[0] not in (b'100644', b'100755'):
            raise Conflict(f'Refusing a non-regular baseline file: {name}')
        return git('cat-file', 'blob', committed[2].decode())
    # The two named sibling deliverables can be reviewed before they are committed.
    directory((REPO / name).parent)
    path = REPO / name
    ignored = subprocess.run(['git', '-C', str(REPO), 'check-ignore', '--quiet', '--', name]).returncode
    if ignored > 1:
        raise Conflict(f'Could not check Git ignore rules for {name}')
    if ignored == 0 or kind(path) != 'file' or not path.stat().st_size:
        raise Conflict(f'Missing, empty, ignored or linked baseline file: {name}')
    return path.read_bytes()


def release():
    files = {}
    for record in git('ls-tree', '-rz', 'HEAD', '--', 'hypr', 'quickshell', 'kitty',
                      'fastfetch', 'flameshot', THEME, SETTINGS_ENTRY).split(b'\0'):
        if not record:
            continue
        meta, path = record.split(b'\t', 1)
        name = os.fsdecode(path)
        if name in BASELINE or name == 'hypr/hyprland.conf' or name.endswith('/.gitignore'):
            continue
        mode, _, blob = meta.split()
        if name.startswith(THEME + '/'):
            key = 'data/themes/' + name
        elif name == SETTINGS_ENTRY:
            key = 'data/' + name
        elif name.startswith('hypr/fonts/'):
            key = 'data/' + name.removeprefix('hypr/')
        else:
            key = 'config/' + name
        if mode in (b'100644', b'100755'):
            permissions = int(mode[-3:], 8)
        elif mode == b'120000' and name.startswith(THEME + '/'):
            permissions = None
        else:
            raise Conflict(f'Refusing to deploy an unsupported Git entry: {name}')
        files[key] = (git('cat-file', 'blob', blob.decode()), permissions)
    for key, (data, mode) in files.items():
        if mode is not None:
            continue
        link = os.fsdecode(data)
        target = posixpath.normpath(posixpath.join(posixpath.dirname(key), link))
        if (not link or '\0' in link or '..' in link.split('/')
                or not target.startswith(f'data/themes/{THEME}/')
                or files.get(target, (None, None))[1] is None):
            raise Conflict(f'Theme link does not point to a tracked regular theme asset: {key}')
    for name in BASELINE:
        files['config/' + name] = (baseline(name), 0o644)
    for key in (*(f'config/{name}' for name in REQUIRED),
                *(f'data/themes/{THEME}/{gtk}' for gtk in
                  ('gtk-2.0/gtkrc', 'gtk-3.0/gtk.css', 'gtk-4.0/gtk.css'))):
        if not files.get(key, (b'', None))[0] or files[key][1] is None:
            raise Conflict(f'Missing or invalid required release file: {key}')
    return files


def verify_lua(config, keep_lua):
    if not shutil.which('bwrap') or not Path('/usr/bin/Hyprland').is_file():
        raise Conflict('Lua verification requires bubblewrap (bwrap) and /usr/bin/Hyprland.')
    command = ['bwrap', '--unshare-all', '--die-with-parent', '--clearenv',
               '--ro-bind', '/usr', '/usr', '--symlink', 'usr/lib', '/lib',
               '--symlink', 'usr/lib', '/lib64', '--symlink', 'usr/bin', '/bin',
               '--dev', '/dev', '--tmpfs', '/tmp', '--dir', '/tmp/runtime',
               '--ro-bind', str(config), '/config', '--chdir', '/config/hypr',
               '--setenv', 'HOME', '/tmp', '--setenv', 'PATH', '/usr/bin',
               '--setenv', 'XDG_CONFIG_HOME', '/config',
               '--setenv', 'XDG_RUNTIME_DIR', '/tmp/runtime',
               # Hyprland 0.57.2 crashes if its offline IPC socket binds at /.
               '--remount-ro', '/']
    entry = config / 'hypr/hyprland.lua'
    if keep_lua:
        entry.write_text('require("yozora.baseline")\n')
    try:
        result = subprocess.run([*command, '--', '/usr/bin/Hyprland', '--verify-config',
                                 '--config', '/config/hypr/hyprland.lua'],
                                capture_output=True, text=True, timeout=30)
    except subprocess.TimeoutExpired as error:
        raise Conflict('Offline Hyprland Lua verification timed out; no files switched.') from error
    if keep_lua:
        entry.unlink()
    if result.returncode or 'config ok' not in result.stdout.splitlines():
        raise Conflict(f'Offline Hyprland Lua verification failed ({result.returncode}); '
                       f'no files switched.\n{result.stdout}{result.stderr}')


def overrides(path, files):
    directory(path)
    result = {}
    for parent, dirs, names in os.walk(path):
        for name in sorted(dirs + names):
            child = Path(parent) / name
            if kind(child) == 'dir':
                continue
            key = child.relative_to(path).as_posix()
            if kind(child) != 'file' or key == LUA or key not in files:
                raise Conflict(f'Unsupported override: {child}; use --keep-lua for custom Lua.')
            result[key] = (child.read_bytes(), stat.S_IMODE(child.stat().st_mode))
    return result


def legacy_shell(repo_shell, files, local):
    expected = {Path(key).relative_to(SHELL).as_posix(): fingerprint(file)[2]
                for key, file in files.items() if key.startswith(SHELL + '/')}
    gitignores = {os.fsdecode(name).removeprefix('quickshell/') for name in
                  git('ls-tree', '-rz', '--name-only', 'HEAD', '--', 'quickshell').split(b'\0')
                  if name.endswith(b'/.gitignore')}
    conflicts = []
    seen = set()
    for parent, dirs, names in os.walk(repo_shell):
        for name in sorted(dirs + names):
            path = Path(parent) / name
            rel = path.relative_to(repo_shell).as_posix()
            entry = kind(path)
            if rel in expected and entry == 'file':
                seen.add(rel)
            if entry == 'dir' or rel in gitignores:
                continue
            if SHELL + '/' + rel in local:
                seen.add(rel)
                continue
            # Never read an untracked repo file, even just to compare it.
            if (rel not in expected or entry != 'file'
                    or digest(path.read_bytes()) != expected[rel]):
                conflicts.append(rel)
    conflicts.extend(sorted(set(expected) - seen))
    if conflicts:
        raise Conflict('Legacy Quickshell contains local, missing or changed paths:\n  '
                       + '\n  '.join(conflicts)
                       + '\nKeep the checkout untouched, or manually preserve reviewed files in '
                       'the overrides directory before retrying. For other private paths, '
                       'move them out of the checkout or keep the current link.')


def copy(src, dst):
    source = kind(src)
    if source == 'dir':
        shutil.copytree(src, dst, symlinks=True)
    elif source == 'file':
        shutil.copy2(src, dst)
    elif source == 'link':
        dst.symlink_to(os.readlink(src))


def place(src, dst):
    if kind(src) is None:
        dst.unlink()
        return
    dst.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.yozora-', dir=dst.parent) as temp:
        new = Path(temp) / 'new'
        copy(src, new)
        if kind(dst) and (kind(dst) == 'dir' or kind(new) == 'dir'):
            # Linux atomic exchange avoids leaving a missing directory after interruption.
            rename = ctypes.CDLL(None, use_errno=True).renameat2
            if rename(-100, os.fsencode(new), -100, os.fsencode(dst), 2) != 0:
                error = ctypes.get_errno()
                raise OSError(error, os.strerror(error), dst)
        else:
            os.replace(new, dst)


def write_json(path, value):
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as temp:
        try:
            json.dump(value, temp, sort_keys=True)
            temp.close()
            os.replace(temp.name, path)
        finally:
            Path(temp.name).unlink(missing_ok=True)


def read_json(path):
    if kind(path) != 'file':
        raise Conflict(f'Expected a regular state file: {path}')
    return json.loads(path.read_text())


class Deployment:
    def __init__(self):
        home = Path(os.environ['HOME'])
        self.roots = {'config': self.xdg('XDG_CONFIG_HOME', home / '.config'),
                      'data': self.xdg('XDG_DATA_HOME', home / '.local/share')}
        self.state = self.xdg('XDG_STATE_HOME', home / '.local/state') / 'yozora'
        self.local = self.roots['config'] / 'yozora/overrides'
        resolved = [*self.roots.values(), self.state, REPO]
        for index, root in enumerate(resolved):
            directory(root)
            for other in resolved[:index]:
                if root.is_relative_to(other) or other.is_relative_to(root):
                    raise Conflict(f'Overlapping config, data, state or checkout paths: {root}, {other}')
        self.active = self.state / 'active.json'
        self.pending = self.state / 'pending.json'

    @staticmethod
    def xdg(var, default):
        path = Path(os.environ.get(var) or default)
        if path.anchor != '/' or '..' in path.parts:
            raise Conflict(f'{var} and HOME must use absolute, non-traversing paths')
        return path

    def target(self, key):
        rel = Path(key)
        scope, *parts = rel.parts
        if scope not in self.roots or not parts or '..' in parts or rel.as_posix() != key:
            raise Conflict(f'Invalid deployment path: {key}')
        path = self.roots[scope].joinpath(*parts)
        directory(path.parent)
        return path

    def load(self, identifier):
        if not isinstance(identifier, str) or '/' in identifier or not identifier.startswith('release-'):
            raise Conflict('Invalid release identifier')
        tx = self.state / identifier
        directory(tx)
        info = read_json(tx / 'manifest.json')
        if info['version'] != VERSION or info['roots'] != {k: str(v) for k, v in self.roots.items()}:
            raise Conflict('Installed migration version or XDG roots do not match this installer')
        return tx, info

    def plan(self, old, keep_lua):
        files = release()
        local = overrides(self.local, files)
        managed = old.get('managed', {})
        keep_lua = keep_lua or (bool(old) and LUA not in managed)
        lua = self.target(LUA)
        legacy = self.target('config/hypr/hyprland.conf')
        if kind(legacy) is not None:
            raise Conflict(f'Legacy Hyprland config found: {legacy}. Review and move it out of '
                           'the config directory first; use --review-lua for the standalone Lua baseline.')
        if keep_lua:
            if not lua.is_file():
                raise Conflict(f'--keep-lua requires an existing Lua file at {lua}')
            files[INCLUDE] = files.pop(LUA)
        elif kind(lua) is not None and LUA not in managed:
            raise Conflict(f'Existing Lua will not be overwritten: {lua}. Use --keep-lua '
                           'to install a separate baseline for manual review and inclusion.')

        shell = self.target(SHELL)
        migrate_shell = kind(shell) == 'link'
        if migrate_shell:
            if old or shell.resolve() != REPO / 'quickshell' or not shell.is_dir():
                raise Conflict(f'Custom or broken Quickshell link: {shell}; review it before installing.')
            legacy_shell(REPO / 'quickshell', files, local)
        elif kind(shell) not in (None, 'dir'):
            raise Conflict(f'Custom Quickshell path: {shell}')
        files.update(local)
        desired = {key: fingerprint(file) for key, file in files.items()}
        changes = {}
        if migrate_shell:
            changes[SHELL] = signature(shell)
        for key in sorted(managed.keys() | desired.keys()):
            if (keep_lua and key == LUA) or (migrate_shell and key.startswith(SHELL + '/')):
                continue
            path = self.target(key)
            if kind(path) == 'dir':
                raise Conflict(f'Unexpected directory in place of a managed file: {path}')
            current = signature(path)
            if current == desired.get(key):
                continue
            if current != managed.get(key):
                raise Conflict(f'Local change or broken link: {path}. Preserve it in '
                               f'{self.local / key} (regular files only), or resolve the conflict manually.')
            changes[key] = current
        return files, desired, changes, migrate_shell

    def restore(self, tx, changes, before, after):
        for key in changes:
            dst = self.target(key)
            src = tx / before / key
            directory(src.parent)
            if signature(src) != changes[key][before]:
                raise Conflict(f'Backup changed: {key}; backups are in {tx}')
            if signature(dst) not in (changes[key][before], changes[key][after]):
                raise Conflict(f'File changed before recovery: {dst}; backups are in {tx}')
        for key in changes:
            dst = self.target(key)
            current = signature(dst)
            if current == changes[key][before]:
                continue
            if current != changes[key][after]:
                raise Conflict(f'File changed during recovery: {dst}; backups are in {tx}')
            place(tx / before / key, dst)
        self.pending.unlink()

    def apply(self, tx, changes, reverse, next_id, dry_run=False):
        before, after = ('after', 'before') if reverse else ('before', 'after')
        ordered = sorted(changes, reverse=reverse)
        for key in ordered:
            src, dest = tx / before / key, tx / after / key
            directory(src.parent)
            directory(dest.parent)
            dst = self.target(key)
            if signature(dst) != changes[key][before]:
                raise Conflict(f'File changed since staging: {dst}; no files switched.')
            if signature(dest) != changes[key][after]:
                raise Conflict(f'Staged snapshot changed: {key}; no files switched.')
            if signature(src) != changes[key][before]:
                raise Conflict(f'Backup changed: {key}; no files switched.')
            if key == SHELL and kind(dest) == 'link':
                linked = (dst.parent / os.readlink(dest)).resolve()
                if linked != REPO / 'quickshell' or not linked.is_dir():
                    raise Conflict(f'Cannot restore a broken or relocated Quickshell link: {dst}')
        if dry_run:
            return
        write_json(self.pending, {'release': tx.name, 'rollback': reverse})
        applied = {}
        try:
            for key in ordered:
                dst = self.target(key)
                if signature(dst) != changes[key][before]:
                    raise Conflict(f'File changed during switch: {dst}')
                applied[key] = changes[key]
                place(tx / after / key, dst)
            write_json(self.active, next_id)
        except BaseException:
            if not kind(self.active) or read_json(self.active) != next_id:
                self.restore(tx, dict(reversed(applied.items())), before, after)
            raise
        self.pending.unlink()

    def deploy(self, args):
        previous = read_json(self.active) if kind(self.active) else None
        if kind(self.pending) is not None:
            if not args.rollback or args.dry_run:
                raise Conflict(f'Interrupted deployment: run --rollback to recover, or inspect {self.pending}.')
            pending = read_json(self.pending)
            tx, info = self.load(pending['release'])
            reverse = pending['rollback']
            before, after = ('after', 'before') if reverse else ('before', 'after')
            start, end = (tx.name, info['previous']) if reverse else (info['previous'], tx.name)
            if previous == end:
                self.pending.unlink()
                print('Finished bookkeeping for the already published transaction; no files changed.')
            elif previous == start:
                self.restore(tx, dict(sorted(info['changes'].items(), reverse=not reverse)), before, after)
                print(f'Restored files from the interrupted transaction. Backups: {tx}')
            else:
                raise Conflict(f'Active release does not match interrupted transaction: {tx}')
            return
        tx, old = self.load(previous) if previous is not None else (None, {})
        if args.rollback:
            if not tx:
                raise Conflict('No managed release to roll back')
            if old['previous'] is not None:
                self.load(old['previous'])
            if INCLUDE in old['changes'] and old['changes'][INCLUDE]['before'] is None:
                print('Before using this rollback, remove require("yozora.baseline") from your personal Lua.')
            self.apply(tx, old['changes'], True, old['previous'], args.dry_run)
            if args.dry_run:
                print(f'Would roll back {tx.name} ({len(old["changes"])} changed paths).')
                return
            print(f'Rolled back {tx.name}; overrides and system settings were not changed.')
            return
        for var in ('HYPRLAND_CONFIG', 'QUICKSHELL_CONFIG'):
            if os.environ.get(var):
                raise Conflict(f'{var} is set; review your custom session launch path before deploying.')
        files, desired, changes, migrate_shell = self.plan(old, args.keep_lua)
        if old and not changes and old['managed'] == desired:
            print('Yozora config is already up to date.')
            return
        if args.dry_run:
            print(f'Would stage migration v{VERSION} ({len(changes)} changed paths):')
            for key in changes:
                print(f'  {self.target(key)}')
            return
        tx = Path(tempfile.mkdtemp(prefix='release-', dir=self.state))
        committed = False
        try:
            for key, (data, mode) in files.items():
                staged = tx / 'snapshot' / key
                staged.parent.mkdir(parents=True, exist_ok=True)
                if mode is None:
                    staged.symlink_to(os.fsdecode(data))
                else:
                    staged.write_bytes(data)
                    staged.chmod(mode)
                if signature(staged) != desired[key]:
                    raise Conflict(f'Snapshot validation failed: {key}')
            verify_lua(tx / 'snapshot/config', INCLUDE in files)
            for key, current in changes.items():
                dst = self.target(key)
                if signature(dst) != current:
                    raise Conflict(f'File changed while staging: {dst}')
                before, after = tx / 'before' / key, tx / 'after' / key
                before.parent.mkdir(parents=True, exist_ok=True)
                after.parent.mkdir(parents=True, exist_ok=True)
                copy(dst, before)
                if key == SHELL and migrate_shell:
                    copy(tx / 'snapshot' / key, after)
                elif key in files:
                    copy(tx / 'snapshot' / key, after)
                changes[key] = {'before': current, 'after': signature(after)}
            write_json(tx / 'manifest.json', {'version': VERSION, 'previous': previous,
                       'roots': {k: str(v) for k, v in self.roots.items()}, 'managed': desired,
                       'changes': changes})
            self.apply(tx, changes, False, tx.name)
            committed = True
        finally:
            if not committed and kind(self.pending) is None:
                # Keep the release if state was published but cleanup was interrupted.
                if not kind(self.active) or read_json(self.active) != tx.name:
                    shutil.rmtree(tx)
        print(f'Yozora config installed. Release and backups: {tx}')
        if INCLUDE in files:
            print(f'Review {self.target(INCLUDE)} for overlapping settings and startup commands. '
                  '\nTo opt in, add require("yozora.baseline") to your Lua config.')
        print(f'Local overrides: {self.local}/{{config,data}} (copy in, then run --update).')
        print('No system changes or reload. Use --doctor to check dependencies, and --packages '
              'or --services only if wanted. Review custom launch paths, then log into a new '
              'Hyprland session and run --doctor again.')


def main():
    parser = argparse.ArgumentParser(prog='install.sh', description='Install Yozora config only by default.')
    operation = parser.add_mutually_exclusive_group()
    operation.add_argument('--update', action='store_true', help='stage and apply the current release')
    operation.add_argument('--rollback', action='store_true', help='restore the previous managed files')
    operation.add_argument('--review-lua', action='store_true', help='print the standalone baseline for manual review')
    parser.add_argument('--dry-run', action='store_true', help='check for conflicts and show changes without writing')
    parser.add_argument('--keep-lua', action='store_true', help='keep personal Lua and install a reviewable baseline module')
    parser.epilog = ('Config switches require bubblewrap (bwrap) for offline Lua verification. '
                     'Use --doctor, --packages or --services on its own for session setup.')
    args = parser.parse_args()
    if args.review_lua:
        sys.stdout.buffer.write(baseline('hypr/hyprland.lua'))
        return
    if args.rollback and args.keep_lua:
        parser.error('--keep-lua cannot be used with --rollback')
    os.umask(0o077)
    deployment = Deployment()
    if args.dry_run:
        deployment.deploy(args)
    else:
        deployment.state.mkdir(parents=True, exist_ok=True)
        fd = os.open(deployment.state, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            deployment.deploy(args)
        finally:
            os.close(fd)


if __name__ == '__main__':
    try:
        main()
    except (Conflict, OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f'Yozora: {error}')
