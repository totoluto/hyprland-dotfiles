"""Only edit bindings opted in via yozora.shortcuts; never rewrite the Lua config."""
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

ROOT = Path(os.getenv('XDG_CONFIG_HOME') or Path.home()/'.config')/'yozora'
FILE = ROOT/'shortcuts.tsv'
MODS = {64: 'SUPER', 4: 'CTRL', 8: 'ALT', 1: 'SHIFT'}


def ctl(*args):
    return subprocess.check_output(['hyprctl', *args], text=True, timeout=5).strip()


def read_binds():
    rows = {}
    used = {}
    for b in json.loads(ctl('-j', 'binds')):
        mask = b['modmask']
        chord = ' + '.join([v for k, v in MODS.items() if mask & k] + [b['key']])
        desc = b.get('description', '').split('|')
        owner = 'another shortcut'
        if len(desc) == 3 and desc[0] == 'Yozora':
            _, owner, default = desc
            if owner in rows:
                raise ValueError('Duplicate action: ' + owner)
            rows[owner] = dict(name=owner, chord=chord, default=default)
        used.setdefault(chord.upper(), []).append(owner)
    return rows, used


def persist(values):
    with tempfile.NamedTemporaryFile(mode='w', dir=ROOT, delete=False) as out:
        for name, chord in values.items():
            out.write(name + '\t' + chord + '\n')
    os.replace(out.name, FILE)


def update(name, value):
    rows, used = read_binds()
    if name not in rows or not re.fullmatch(r'[\w -]+', name):
        raise ValueError('This action is not managed by Yozora.')
    row = rows[name]
    target = value or row['default']
    if value and not re.fullmatch(r'(?:(?:SUPER|CTRL|ALT) \+ )+(?:SHIFT \+ )?(?:[A-Z0-9]|F[1-9]|F1[0-2]|Return|space|Tab)', value):
        raise ValueError('Use Super, Ctrl or Alt with a letter, digit, F1–F12, Enter, Space or Tab.')
    if any(owner != name for owner in used.get(target.upper(), [])):
        raise ValueError('Already assigned to ' + ', '.join(used[target.upper()]) + '.')
    if ctl('configerrors'):
        raise ValueError('Fix existing Hyprland configuration errors first.')
    original = dict(line.split('\t', 1) for line in FILE.read_text().splitlines()) if FILE.exists() else {}
    changed = original.copy()
    if value and value != row['default']:
        changed[name] = value
    else:
        changed.pop(name, None)
    persist(changed)
    try:
        ctl('reload')
        for _ in range(20):
            time.sleep(.1)
            current, owners = read_binds()
            if owners.get(target.upper()) == [name] and not ctl('configerrors'):
                return current
        raise ValueError('Reload failed. Restored previous preferences.')
    except (OSError, ValueError, subprocess.SubprocessError):
        persist(original)
        ctl('reload')
        raise


if __name__ == '__main__':
    try:
        ROOT.mkdir(parents=True, exist_ok=True)
        with (ROOT/'shortcuts.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            rows = update(*sys.argv[1:]) if len(sys.argv) > 1 else read_binds()[0]
            print(json.dumps(dict(rows=list(rows.values()))))
    except (OSError, subprocess.SubprocessError, ValueError) as error:
        print(json.dumps(dict(error=str(error) if isinstance(error, ValueError) else 'Could not reach Hyprland.')))
