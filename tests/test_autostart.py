import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from quickshell.services import autostart as auto


class AutostartTests(unittest.TestCase):
    def test_arguments_are_literal(self):
        row = dict(kind='command', target='"~/My Scripts/start" "$HOME" ; touch file', workspace=0, classes='')
        self.assertEqual(auto.argv(row), [str(Path.home()/'My Scripts/start'), '$HOME', ';', 'touch', 'file'])

    def test_missing_script_does_not_block_other_entries(self):
        rows = [dict(kind='command', target='/gone'), dict(kind='app', target='discord')]
        with (patch.object(auto, 'load', return_value=rows),
              patch.object(auto.subprocess, 'Popen', side_effect=[FileNotFoundError(), None]) as launch,
              patch('sys.stderr')):
            auto.start()
        self.assertEqual(launch.call_args.args[0], ['gtk-launch', '--', 'discord'])

    def test_save_and_conflicts(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(auto, 'FILE', Path(folder)/'autostart.tsv'):
            app = dict(kind='app', target='discord', workspace=2, classes='discord,DiscordSplash')
            auto.save([app], [])
            self.assertEqual(auto.load(), [app])
            with self.assertRaises(ValueError):
                auto.save([], [])
            for change in [dict(classes=''), dict(classes='.*'), dict(workspace=11),
                           dict(target='a\nb'), dict(kind='script'), dict(workspace=True)]:
                with self.assertRaises(ValueError):
                    auto.save([app | change], [app])
            with self.assertRaises(ValueError):
                auto.save([app, dict(app, target='other', classes='DISCORD', workspace=3)], [app])
            self.assertEqual(auto.load(), [app])
            auto.save([], [app])
            self.assertEqual(auto.load(), [])
