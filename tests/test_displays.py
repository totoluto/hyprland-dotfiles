import copy
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from quickshell.services import displays as d


def screen(name, model, x=0, mode='1920x1080@60.00Hz', transform=0, scale=1):
    return dict(name=name, make='test', model=model, serial=model, id=x, x=x, y=0,
                width=int(mode.split('x')[0]), height=int(mode.split('x')[1].split('@')[0]),
                refreshRate=float(mode.split('@')[1][:-2]), availableModes=[mode],
                disabled=False, mirrorOf='none', scale=scale, transform=transform)


class Screens(unittest.TestCase):
    def setUp(self):
        self.raw = [screen('eDP-1', 'Laptop'), screen('HDMI-A-1', 'Projector', 1920)]
        self.outputs = d.normalize(self.raw)

    def test_mirror_id_zero_is_not_an_independent_screen(self):
        self.raw[1]['mirrorOf'] = '0'
        mirrored = d.normalize(self.raw)
        self.assertEqual(mirrored[1]['mirror'], 'eDP-1')
        self.assertIn('mirror=""', d.rule(self.outputs[1]))
        self.assertFalse(d.identical(mirrored, self.outputs))

    def test_closed_lid_promotes_projector_before_disabling_source(self):
        self.outputs[1]['mirror'] = 'eDP-1'
        dock = d.docked(self.outputs)
        self.assertTrue(dock[0]['disabled'])
        self.assertEqual(dock[1]['mirror'], '')
        self.assertFalse(d.docked(self.outputs[:1])[0]['disabled'])
        with patch.object(d, 'send') as send, patch.object(d, 'monitors', return_value=dock):
            d.apply(dock, self.outputs)
            self.assertNotIn('disabled=true', send.call_args_list[0].args[0])
            self.assertIn('disabled=true', send.call_args_list[-1].args[0])

    def test_profiles_follow_hardware_not_connector(self):
        saved = d.profile(self.outputs, 'HDMI-A-1', ['eDP-1'])
        self.raw[1]['name'] = 'DP-3'
        moved = d.normalize(self.raw)
        layout = d.restore(saved, moved)
        self.assertEqual(layout['primary'], 'DP-3')
        self.assertEqual(layout['outputs'][1]['name'], 'DP-3')
        self.assertEqual(layout['excluded'], ['eDP-1'])
        self.assertEqual(d.key(moved), d.key(self.outputs))

    def test_default_workspaces(self):
        self.assertEqual(d.workspaces(self.outputs, 'HDMI-A-1'), {'HDMI-A-1': 1, 'eDP-1': 2})
        self.outputs[1]['workspace'] = 7
        self.assertEqual(d.workspaces(self.outputs, 'HDMI-A-1'), {'HDMI-A-1': 7, 'eDP-1': 1})
        self.outputs[0]['workspace'] = 7
        with self.assertRaises(ValueError):
            d.workspaces(self.outputs, 'HDMI-A-1')
        self.outputs[0]['mirror'] = 'HDMI-A-1'
        self.assertEqual(d.workspaces(self.outputs, 'HDMI-A-1'), {'HDMI-A-1': 7})
        for invalid in [True, -1, '1; bad', 11]:
            self.outputs[1]['workspace'] = invalid
            with self.assertRaises(ValueError):
                d.workspaces(self.outputs, 'HDMI-A-1')

    def test_logical_geometry(self):
        outputs = d.normalize([screen('DP-2', 'A', mode='1920x1080@239.76Hz'),
                               screen('DP-3', 'B', 1920, '1680x1050@59.95Hz'),
                               screen('HDMI-A-1', 'Strip', 498, '320x1480@57.68Hz', 1, 1.6)])
        outputs[2]['y'] = 1080
        self.assertEqual(d.size(outputs[2]), (925, 200))
        self.assertIn('239.76', d.rule(outputs[0]))
        d.validate(outputs, outputs, False)

    def test_reject_stale_or_unusable_edits(self):
        for change in [dict(name='DP-1"'), dict(mode='bad'), dict(scale=0), dict(x=100),
                       dict(mirror='HDMI-A-1'), dict(transform=8), dict(x='0; bad')]:
            draft = copy.deepcopy(self.outputs)
            draft[1].update(change)
            with self.assertRaises(ValueError):
                d.validate(draft, self.outputs, False)
        with self.assertRaises(ValueError):
            d.validate(self.outputs, self.outputs, True)
        with self.assertRaises(ValueError):
            d.validate([dict(m, disabled=True) for m in self.outputs], self.outputs, False)
    def test_lid_cycle_and_undock_with_lid_closed(self):
        with TemporaryDirectory() as folder, patch.object(d, 'monitors') as monitors, \
                patch.object(d, 'lid') as lid, patch.object(d, 'apply') as apply, patch.object(d, 'send'):
            session = Path(folder) / 'session.json'
            config = Path(folder) / 'config.json'
            monitors.return_value = self.outputs
            apply.side_effect = lambda wanted, before: setattr(monitors, 'return_value', wanted)

            def sync(closed):
                lid.return_value = closed
                return d.handle({'action': 'sync'}, session, config)['outputs']

            sync(False)
            self.assertTrue(sync(True)[0]['disabled'])
            self.assertEqual(sync(False), self.outputs)
            monitors.return_value = sync(True)[:1]
            self.assertFalse(sync(True)[0]['disabled'])
            self.assertFalse(sync(False)[0]['disabled'])

    def test_timeout_reverts_without_saving_profile(self):
        with TemporaryDirectory() as folder, patch.object(d, 'monitors') as monitors, \
                patch.object(d, 'lid', return_value=False), patch.object(d, 'apply') as apply:
            session = Path(folder) / 'session.json'
            config = Path(folder) / 'config.json'
            mirrored = copy.deepcopy(self.outputs)
            mirrored[1]['mirror'] = 'eDP-1'
            monitors.return_value = mirrored
            d.save(session, {'pending': dict(token='test', deadline=0, closed=False,
                   context=d.topology(mirrored, False), before=self.outputs, outputs=mirrored)})
            self.assertFalse(d.handle({'action': 'guard', 'token': 'test'}, session, config))
            apply.assert_called_once_with(self.outputs, mirrored)
            self.assertNotIn('pending', d.read(session))
            self.assertFalse(config.exists())
    def test_unplug_during_duplicate_clears_stale_port_rule(self):
        mirrored = copy.deepcopy(self.outputs)
        mirrored[1]['mirror'] = 'eDP-1'
        state = {'pending': dict(before=self.outputs, outputs=mirrored, closed=False)}
        with patch.object(d, 'send') as send:
            d.rollback(state, self.outputs[:1], False)
            send.assert_called_once()
            self.assertIn('output="HDMI-A-1"', send.call_args.args[0])
            self.assertIn('mirror=""', send.call_args.args[0])
        self.assertNotIn('pending', state)
