import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from cli import build, deployment, release, system


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.home = self.root/'home with spaces'
        self.home.mkdir()
        self.config = self.home/'.config'
        self.installed = self.home/'.local/bin/yozora'
        tools = self.root/'tools'
        tools.mkdir()
        # Only provider boundaries are simulated. Never invoke real sudo in the test.
        for name, code in [('pacman', 'test "$1" = -T'), ('systemctl',
                'case "$*" in *UnitFileState*) echo enabled;; *ActiveState*) echo active;; *) exit 1;; esac'),
                ('sudo', 'exit 99')]:
            tool = tools/name
            tool.write_text('#!/bin/sh\n' + code + '\n')
            tool.chmod(0o755)
        self.env = dict(HOME=str(self.home), PATH=f'{tools}:/usr/bin', TMPDIR=str(self.root), LANG='C.UTF-8')

    def call(self, *args, answers='', success=True):
        result = subprocess.run(args, env=self.env, cwd=self.home, capture_output=True,
                                input=answers, text=True, timeout=60)
        self.assertEqual(result.returncode == 0, success, (result.stdout[-600:], result.stderr[-800:]))
        return result.stdout + result.stderr

    @unittest.skipUnless(Path('/usr/bin/Hyprland').exists(), 'requires Arch with Hyprland and bubblewrap')
    def test_standalone_install_then_local_update(self):
        one, two = self.root/'one', self.root/'two'
        build.build('1.0.0', one)
        build.build('1.1.0', two)
        with ZipFile(one, 'a') as release:
            release.writestr('config/quickshell/retired.qml', 'old')
        with ZipFile(two, 'a') as release:
            release.writestr('config/quickshell/new.qml', 'new')
        self.call(one, 'install', '--dry-run')
        self.assertEqual(list(self.home.iterdir()), [])
        kitty = self.config/'kitty/kitty.conf'
        kitty.parent.mkdir(parents=True)
        kitty.write_text('personal')
        self.call(one, 'install', answers='n\n', success=False)
        self.assertEqual(kitty.read_text(), 'personal')
        self.call(one, 'install', '--zsh', answers='y\ny\n')
        one.unlink()
        self.assertIn('1.0.0', self.call(self.installed, 'version'))
        self.assertEqual(next(self.home.glob('.local/state/yozora/installer/backup-*/config/kitty/kitty.conf')).read_text(), 'personal')
        self.assertIn('fastfetch', (self.home/'.zshrc').read_text())
        self.assertFalse(any(p.is_symlink() for p in self.home.rglob('*')))
        prefs = self.config/'yozora/appearance.json'
        prefs.parent.mkdir(exist_ok=True)
        prefs.write_text('{"quiet":true}')
        kitty.write_text('local edit')
        self.call(self.installed, 'update', '--file', two, '--dry-run')
        self.assertIn('1.0.0', self.call(self.installed, 'version'))
        self.call(self.installed, 'update', '--file', two)
        self.assertEqual(self.installed.read_bytes(), two.read_bytes())
        two.unlink()
        self.assertIn('1.1.0', self.call(self.installed, 'version'))
        self.assertIn('Already up to date', self.call(self.installed, 'update', '--bundled'))
        self.assertEqual(prefs.read_text(), '{"quiet":true}')
        self.assertEqual(kitty.read_text(), 'local edit')
        self.assertFalse((self.config/'quickshell/retired.qml').exists())
        self.assertEqual((self.config/'quickshell/new.qml').read_text(), 'new')
        self.assertTrue((self.config/'quickshell/shell.qml').is_file())
        self.assertTrue((self.home/'.local/share/applications/yozora-settings.desktop').is_file())
        self.assertTrue((self.home/'.local/share/themes/Tokyonight-Moon/gnome-shell/no-events.svg').is_file())

    def test_refuse_links_and_recover_failed_transaction(self):
        with patch.dict(os.environ, self.env, clear=True):
            store = deployment.Install()
            store.state.mkdir(parents=True)
            store.load()
            target = self.config/'kitty'
            target.parent.mkdir()
            target.symlink_to(self.root)
            with self.assertRaises(ValueError):
                store.target('config/kitty/kitty.conf')
            target.unlink()
            target.mkdir()
            old = target/'kitty.conf'
            old.write_bytes(b'previous')
            files = {'config/kitty/kitty.conf': b'changed', 'config/kitty/second': b'new'}
            store.plan('1.0.0', files, False, False)
            original = deployment.replace
            def fail(path, data, *args):
                if path == target/'second':
                    raise OSError('simulated write failure')
                original(path, data, *args)
            with patch.object(deployment, 'replace', fail), self.assertRaises(OSError):
                store.commit()
            self.assertEqual(old.read_bytes(), b'previous')
            self.assertFalse(store.manifest.exists())
            self.assertFalse(store.journal.exists())

    def test_preserve_preferences_conflicts_and_removed_files(self):
        with patch.dict(os.environ, self.env, clear=True):
            store = deployment.Install()
            store.state.mkdir(parents=True)
            store.load()
            cfg = 'config/fastfetch/config.jsonc'
            managed = 'config/kitty/kitty.conf'
            retired = 'config/quickshell/retired.qml'
            store.plan('1.0.0', {cfg: b'logo', managed: b'default', retired: b'v1'}, False, False)
            store.commit()
            store.load()
            for key in (cfg, managed, retired):
                store.target(key).write_bytes(b'personal')
            store.plan('1.1.0', {cfg: b'new logo', managed: b'changed upstream'}, False, False)
            self.assertEqual(store.conflicts, [store.target(managed)])
            self.assertNotIn(retired, store.changes)
            self.assertNotIn(cfg, store.changes)
            store.target(managed).write_bytes(b'changed during review')
            with self.assertRaisesRegex(ValueError, 'Changed during review'):
                store.commit()
            self.assertEqual(store.target(managed).read_bytes(), b'changed during review')

    def test_github_digest_is_required_before_running_update(self):
        import json
        asset = {'name': 'yozora', 'digest': 'sha256:' + '0'*64}
        meta = {'tag_name': 'v2.0.0', 'draft': False, 'prerelease': False, 'assets': [asset]}
        with patch.object(release, 'download', side_effect=[json.dumps(meta), b'changed']):
            with self.assertRaisesRegex(ValueError, 'checksum'):
                release.latest()
        asset['digest'] = 'sha256:' + deployment.digest(b'checked')
        with patch.object(release, 'download', side_effect=[json.dumps(meta), b'checked']):
            self.assertEqual(release.latest(), (b'checked', '2.0.0'))

    def test_packages_require_consent_and_recheck(self):
        with patch.object(system, 'missing', side_effect=[['kitty'], ['kitty']]), patch.object(system.subprocess, 'run') as run:
            with patch('builtins.input', return_value='n'), self.assertRaises(ValueError):
                system.dependencies(False, False)
            run.assert_not_called()
            with patch('builtins.input', return_value='y'), patch.object(system, 'missing', return_value=['kitty']), self.assertRaises(ValueError):
                system.dependencies(False, False)
            run.assert_called_once_with(['sudo', 'pacman', '-S', '--needed', '--', 'kitty'], check=True)
