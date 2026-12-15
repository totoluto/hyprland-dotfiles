import copy
from datetime import date
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import patch

from quickshell.services import agenda
from quickshell.services.dav import Problem, Server


class AgendaTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        paths = patch.multiple(agenda, ROOT=self.root, STORE=self.root/'calendar.json')
        paths.start()
        self.addCleanup(paths.stop)
        self.task = dict(day='', title='Buy milk', event=False, done=False)

    def test_legacy_once_and_stale_edit(self):
        path = self.root/'agenda.json'
        original = json.dumps(dict(entries=[self.task, self.task]))
        path.write_text(original)
        for _ in range(2):
            rows = agenda.handle(dict(action='import', path=str(path)))['items']
            self.assertEqual(len(rows), 2)
        self.assertNotEqual(rows[0]['id'], rows[1]['id'])
        edit = dict(action='save', id=rows[0]['id'], rev=rows[0]['rev'], entry=dict(self.task, done=True))
        self.assertTrue(agenda.handle(edit)['items'][0]['done'])
        with self.assertRaises(Problem):
            agenda.handle(edit)
        self.assertEqual(path.read_text(), original)
        self.assertEqual(agenda.STORE.stat().st_mode & 0o777, 0o600)

    def test_dst_gap_and_end_validation(self):
        try:
            with patch.dict(os.environ, TZ='Europe/Zurich'):
                time.tzset()
                with self.assertRaises(Problem):
                    agenda.moment('2026-03-29', '02:30')
                self.assertEqual(agenda.stamp(agenda.moment('2026-03-29', '03:30')), '2026-03-29 03:30')
        finally:
            time.tzset()
        with self.assertRaises(Problem):
            agenda.validate(dict(self.task, day='2026-12-15', event=True, time='10:20', end='09:20'))

    def test_same_origin_only(self):
        with self.assertRaises(Problem):
            Server('http://example.org/', 'a', 'b')
        server = Server('https://example.org/', 'a', 'b')
        for link in ('https://elsewhere.test/x', '//elsewhere.test/x', 'http://example.org/foo'):
            with self.assertRaises(Problem):
                server.path(link, '/')

    @unittest.skipUnless(importlib.util.find_spec('icalendar'), 'optional CalDAV packages')
    def test_conflict_and_remote_deletion(self):
        server = Server('https://example.org/', 'test', 'test')
        lists = {'/tasks/': dict(kinds=['VTODO'], create=True, edit=True, delete=True)}
        state: dict = dict(objects={}, lists=lists)
        agenda.change(state, dict(action='save', collection='/tasks/', entry=self.task))
        key, item = next(iter(state['objects'].items()))
        remote = copy.deepcopy(item)
        remote.pop('op')
        remote.update(etag='"new"', ics=remote['ics'].replace('Buy milk', 'Buy bread'))
        item.update(etag='"old"', op='edit')
        with patch.object(server, 'discover', return_value=lists), patch.object(server, 'request') as write:
            with patch.object(server, 'fetch', return_value={key: remote}):
                server.sync(state)
            self.assertEqual(item['conflict'], remote)
            agenda.change(state, dict(action='resolve', id=key, rev=agenda.revision(item), useServer=False))
            self.assertEqual(state['objects'][key]['etag'], '"new"')
            with patch.object(server, 'fetch', return_value={}):
                server.sync(state)
            write.assert_not_called()
            current = state['objects'][key]
            self.assertIsNone(current['conflict'])
            agenda.change(state, dict(action='resolve', id=key, rev=agenda.revision(current), useServer=True))
            self.assertNotIn(key, state['objects'])

    @unittest.skipUnless(importlib.util.find_spec('recurring_ical_events'), 'optional recurrence support')
    def test_all_day_and_recurrence(self):
        item: dict = dict(collection='/events/', kind='VEVENT')
        agenda.encode(item, dict(self.task, event=True, day='2026-03-29'))
        self.assertIn('DTEND;VALUE=DATE:20260330', item['ics'])
        item['ics'] = item['ics'].replace('END:VEVENT', 'RRULE:FREQ=DAILY;COUNT=2\r\nEND:VEVENT')
        rows = agenda.decode(item, date(2026, 3, 29))
        self.assertEqual([row['day'] for row in rows], ['2026-03-29', '2026-03-30'])
        self.assertTrue(all(row['locked'] for row in rows))
