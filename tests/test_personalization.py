import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from quickshell.services import wallpaper


class PersonalizationTests(unittest.TestCase):
    def test_missing_override_and_reset(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            with patch.multiple(wallpaper, GALLERY=root, DEFAULT=root/'default.png'):
                image = root/'shared.png'
                image.touch()
                prefs = {'default': image.name, 'screen': 'missing.png'}
                self.assertEqual(wallpaper.selected(prefs, 'screen'), wallpaper.DEFAULT)
                prefs.pop('screen')
                self.assertEqual(wallpaper.selected(prefs, 'screen'), image)
                self.assertEqual(wallpaper.picture('../shared.png'), wallpaper.DEFAULT)
