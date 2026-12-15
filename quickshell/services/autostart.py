"""Login entries shared with Hyprland's window placement rules."""
import fcntl
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

FILE = Path(os.getenv('XDG_CONFIG_HOME') or Path.home()/'.config')/'yozora/autostart.tsv'


def argv(row):
    target = row['target']
    if row['kind'] == 'app':
        return ['gtk-launch', '--', target]
    args = shlex.split(target)
    if not args or not args[0]:
        raise ValueError('Enter an executable or choose a script.')
    args[0] = os.path.expanduser(args[0])
    return args


def validate(rows):
    targets = set()
    assigned = {}
    for row in rows:
        workspace, classes, kind, target = (row[k] for k in ('workspace', 'classes', 'kind', 'target'))
        if type(workspace) is not int or not 0 <= workspace <= 10:
            raise ValueError('Choose a workspace from 1 to 10 or Default.')
        if kind not in ('app', 'command') or not isinstance(target, str) or not target.strip() or re.search(r'[\x00-\x1f]', target):
            raise ValueError('Invalid application or command.')
        if kind == 'app' and '/' in target:
            raise ValueError('Choose an installed application.')
        if (kind, target) in targets:
            raise ValueError('This entry is already in Autostart.')
        targets.add((kind, target))
        if not isinstance(classes, str) or (classes and not re.fullmatch(r'[A-Za-z0-9_. -]+(,[A-Za-z0-9_. -]+)*', classes)):
            raise ValueError('Enter comma-separated window classes, not patterns.')
        if workspace:
            for name in classes.lower().split(','):
                if not name.strip() or name != name.strip() or not any(c.isalnum() for c in name):
                    raise ValueError('Enter the window class for this workspace.')
                if assigned.setdefault(name, workspace) != workspace:
                    raise ValueError(f'{name} already has a different workspace.')
        argv(row)


def load():
    if not FILE.exists():
        return []
    rows = []
    with FILE.open() as source:
        for line in source:
            workspace, classes, kind, target = line.rstrip('\n').split('\t')
            rows.append(dict(workspace=int(workspace), classes=classes, kind=kind, target=target))
    validate(rows)
    return rows


def save(rows, previous):
    validate(rows)
    for row in rows:
        if row['kind'] == 'command' and row not in previous and not shutil.which(argv(row)[0]):
            raise ValueError('Executable not found. Make the script executable or specify its interpreter.')
    FILE.parent.mkdir(parents=True, exist_ok=True)
    with FILE.with_suffix('.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if load() != previous:
            raise ValueError('Autostart changed elsewhere. Reopen this page before saving.')
        with tempfile.NamedTemporaryFile(mode='w', dir=FILE.parent, delete=False) as out:
            for row in rows:
                print(row['workspace'], row['classes'], row['kind'], row['target'], sep='\t', file=out)
        os.replace(out.name, FILE)


def start():
    for row in load():
        try:
            subprocess.Popen(argv(row), cwd=Path.home(), stdin=subprocess.DEVNULL, start_new_session=True)
        except OSError as error:
            print(f'Autostart: {error}', file=sys.stderr)


if __name__ == '__main__':
    if sys.argv[1:] == ['start']:
        start()
    else:
        try:
            request = json.loads(sys.stdin.readline())
            if 'rows' in request:
                save(request['rows'], request['previous'])
            print(json.dumps(dict(rows=load())))
        except (OSError, ValueError, KeyError, TypeError) as error:
            print(json.dumps(dict(error=str(error))))
