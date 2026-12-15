"""Keep wallpaper choices separate from the user's Hyprpaper rules."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from urllib.parse import unquote, urlsplit

if __package__:
    from .displays import monitors, active, run, save
else:
    from displays import monitors, active, run, save

CONFIG = Path(os.environ.get('XDG_CONFIG_HOME') or Path.home()/'.config')
ROOT = CONFIG / 'yozora'
PREFS = ROOT / 'wallpapers.json'
GALLERY = ROOT / 'wallpapers'
DEFAULT = CONFIG / 'hypr/images/wallpaper.png'


def picture(name):
    if isinstance(name, str) and Path(name).name == name and name.endswith('.png') and (GALLERY/name).is_file():
        return GALLERY/name
    return DEFAULT


def import_image(url):
    from PIL import Image, ImageOps
    link = urlsplit(url)
    if link.scheme != 'file' or link.netloc not in ('', 'localhost'):
        raise ValueError('Choose a local image.')
    path = Path(unquote(link.path))
    if not path.is_file():
        raise ValueError('Image not found.')
    if path.stat().st_size > 64 * 1024 * 1024:
        raise ValueError('Select an image smaller than 64 MiB.')
    GALLERY.mkdir(exist_ok=True)
    with Image.open(path, formats=['JPEG', 'PNG', 'WEBP']) as image:
        if image.width * image.height > 48000000:
            raise ValueError('Choose an image below 48 megapixels.')
        with tempfile.NamedTemporaryFile(dir=GALLERY) as out:
            ImageOps.exif_transpose(image).convert('RGB').save(out, 'PNG')
            out.seek(0)
            name = hashlib.file_digest(out.file, 'sha256').hexdigest() + '.png'
            out.seek(0)
            if not (GALLERY/name).exists():
                os.link(out.name, GALLERY/name)
    return name


def selected(prefs, identity):
    return picture(prefs.get(identity, prefs.get('default', '')))


def current():
    return dict(line.split(': ', 1) for line in run('hyprctl', 'hyprpaper', 'listactive').splitlines() if ': ' in line)


def apply(wanted):
    before = current()
    if not before and wanted:
        raise ValueError('Hyprpaper is not ready. Start it and try again.')
    changed = []
    try:
        for name, path in wanted.items():
            if before.get(name) == str(path):
                continue
            if not path.is_file():
                raise ValueError('Wallpaper is missing.')
            run('hyprctl', 'hyprpaper', 'wallpaper', f'{name},{path},cover')
            changed.append(name)
        for _ in range(15):
            actual = current()
            if all(actual.get(name) == str(path) for name, path in wanted.items()):
                return
            time.sleep(.1)
        raise ValueError('Hyprpaper did not confirm the wallpaper.')
    except (ValueError, OSError, subprocess.SubprocessError):
        for name in changed:
            if name in before:
                run('hyprctl', 'hyprpaper', 'wallpaper', f'{name},{before[name]},cover')
        raise


def handle(action, target='default', value=''):
    prefs = json.loads(PREFS.read_text()) if PREFS.exists() else {}
    if not isinstance(prefs, dict):
        raise ValueError('Invalid wallpaper preferences.')
    if action == 'restore' and not prefs:
        return {}
    screens = [m for m in monitors() if active(m)]
    if action == 'import':
        from PIL import Image
        try:
            value = import_image(value)
        except Image.DecompressionBombError as error:
            raise ValueError('Choose an image below 48 megapixels.') from error
    if action in ('apply', 'reset', 'restore'):
        if target != 'default' and not any(m['identity'] == target for m in screens):
            raise ValueError('Display disconnected. Refresh the list.')
        if action == 'apply':
            if value != picture(value).name:
                raise ValueError('Image unavailable. Import it again.')
            prefs[target] = value
        if action == 'reset':
            prefs.pop(target, None)
        wanted = {m['name']: selected(prefs, m['identity']) for m in screens
                  if target == 'default' or m['identity'] == target}
        apply(wanted)
        if action != 'restore':
            save(PREFS, prefs)
    images = [DEFAULT, *sorted(GALLERY.glob('*.png'))]
    return dict(images=[dict(name=p.name, url=p.as_uri()) for p in images], prefs=prefs, imported=value,
                screens=[dict(id=m['identity'], name=m['name']) for m in screens])


def lock():
    args = ['hyprlock']
    try:
        prefs = json.loads(PREFS.read_text())
        template = (CONFIG/'hypr/hyprlock.conf').read_text()
        start = template.index('background {')
        end = template.index('}', start) + 1
        backgrounds = []
        for m in monitors():
            if active(m):
                image = selected(prefs, m['identity'])
                backgrounds.append(template[start:end].replace('monitor =', 'monitor = ' + m['name'])
                                   .replace('~/.config/hypr/images/wallpaper.png', str(image)))
        if backgrounds and prefs and '# Yozora lock' in template:
            with tempfile.NamedTemporaryFile(mode='w', dir=os.environ['XDG_RUNTIME_DIR'], delete=False) as file:
                file.write(template[:start] + '\n'.join(backgrounds) + template[end:])
            config = Path(os.environ['XDG_RUNTIME_DIR'])/'yozora-lock.conf'
            os.replace(file.name, config)
            args.extend(['-c', str(config)])
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.SubprocessError):
        pass  # Missing preferences must never prevent locking.
    os.execvp('hyprlock', args)


if __name__ == '__main__':
    os.umask(0o077)
    if sys.argv[1] == 'lock':
        lock()
    try:
        ROOT.mkdir(parents=True, exist_ok=True)
        with (ROOT/'wallpaper.lock').open('a') as mutex:
            fcntl.flock(mutex, fcntl.LOCK_EX)
            print(json.dumps(handle(*sys.argv[1:])))
    except ImportError:
        print(json.dumps(dict(error='Install python-pillow to import images.')))
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        print(json.dumps(dict(error=str(error) if isinstance(error, ValueError) else 'Check the image and Hyprpaper session.')))
