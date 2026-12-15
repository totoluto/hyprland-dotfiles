"""Copy release files individually; the release never owns entire user directories."""
import hashlib
import json
import os
from pathlib import Path
import tempfile


def digest(data):
    return hashlib.sha256(data).hexdigest() if data is not None else None


def safe(path):
    if not path.is_absolute() or '..' in path.parts or path.resolve() != path or path.is_symlink():
        raise ValueError(f'Refusing linked or ambiguous path: {path}')
    return path


def read(path):
    safe(path)
    if not path.exists():
        return None
    if not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError(f'Not an independent file: {path}')
    return path.read_bytes()


def replace(path, data, mode=0o600):
    safe(path)
    if data is None:
        path.unlink(missing_ok=True)
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        temp = Path(out.name)
        try:
            out.write(data)
            out.flush()
            os.fchmod(out.fileno(), mode)
            os.fsync(out.fileno())
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def xdg(kind, fallback):
    return safe(Path(os.getenv('XDG_' + kind + '_HOME') or Path.home()/fallback))


class Install:
    def __init__(self):
        self.roots = dict(config=xdg('CONFIG', '.config'), data=xdg('DATA', '.local/share'),
                          bin=safe(Path.home()/'.local/bin'), home=safe(Path.home()))
        self.state = safe(xdg('STATE', '.local/state')/'yozora/installer')
        self.manifest = self.state/'installed.json'
        self.journal = self.state/'pending.json'
        self.paths = {k: str(v) for k, v in self.roots.items()}

    def target(self, key):
        if key == 'manifest':
            return self.manifest
        root, sep, name = key.partition('/')
        if not sep or not name or Path(name).is_absolute() or '..' in Path(name).parts or Path(name).as_posix() != name:
            raise ValueError(f'Invalid release path: {key}')
        if (root == 'home' and name != '.zshrc') or (root == 'bin' and name != 'yozora'):
            raise ValueError(f'Invalid destination: {key}')
        return safe(self.roots[root]/name)

    def load(self):
        self.before = read(self.manifest)
        self.old = json.loads(self.before) if self.before else {'files': {}}
        if self.old.get('roots', self.paths) != self.paths:
            raise ValueError('XDG paths changed. Restore the original environment before updating.')

    def plan(self, version, files, zsh, sddm):
        self.changes = {}
        self.conflicts = []
        managed = {}
        legacy = self.target('config/hypr/hyprland.conf')
        legacy_data = read(legacy)
        if legacy_data is not None:
            self.conflicts.append(legacy)
            self.changes['config/hypr/hyprland.conf'] = (digest(legacy_data), None)
            print('Legacy Hyprland config: back up and remove before switching to Lua.', legacy)
        if zsh:
            key = 'home/.zshrc'
            original = read(self.target(key)) or b''
            if b'# Yozora Fastfetch' not in original and not any(line.strip() == b'fastfetch' for line in original.splitlines()):
                files[key] = original + b'\n# Yozora Fastfetch\n[[ -o interactive && $TERM == xterm-kitty ]] && fastfetch\n'
        for key in sorted(files.keys() | self.old['files'].keys()):
            path = self.target(key)
            data = files.get(key)
            actual = read(path)
            prior = self.old['files'].get(key)
            if data is not None and key != 'home/.zshrc':
                managed[key] = digest(data)
            if key == 'config/fastfetch/config.jsonc' and data and actual and prior and digest(actual) != prior:
                print('Keeping personalized Fastfetch config:', path)
                continue
            if actual == data and not (key == 'bin/yozora' and data and not os.access(path, os.X_OK)):
                continue
            if actual is not None and digest(actual) != prior:
                if data is None or digest(data) == prior:
                    print('Keeping local edit:', path)
                    continue
                self.conflicts.append(path)
            self.changes[key] = (digest(actual), data)
        self.record = dict(version=version, roots=self.paths, files=managed, sddm=sddm)
        print(f'{len(self.changes)} changes. Config: {self.roots["config"]}, data: {self.roots["data"]}')
        for path in self.conflicts:
            if path != legacy:
                print('Back up and replace:', path)

    def recover(self):
        record = json.loads(read(self.journal))
        if record['roots'] != self.paths:
            raise ValueError('Cannot recover under different XDG paths.')
        folder = safe(self.state/record['backup'])
        if folder.parent != self.state:
            raise ValueError('Invalid backup path.')
        for key, entry in reversed(record['files'].items()):
            path = self.target(key)
            current = digest(read(path))
            if current == entry['before']:
                continue
            if current != entry['after']:
                raise ValueError(f'File changed during recovery: {path}. Inspect {folder}')
            data = read(folder/key) if entry['before'] else None
            if digest(data) != entry['before']:
                raise ValueError(f'Damaged backup: {folder/key}')
            replace(path, data, entry['mode'])
        self.journal.unlink()
        print('Restored interrupted user file transaction.')

    def commit(self):
        if self.old == self.record and not self.changes:
            print('Already up to date.')
            return
        folder = Path(tempfile.mkdtemp(prefix='backup-', dir=self.state))
        self.changes['manifest'] = (digest(self.before), json.dumps(self.record, sort_keys=True).encode())
        journal = {}
        for key, (before, data) in self.changes.items():
            path = self.target(key)
            actual = read(path)
            if digest(actual) != before:
                raise ValueError(f'Changed during review: {path}')
            mode = path.stat().st_mode & 0o777 if actual is not None else 0o600
            if actual is not None:
                replace(folder/key, actual)
            journal[key] = dict(before=before, after=digest(data), mode=mode)
        print('Backup:', folder)
        replace(self.journal, json.dumps(dict(roots=self.paths, backup=folder.name, files=journal)).encode())
        try:
            for key, (before, data) in self.changes.items():
                path = self.target(key)
                if digest(read(path)) != before:
                    raise ValueError(f'Changed during installation: {path}')
                replace(path, data, 0o755 if key == 'bin/yozora' else journal[key]['mode'])
                if read(path) != data:
                    raise ValueError(f'Verification failed: {path}')
            self.journal.unlink()
        except BaseException:
            self.recover()
            raise
