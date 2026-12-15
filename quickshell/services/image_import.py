import hashlib
import os
from pathlib import Path
import tempfile
from urllib.parse import unquote, urlsplit


def import_image(url, folder):
    from PIL import Image, ImageOps
    link = urlsplit(url)
    if link.scheme != 'file' or link.netloc not in ('', 'localhost'):
        raise ValueError('Choose a local image.')
    path = Path(unquote(link.path))
    if not path.is_file():
        raise ValueError('Image not found.')
    if path.stat().st_size > 64 * 1024 * 1024:
        raise ValueError('Select an image smaller than 64 MiB.')
    folder.mkdir(parents=True, exist_ok=True)
    with Image.open(path, formats=['JPEG', 'PNG', 'WEBP']) as image:
        if image.width * image.height > 48000000:
            raise ValueError('Choose an image below 48 megapixels.')
        with tempfile.NamedTemporaryFile(dir=folder) as out:
            ImageOps.exif_transpose(image).convert('RGBA' if image.has_transparency_data else 'RGB').save(out, 'PNG')
            out.seek(0)
            name = hashlib.file_digest(out.file, 'sha256').hexdigest() + '.png'
            out.seek(0)
            if not (folder/name).exists():
                os.link(out.name, folder/name)
    return name
