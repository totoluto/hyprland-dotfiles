import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from quickshell.services import shortcuts, wallpaper


class PersonalizationTests(unittest.TestCase):
    def test_lock_without_wallpaper_preferences(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            session = root/'hypr/test/yozora-displays.json'
            wallpaper.save(session, {'primary': 'DP-2'})
            screens = [dict(name=name, identity=name, disabled=False, mirror='') for name in ('DP-1', 'DP-2')]
            with (patch.multiple(wallpaper, CONFIG=Path(__file__).parents[1], PREFS=root/'missing.json'),
                  patch.dict(wallpaper.os.environ, XDG_RUNTIME_DIR=folder, HYPRLAND_INSTANCE_SIGNATURE='test'),
                  patch.object(wallpaper, 'monitors', return_value=screens), patch.object(wallpaper.os, 'execvp') as run):
                wallpaper.lock()
            config = root/'yozora-lock.conf'
            run.assert_called_once_with('hyprlock', ['hyprlock', '-c', str(config)])
            backgrounds, widgets = config.read_text().split('label {', 1)
            self.assertIn('monitor = DP-1', backgrounds)
            self.assertIn('monitor = DP-2', backgrounds)
            self.assertEqual(set(line.strip() for line in widgets.splitlines() if 'monitor =' in line), {'monitor = DP-2'})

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

    def test_failed_reload_restores_prior_preferences(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path = root/'shortcuts.tsv'
            path.write_text('Files\tSUPER + X\n')
            rows = {'Launcher': dict(default='SUPER + D')}
            with (patch.multiple(shortcuts, ROOT=root, FILE=path),
                  patch.object(shortcuts, 'read_binds', return_value=(rows, {'SUPER + L': ['Lock']})),
                  patch.object(shortcuts, 'ctl', return_value='') as ctl,
                  patch.object(shortcuts.time, 'sleep')):
                for name, key in [('Launcher', 'SUPER + L'), ('Unknown', 'SUPER + D'), ('Launcher', 'M')]:
                    with self.assertRaises(ValueError):
                        shortcuts.update(name, key)
                ctl.assert_not_called()
                with self.assertRaisesRegex(ValueError, 'Reload failed'):
                    shortcuts.update('Launcher', 'SUPER + G')
                self.assertEqual(path.read_text(), 'Files\tSUPER + X\n')
