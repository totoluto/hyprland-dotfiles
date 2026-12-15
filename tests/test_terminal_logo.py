import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from quickshell.services import terminal_logo as logo


class TerminalLogoTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name)/'config.jsonc'
        self.original = (Path(__file__).resolve().parents[1]/'fastfetch/config.jsonc').read_bytes()
        self.path.write_bytes(self.original)
        paths = patch.multiple(logo, ROOT=self.path.parent, CONFIG=self.path)
        paths.start()
        self.addCleanup(paths.stop)
        fetch = patch.object(logo, 'fetch', return_value='1) "CachyOS"')
        fetch.start()
        self.addCleanup(fetch.stop)

    def test_change_restore_and_stale_write(self):
        revision = logo.handle('list')['revision']
        builtin = logo.handle('apply', 'builtin', 'CachyOS', revision)
        self.assertEqual(builtin['value'], 'CachyOS')
        with self.assertRaises(ValueError):
            logo.handle('apply', 'off', '', revision)
        off = logo.handle('apply', 'off', '', builtin['revision'])
        self.assertEqual(off['mode'], 'off')
        logo.handle('apply', 'default', '', off['revision'])
        self.assertEqual(self.path.read_bytes(), self.original)

    def test_reject_unknown_config_and_logo(self):
        with self.assertRaises(ValueError):
            logo.handle('apply', 'builtin', '../file', logo.handle('list')['revision'])
        custom = self.original.replace(b'"width": 20', b'"width": 37')
        self.path.write_bytes(custom)
        with self.assertRaises(ValueError):
            logo.handle('apply', 'default')
        self.assertEqual(self.path.read_bytes(), custom)
