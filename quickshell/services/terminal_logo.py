"""Replace only the Fastfetch logo owned by Yozora, preserving the JSONC body."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

if __package__:
    from .image_import import import_image
else:
    from image_import import import_image

ROOT = Path(os.getenv('XDG_CONFIG_HOME') or Path.home()/'.config')/'fastfetch'
CONFIG = ROOT/'config.jsonc'
HEADER = '{\n  "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",\n\n'
DEFAULT = '{\n    "type": "kitty",\n    "source": "~/.config/fastfetch/logo.png", // change to your distro if you want\n    "width": 20,\n    "padding": {\n      "top": 4,\n      "left": 2\n    }\n  }'


if ROOT != Path.home()/'.config/fastfetch':
    DEFAULT = DEFAULT.replace('"~/.config/fastfetch/logo.png"', json.dumps(str(ROOT/'logo.png')))


def fetch(*args):
    return subprocess.check_output(['fastfetch', '--config', 'none', *args], text=True, timeout=5)


def block(mode, value):
    if mode == 'default':
        return DEFAULT
    if mode == 'off':
        return '{"type": "none"}'
    if mode == 'builtin':
        return json.dumps(dict(type='builtin', source=value))
    if mode == 'image' and re.fullmatch(r'[a-f0-9]{64}\.png', value):
        return json.dumps(dict(type='kitty', source=str(ROOT/'logos'/value), width=20, padding=dict(top=4, left=2)))
    raise ValueError('Invalid logo selection.')


def read():
    if CONFIG.is_symlink() or not CONFIG.is_file() or CONFIG.stat().st_nlink != 1:
        raise ValueError('A regular Yozora Fastfetch config is required.')
    raw = CONFIG.read_bytes()
    text = raw.decode()
    prefix = HEADER + '  "logo": '
    if text.startswith(prefix + DEFAULT + ','):
        return raw, 'default', '', text[len(prefix + DEFAULT):]
    if text.startswith(prefix):
        obj, end = json.JSONDecoder().raw_decode(text, len(prefix))
        if isinstance(obj, dict):
            mode = {'none': 'off', 'kitty': 'image', 'builtin': 'builtin'}.get(obj.get('type'), '')
            value = str(obj.get('source', ''))
            if mode == 'image':
                value = Path(value).name
            if mode and text.startswith(prefix + block(mode, value) + ','):
                return raw, mode, value, text[end:]
    raise ValueError('Custom Fastfetch configuration detected. No changes made.')


def handle(action, mode='', value='', revision=''):
    names = re.findall(r'^\d+\)\s+"([^"]+)"', fetch('--list-logos').split('Custom logos:')[0], re.M)
    if action == 'preview':
        if mode not in names:
            raise ValueError('Unknown built-in logo.')
        art = fetch('--logo-type', 'builtin', '--logo', mode, '--structure', 'break', '--pipe', 'true')
        return dict(art='\n'.join(line.rstrip() for line in art.rstrip().splitlines()), name=mode)
    raw, current, saved, body = read()
    if action == 'apply':
        if hashlib.sha256(raw).hexdigest() != revision:
            raise ValueError('Fastfetch changed. Reload before applying.')
        if mode == 'builtin' and value not in names:
            raise ValueError('Choose a built-in logo.')
        if mode == 'image':
            from PIL import Image
            try:
                value = import_image(value, ROOT/'logos')
            except Image.DecompressionBombError as error:
                raise ValueError('Choose a smaller image.') from error
        data = (HEADER + '  "logo": ' + block(mode, value) + body).encode()
        with tempfile.NamedTemporaryFile(dir=ROOT, delete=False) as out:
            out.write(data)
        temp = Path(out.name)
        try:
            temp.chmod(CONFIG.stat().st_mode & 0o777)
            if read()[0] != raw:
                raise ValueError('Fastfetch changed. Reload before applying.')
            os.replace(temp, CONFIG)
        finally:
            temp.unlink(missing_ok=True)
        raw, current, saved, body = read()
    return dict(mode=current, value=saved, revision=hashlib.sha256(raw).hexdigest(), names=names,
                original=(ROOT/'logo.png').as_uri(), image=(ROOT/'logos'/saved).as_uri() if current == 'image' else '',
                info=fetch('--logo', 'none', '--structure', 'os:kernel:wm:cpu:memory').strip())


if __name__ == '__main__':
    try:
        if sys.argv[1] == 'apply':
            with (ROOT/'.yozora.lock').open('a') as lock:
                fcntl.flock(lock, fcntl.LOCK_EX)
                result = handle(*sys.argv[1:])
        else:
            result = handle(*sys.argv[1:])
        print(json.dumps(result))
    except ImportError:
        print(json.dumps(dict(error='Install python-pillow to import images.')))
    except (OSError, subprocess.SubprocessError, ValueError, TypeError) as error:
        print(json.dumps(dict(error=str(error) if isinstance(error, ValueError) else 'Check Fastfetch, file permissions and the selected image.')))
