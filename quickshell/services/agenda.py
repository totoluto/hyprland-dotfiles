"""Private local agenda and offline edits shared by the shell and Settings."""
from datetime import date, datetime, timedelta, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import uuid

if __package__:
    from .dav import Problem, Server
else:
    from dav import Problem, Server

ROOT = Path(os.getenv('XDG_STATE_HOME') or Path.home()/'.local/state') / 'yozora'
STORE = ROOT / 'calendar.json'


def revision(item):
    return hashlib.sha256(json.dumps(item, sort_keys=True).encode()).hexdigest()


def moment(day, clock):
    if not day and not clock:
        return None
    if len(day) != 10 or day[4] != '-' or day[7] != '-' or (clock and len(clock) != 5):
        raise Problem('Use YYYY-MM-DD and HH:MM.')
    try:
        if not clock:
            return date.fromisoformat(day)
        local = datetime.strptime(day+' '+clock, '%Y-%m-%d %H:%M')
        result = local.astimezone(timezone.utc)
        if result.astimezone().replace(tzinfo=None) == local:
            return result
    except ValueError:
        pass
    raise Problem('Use a valid date and local time (YYYY-MM-DD, HH:MM).')


def validate(row):
    if not row['title'].strip():
        raise Problem('Enter a title.')
    start = moment(row['day'], row.get('time', ''))
    if row['event'] and not start:
        raise Problem('Events need a date.')
    if row.get('end') and (not row.get('time') or moment(row['day'], row['end']) <= start):
        raise Problem('End time must be later on the same day.')


def local(row):
    validate(row)
    return dict(collection='', kind='VEVENT' if row['event'] else 'VTODO', data=row)


def stamp(value):
    if isinstance(value, datetime):
        return value.astimezone().strftime('%Y-%m-%d %H:%M')
    return value.isoformat() if value else ''


def decode(item, anchor):
    if not item['collection']:
        return [item['data']]
    from icalendar import Calendar
    cal = Calendar.from_ical(item['ics'])
    event = item['kind'] == 'VEVENT'
    parts = cal.walk(item['kind'])
    recurring = len(parts) > 1 or any(k in parts[0] for k in ('RRULE', 'RDATE', 'RECURRENCE-ID', 'EXDATE'))
    if recurring and event:
        import recurring_ical_events
        parts = recurring_ical_events.of(cal).between(anchor - timedelta(days=65), anchor + timedelta(days=65))
    rows = []
    for part in parts:
        start = stamp(getattr(part.get('DTSTART' if event else 'DUE'), 'dt', None))
        end = stamp(getattr(part.get('DTEND'), 'dt', None))
        day, _, clock = start.partition(' ')
        until = end[:10] if end else day
        if end and (not clock or end.endswith(' 00:00')):
            until = (date.fromisoformat(until) - timedelta(days=1)).isoformat()
        locked = recurring or any(k in part for k in ('ATTENDEE', 'ORGANIZER', 'DURATION')) or (not event and 'DTSTART' in part) or (end and end[:10] != day and clock)
        rows.append(dict(title=str(part.get('SUMMARY', 'Untitled')), notes=str(part.get('DESCRIPTION', '')),
                         day=day, time=clock, end=end[11:], until=until, event=event,
                         cancelled=part.get('STATUS') == 'CANCELLED', done=part.get('STATUS') == 'COMPLETED', locked=bool(locked or until != day)))
    return rows


def encode(item, row):
    from icalendar import Calendar, Event, Todo
    validate(row)
    if 'ics' in item:
        cal = Calendar.from_ical(item['ics'])
        part = cal.walk(item['kind'])[0]
    else:
        cal = Calendar()
        cal.add('prodid', '-//Yozora//Calendar//EN')
        cal.add('version', '2.0')
        part = Event() if row['event'] else Todo()
        part.add('uid', str(uuid.uuid4()))
        cal.add_component(part)
    now = datetime.now(timezone.utc)
    def replace(key, value):
        part.pop(key, None)
        if value is not None:
            part.add(key, value)
    replace('dtstamp', now)
    replace('summary', row['title'])
    replace('description', row.get('notes') or None)
    start = moment(row['day'], row.get('time', ''))
    key = 'dtstart' if row['event'] else 'due'
    if stamp(getattr(part.get(key), 'dt', None)) != stamp(start):
        replace(key, start)
    if row['event']:
        end = moment(row['day'], row['end']) if row.get('end') else None
        if not row.get('time'):
            end = start + timedelta(days=1)
        if stamp(getattr(part.get('dtend'), 'dt', None)) != stamp(end):
            replace('dtend', end)
    elif row['done'] != (part.get('status') == 'COMPLETED'):
        replace('status', 'COMPLETED' if row['done'] else 'NEEDS-ACTION')
        replace('completed', now if row['done'] else None)
        replace('percent-complete', 100 if row['done'] else 0)
    item.update(ics=cal.to_ical().decode(), op='edit' if item.get('etag') else 'create')


