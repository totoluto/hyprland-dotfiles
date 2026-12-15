"""Fetch the stable release and let its verified installer handle the new payload."""
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.request import Request, urlopen
from zipfile import ZipFile

REPO = 'totoluto/hyprland-dotfiles'
LIMIT = 128 * 1024 * 1024


def version(value):
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', value):
        raise ValueError(f'Invalid stable version: {value!r}')
    return tuple(map(int, value.split('.')))


def download(url, limit):
    with urlopen(Request(url, headers={'User-Agent': 'yozora-updater'}), timeout=40) as response:
        data = response.read(limit + 1)
        if not response.url.startswith('https://') or len(data) > limit:
            raise ValueError('Invalid download or release too large.')
        return data


def latest():
    metadata = json.loads(download(f'https://api.github.com/repos/{REPO}/releases/latest', 2**20))
    tag = metadata['tag_name']
    number = tag.removeprefix('v')
    version(number)
    asset = next((a for a in metadata['assets'] if a['name'] == 'yozora'), None)
    if metadata['prerelease'] or metadata['draft'] or not asset or not asset.get('digest'):
        raise ValueError('Missing stable yozora asset or SHA-256 digest.')
    data = download(f'https://github.com/{REPO}/releases/download/{tag}/yozora', LIMIT)
    if asset['digest'] != 'sha256:' + hashlib.sha256(data).hexdigest():
        raise ValueError('Release checksum mismatch.')
    return data, number


def update(args, store):
    if store.journal.exists():
        raise ValueError('Interrupted operation: run yozora update --bundled first.')
    store.load()
    if not store.before:
        raise ValueError('Run the downloaded release with install first.')
    if args.file:
        if args.file.stat().st_size > LIMIT:
            raise ValueError('Update file too large.')
        data, expected = args.file.read_bytes(), None
    else:
        data, expected = latest()
    with ZipFile(io.BytesIO(data)) as release:
        if sum(item.file_size for item in release.infolist()) > LIMIT * 2:
            raise ValueError('Unpacked release too large.')
        target = release.read('VERSION').decode()
        if expected and target != expected:
            raise ValueError('Version does not match release tag.')
        if version(target) < version(store.old['version']):
            raise ValueError('Refusing a downgrade.')
        if release.testzip():
            raise ValueError('Corrupt update archive.')
    print(f'Yozora {store.old["version"]} → {target}', flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)/'yozora'
        path.write_bytes(data)
        flags = [flag for flag in ('--dry-run', '--sddm', '--zsh') if getattr(args, flag[2:].replace('-', '_'))]
        return subprocess.call(['/usr/bin/python3', '-I', str(path), 'update', '--bundled', *flags])