def change(state, req):
    objects = state['objects']
    action = req['action']
    key = req.get('id')
    item = objects.get(key)
    if key and (not item or revision(item) != req['rev']):
        raise Problem('This item changed. Reopen it before editing.')
    if action == 'resolve':
        remote = item.pop('conflict')
        if req['useServer']:
            if remote:
                objects[key] = remote
            else:
                del objects[key]
        elif remote:
            item['etag'] = remote['etag']
            if item['op'] != 'delete':
                row = decode(item, date.today())[0]
                latest = decode(remote, date.today())
                if not latest or latest[0].get('locked') or item['kind'] != remote['kind']:
                    raise Problem('Server item changed type or became read-only.')
                encode(remote, row)
                objects[key] = remote
        elif item['op'] == 'delete':
            del objects[key]
        else:
            item.pop('etag', None)
            item['op'] = 'create'
        return
    collection = item['collection'] if item else req.get('collection', '')
    op = 'delete' if action == 'delete' else 'edit' if item else 'create'
    if collection and not state['lists'].get(collection, {}).get(op):
        raise Problem('List is unavailable or read-only.')
    if item and ('conflict' in item or item.get('op') == 'delete' or any(row.get('locked') for row in decode(item, date.today()))):
        raise Problem('Resolve the conflict or edit this item in its original app.')
    if action == 'delete':
        if collection:
            item['op'] = 'delete'
        else:
            del objects[key]
        return
    row = req['entry']
    kind = 'VEVENT' if row['event'] else 'VTODO'
    if item and item['kind'] != kind:
        raise Problem('Item type cannot change.')
    if not key:
        key = collection + str(uuid.uuid4()) + '.ics'
    if not collection:
        objects[key] = local(row)
    else:
        if kind not in state['lists'][collection]['kinds']:
            raise Problem('This collection does not support that item type.')
        item = objects.setdefault(key, dict(collection=collection, kind=kind))
        encode(item, row)


def account(state, req):
    action = req['action']
    current = state.get('account')
    target = req['account'] if action == 'connect' else current
    if not target:
        return
    if current and current != target:
        raise Problem('Disconnect the existing account first.')
    Server(target['url'], target['user'], '')
    attrs = ['application', 'yozora', 'account', revision(target)]
    if action == 'disconnect':
        if any('op' in i for i in state['objects'].values()):
            raise Problem('Sync or resolve pending edits before disconnecting.')
        subprocess.run(['secret-tool', 'clear', *attrs], check=True, capture_output=True, timeout=20)
        state.update(account=None, lists={}, objects={k:v for k,v in state['objects'].items() if not v['collection']}, status='')
        return
    prompt = ['zenity', '--password', '--title=Yozora · CalDAV app password']
    cmd = prompt if action == 'connect' else ['secret-tool', 'lookup', *attrs]
    result = subprocess.run(cmd, capture_output=True, timeout=120)
    password = result.stdout.rstrip(b'\n')
    if result.returncode or not password:
        raise Problem('Password unavailable. Unlock your keyring or reconnect.')
    server = Server(target['url'], target['user'], password.decode())
    server.sync(state)
    for obj in state['objects'].values():
        if obj['collection']:
            decode(obj, date.today())
    if action == 'connect':
        subprocess.run(['secret-tool', 'store', '--label=Yozora CalDAV', *attrs], input=password,
                       capture_output=True, check=True, timeout=30)
    state.update(account=target, status='Synced ' + datetime.now().strftime('%d %b %H:%M'))


def persist(state):
    with tempfile.NamedTemporaryFile(dir=ROOT, mode='w', delete=False) as out:
        json.dump(state, out)
        out.flush()
        os.fsync(out.fileno())
    os.replace(out.name, STORE)


def alert_time():
    return int(datetime.now().timestamp())


def alerts(state, req):
    now = alert_time()
    today = date.fromtimestamp(now)
    previous = state.get('alerts', {})
    # Missing = new, zero = dismissed, negative = active, positive = snoozed until.
    kept = {}
    active = []
    action = req['action']
    targets = set(req.get('tokens', []))
    if action in ('complete', 'snooze') and len(targets) != 1:
        raise Problem('Select one current alert.')
    for key, item in state['objects'].items():
        if item.get('op') == 'delete' or 'conflict' in item:
            continue
        for row in decode(item, today):
            if not row['day'] or row.get('done') or row.get('cancelled'):
                continue
            clock = row.get('time', '')
            start = int(datetime.fromisoformat(row['day'] + 'T' + (clock or '09:00')).timestamp())
            due = start - 1800 if row['event'] and clock else start
            token = revision([key, row['day'], clock])
            marker = previous.get(token)
            if marker is None and (now < due or (row['event'] and now >= start + 60)):
                continue
            if marker is not None and marker <= 0 and row['event'] and row['day'] < today.isoformat():
                continue
            can_complete = not (row['event'] or row.get('locked')) and (
                not item['collection'] or state['lists'].get(item['collection'], {}).get('edit', False))
            if token in targets and marker is not None and marker < 0:
                targets.remove(token)
                if action == 'dismiss':
                    marker = 0
                elif action == 'snooze':
                    if req['minutes'] not in (10, 60):
                        raise Problem('Invalid snooze duration.')
                    marker = now + req['minutes'] * 60
                elif action == 'complete':
                    if not can_complete:
                        raise Problem('This reminder is read-only.')
                    change(state, dict(action='save', id=key, rev=req['rev'], entry=dict(row, done=True)))
                    continue
            fresh = marker is None or 0 < marker <= now
            if fresh:
                marker = -now
            kept[token] = marker
            if marker < 0:
                active.append(dict(token=token, rev=revision(item), title=row['title'], event=row['event'],
                                   day=row['day'], time=clock, start=start, fresh=fresh, fired=-marker,
                                   canComplete=bool(can_complete)))
    if targets and action != 'dismiss':
        raise Problem('Alert changed. Check your calendar.')
    if kept != previous or action == 'complete':
        state['alerts'] = kept
        persist(state)
    return dict(alerts=sorted(active, key=lambda a: -a['fired']))


def handle(req):
    ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
    action = req['action']
    with (ROOT/'calendar.lock').open('a') as lock:
        if action != 'list':
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        state: dict = json.loads(STORE.read_text()) if STORE.exists() else dict(objects={}, lists={})
        if action in ('alerts', 'snooze', 'dismiss', 'complete'):
            return alerts(state, req)
        if action == 'import' and not state.get('imported'):
            path = Path(req['path'])
            if path.exists():
                for row in json.loads(path.read_text())['entries']:
                    state['objects'][str(uuid.uuid4())] = local(row)
            state['imported'] = True
        elif action in ('connect', 'sync', 'disconnect'):
            account(state, req)
        elif action in ('save', 'delete', 'resolve'):
            change(state, req)
        if action != 'list':
            persist(state)
    anchor = date.fromisoformat(req.get('day') or date.today().isoformat())
    rows = []
    conflicts = []
    for key, item in state['objects'].items():
        info = state['lists'].get(item['collection'], {})
        meta = dict(id=key, rev=revision(item), collection=item['collection'], source=info.get('name', 'On this device' if not item['collection'] else 'Unavailable'), pending=bool(item.get('op')))
        if 'conflict' in item:
            def describe(obj):
                if not obj or obj.get('op') == 'delete':
                    return 'Deleted'
                records = decode(obj, anchor)
                if not records:
                    return 'Recurring series'
                row = records[0]
                return ' · '.join(filter(None, [row['title'], row['day'], row.get('time'), row.get('end'), row.get('notes'), 'Completed' if row.get('done') else '']))
            conflicts.append(dict(meta, local=describe(item), remote=describe(item['conflict'])))
        if item.get('op') == 'delete':
            continue
        for row in decode(item, anchor):
            locked = bool(row.get('locked') or 'conflict' in item or (item['collection'] and not info.get('edit')))
            rows.append(dict(row, **meta, locked=locked, canDelete=not item['collection'] or info.get('delete', False)))
    return dict(items=rows, conflicts=conflicts, lists=state['lists'], account=state.get('account'),
                pending=sum('op' in o for o in state['objects'].values()), status=state.get('status', ''))


if __name__ == '__main__':
    os.umask(0o077)
    try:
        result = handle(json.loads(sys.stdin.readline()))
    except Problem as error:
        result = dict(error=str(error))
    except BlockingIOError:
        result = dict(error='Agenda busy. Retry after sync.')
    except ImportError:
        result = dict(error='Install python-icalendar and python-recurring-ical-events for CalDAV.')
    except (subprocess.SubprocessError, FileNotFoundError):
        result = dict(error='Check Zenity and your unlocked Secret Service keyring.')
    except (ConnectionError, TimeoutError, OSError):
        result = dict(error='Check connectivity, TLS and local storage. Retry sync.')
    except Exception:
        result = dict(error='Cannot process agenda data. Check calendar format and retry.')
    print(json.dumps(result))
