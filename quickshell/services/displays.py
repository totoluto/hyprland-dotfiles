"""Hyprland display transactions. No edits to the user's monitor rules."""
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import time


MODE = re.compile(r'(\d+)x(\d+)@([0-9]+(?:\.[0-9]+)?)Hz')
PORT = re.compile(r'[A-Za-z0-9_.-]+')
TIMEOUT = 15


def run(*args):
    return subprocess.run(args, capture_output=True, text=True, check=True, timeout=3).stdout.strip()


def normalize(raw):
    ports = {str(m['id']): m['name'] for m in raw}
    ids = [hashlib.sha256(json.dumps([m.get(k) for k in ('make', 'model', 'serial')]).encode()).hexdigest()[:24] for m in raw]
    result = []
    for m, identity in zip(raw, ids):
        name = m['name']
        if not PORT.fullmatch(name):
            raise ValueError('Unsupported display connector')
        if ids.count(identity) > 1 or not (m.get('model') or m.get('serial')):
            identity += ':' + name
        modes = [v for v in m['availableModes'] if MODE.fullmatch(v)]
        mode = f"{m['width']}x{m['height']}@{m['refreshRate']:.2f}Hz"
        if m['disabled'] and mode not in modes:
            mode = modes[0] if modes else 'preferred'
        if mode not in modes:
            modes.append(mode)
        mirror = str(m.get('mirrorOf', 'none'))
        result.append(dict(name=name, identity=identity, model=m.get('model') or name,
                           internal=name.startswith(('eDP', 'LVDS', 'DSI')), mode=mode, modes=modes,
                           x=m['x'], y=m['y'], scale=m['scale'] if m['scale'] > 0 else 1,
                           transform=m['transform'], disabled=m['disabled'],
                           mirror=ports.get(mirror, mirror if mirror in ports.values() else '')))
    return result


def monitors():
    return normalize(json.loads(run('hyprctl', '-j', 'monitors', 'all')))


def lid(outputs):
    if not any(m['internal'] for m in outputs):
        return False
    for path in Path('/proc/acpi/button/lid').glob('*/state'):
        return 'closed' in path.read_text()
    return run('busctl', 'get-property', 'org.freedesktop.login1', '/org/freedesktop/login1',
               'org.freedesktop.login1.Manager', 'LidClosed') == 'b true'


def size(m):
    match = MODE.fullmatch(m['mode'])
    w, h = map(int, match.groups()[:2]) if match else (0, 0)
    if m['transform'] % 2:
        w, h = h, w
    return round(w / m['scale']), round(h / m['scale'])


def active(m):
    return not m['disabled'] and not m['mirror']


def primary_screen(outputs, preferred):
    screens = [m for m in outputs if active(m)]
    if not screens:
        return ''
    for m in screens:
        if m['name'] == preferred:
            return preferred
    eligible = [m for m in screens if size(m)[0] >= 960 and size(m)[1] >= 640]
    candidates = eligible or screens
    return next((m['name'] for m in candidates if not m['x'] and not m['y']), candidates[0]['name'])


def with_workspaces(outputs, overrides):
    return [dict(m, workspace=overrides[m['identity']]) if overrides.get(m['identity']) else m for m in outputs]


def workspaces(outputs, primary):
    screens = sorted(filter(active, outputs), key=lambda m: m['name'] != primary)
    result = {}
    for m in screens:
        number = m.get('workspace', 0)
        if type(number) is not int or not 0 <= number <= 10:
            raise ValueError('Choose Auto or a workspace from 1 to 10')
        if number in result.values():
            raise ValueError('Choose a different default workspace for each display')
        if number:
            result[m['name']] = number
    number = 1
    for m in screens:
        if m['name'] not in result:
            while number in result.values():
                number += 1
            result[m['name']] = number
    return result


def start_workspaces(outputs, primary):
    # Set the initial workspace, not a permanent binding that survives undocking.
    assignments = workspaces(outputs, primary)
    commands = []
    for name in sorted(assignments, key=lambda n: n == primary):
        if not PORT.fullmatch(name):
            raise ValueError('Invalid connector')
        commands.append(f'hl.dispatch(hl.dsp.focus({{monitor="{name}"}}))')
        commands.append(f'hl.dispatch(hl.dsp.focus({{workspace={assignments[name]},on_current_monitor=true}}))')
    if commands:
        send(';'.join(commands))


def validate(outputs, current, closed):
    ports = {m['name']: m for m in current}
    independent = {m['name'] for m in outputs if active(m)}
    if not independent or len(outputs) != len(ports) or {m['name'] for m in outputs} != ports.keys():
        raise ValueError('Screen set changed or no active screen left')
    boxes = []
    for m in outputs:
        orig = ports[m['name']]
        if m['identity'] != orig['identity'] or m['mode'] not in orig['modes']:
            raise ValueError('Screen or mode changed. Refresh the layout.')
        if type(m['disabled']) is not bool or (m['mirror'] and (m['disabled'] or m['mirror'] not in independent)):
            raise ValueError('Choose an independent screen as the source')
        if closed and orig['internal'] and not m['disabled']:
            raise ValueError('The laptop lid is closed')
        if type(m['scale']) not in (int, float) or not 0.25 <= m['scale'] <= 4:
            raise ValueError('Unsupported scale')
        if type(m['transform']) is not int or m['transform'] not in range(8):
            raise ValueError('Invalid rotation')
        if any(type(m[k]) is not int or abs(m[k]) > 65535 for k in ('x', 'y')):
            raise ValueError('Invalid position')
        if active(m):
            w, h = size(m)
            x, y = m['x'], m['y']
            for left, top, right, bottom in boxes:
                if x < right and x+w > left and y < bottom and y+h > top:
                    raise ValueError('Screens overlap. Drag them apart or use Duplicate.')
            boxes.append((x, y, x+w, y+h))


def rule(m):
    name, mirror = m['name'], m['mirror']
    if not PORT.fullmatch(name) or (mirror and not PORT.fullmatch(mirror)):
        raise ValueError('Invalid connector')
    if m['disabled']:
        return f'hl.monitor({{output="{name}",disabled=true,mirror=""}})'
    mode = m['mode']
    if mode != 'preferred' and not MODE.fullmatch(mode):
        raise ValueError('Invalid mode')
    return (f'hl.monitor({{output="{name}",disabled=false,mode="{mode.removesuffix("Hz")}",'
            f'position="{int(m["x"])}x{int(m["y"])}",scale={float(m["scale"])},'
            f'transform={int(m["transform"])},mirror="{mirror}"}})')


def send(code):
    result = run('hyprctl', 'eval', code)
    if result != 'ok':
        raise ValueError(result or 'Hyprland rejected monitor rules')


def identical(actual, desired):
    by_name = {m['name']: m for m in actual}
    for m in desired:
        other = by_name.get(m['name'])
        if not other or any(m[k] != other[k] for k in ('identity', 'disabled', 'mirror')):
            return False
        if active(m) and (any(other[k] != m[k] for k in ('x', 'y', 'transform')) or
                          not math.isclose(other['scale'], m['scale'], abs_tol=.001) or
                          (m['mode'] != 'preferred' and m['mode'] != other['mode'])):
            return False
    return len(by_name) == len(desired)


def apply(outputs, before):
    if identical(before, outputs):
        return
    enabled = [m for m in outputs if not m['disabled']]
    if not any(active(m) for m in enabled):
        raise ValueError('No independent screen')
    send(';'.join(rule(m) for m in sorted(enabled, key=lambda m: bool(m['mirror']))))
    off = [m for m in outputs if m['disabled']]
    if off:
        # Do not turn the laptop off until its replacement is really independent.
        for _ in range(12):
            time.sleep(.1)
            if any(active(m) and m['identity'] in {v['identity'] for v in enabled if active(v)} for m in monitors()):
                break
        else:
            raise ValueError('External screen did not activate')
        send(';'.join(rule(m) for m in off))
    for _ in range(15):
        time.sleep(.1)
        if identical(monitors(), outputs):
            return
    raise ValueError('Hyprland did not accept this layout')


def extended(outputs):
    x = 0
    result = []
    for m in sorted(outputs, key=lambda o: (not o['internal'], o['x'])):
        result.append(dict(m, x=x, y=0, mirror='', disabled=False))
        x += size(m)[0]
    return result


def docked(outputs):
    if not any(not m['internal'] for m in outputs):
        # Never strand the session without an output when undocking.
        return outputs if any(map(active, outputs)) else extended(outputs)
    external = [m for m in outputs if not m['internal']]
    if not all(active(m) for m in external):
        external = extended(external)
    else:
        x, y = min(m['x'] for m in external), min(m['y'] for m in external)
        external = [dict(m, x=m['x']-x, y=m['y']-y) for m in external]
    by_port = {m['name']: m for m in external}
    return [by_port.get(m['name'], dict(m, disabled=True, mirror='')) for m in outputs]


def key(outputs):
    return '|'.join(sorted(m['identity'] for m in outputs))


def profile(outputs, primary, excluded):
    ids = {m['name']: m['identity'] for m in outputs}
    return dict(primary=ids.get(primary, ''), excluded=[ids[n] for n in excluded if n in ids],
                layout={m['identity']: {k: m[k] for k in ('mode', 'x', 'y', 'scale', 'transform')} for m in outputs})


def restore(saved, current):
    ports = {m['identity']: m['name'] for m in current}
    return dict(primary=ports.get(saved['primary'], ''), excluded=[ports[i] for i in saved['excluded'] if i in ports],
                outputs=[dict(m, **saved['layout'][m['identity']], mirror='', disabled=False) for m in current])


def read(path):
    try:
        return json.loads(path.read_text())
    except FileNotFoundError:
        return {}


def save(path, data):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    temp = path.with_suffix('.tmp')
    temp.write_text(json.dumps(data))
    temp.chmod(0o600)
    temp.replace(path)


def topology(outputs, closed):
    return [closed, sorted([m['name'], m['identity']] for m in outputs)]


def clear_missing(names, current):
    # A disconnected port can retain a mirror rule for its next occupant.
    for name in names:
        if PORT.fullmatch(name) and not any(m['name'] == name for m in current):
            send(f'hl.monitor({{output="{name}",mirror="",disabled=false,position="auto",mode="preferred",scale="auto"}})')


def rollback(state, current, closed):
    tx = state['pending']
    old = tx['before']
    same = topology(old, tx['closed']) == topology(current, closed)
    wanted = old if same else extended(current)
    if not same:
        clear_missing([m['name'] for m in tx['outputs'] if m['mirror'] or m['disabled']], current)
        if closed:
            wanted = docked(wanted)
    try:
        apply(wanted, current)
    except (ValueError, subprocess.SubprocessError):
        run('hyprctl', 'reload')
    state.pop('pending')


def handle(req, session, config):
    action = req['action']
    state = read(session)
    current = monitors()
    if not current:
        raise ValueError('Waiting for a display')
    closed = lid(current)
    context = topology(current, closed)
    tx: dict | None = state.get('pending')
    if action == 'revert' and (not tx or tx['token'] != req.get('token')):
        raise ValueError('Layout expired or changed')
    if tx and (tx['context'] != context or time.monotonic() >= tx['deadline'] or action == 'revert'):
        rollback(state, current, closed)
        save(session, state)
        current = monitors()
        tx = None
    if action == 'guard':
        return bool(tx and tx['token'] == req['token'])
    prefs = read(config)
    profiles = prefs.setdefault('profiles', {})
    saved = profiles.get(key(current))
    layout = restore(saved, current) if saved else dict(primary='', excluded=[], outputs=current)
    overrides = prefs.get('workspaces', {}).get(key(current), {})
    previous = state.get('context')
    added = []
    if action == 'sync' and not tx and (previous != context or req.get('reload')):
        old = dict(previous[1]) if previous else {}
        added = [n for n, i in context[1] if previous and old.get(n) != i]
        clear_missing(state.get('temporary', []), current)
        wanted = current
        if saved:
            wanted = layout['outputs']
        elif previous and (previous[0] or state.get('temporary')):
            wanted = extended(current)
        if closed and any(m['internal'] for m in current):
            if not (previous and previous[0]) and all(active(m) for m in current):
                state['open'] = profile(current, '', [])
                state['openKey'] = key(current)
            wanted = docked(wanted)
        elif previous and previous[0] and state.get('openKey') == key(current) and not saved:
            wanted = restore(state['open'], current)['outputs']
        state.update(context=context, temporary=[], primary=layout['primary'], excluded=layout['excluded'])
        if wanted != current:
            try:
                validate(wanted, current, closed and any(not m['internal'] for m in current))
                apply(wanted, current)
                current = monitors()
            except (ValueError, subprocess.SubprocessError):
                fallback = docked(current) if closed else extended(current)
                apply(fallback, monitors())
                save(session, state)
                raise
        if previous != context:
            start_workspaces(with_workspaces(current, overrides), primary_screen(current, layout['primary']))
        save(session, state)
    if action == 'apply':
        if tx:
            raise ValueError('Confirm or revert the previous layout first')
        wanted = req['outputs']
        validate(wanted, current, closed)
        if req['primary'] not in [m['name'] for m in wanted if active(m)]:
            raise ValueError('Select an active primary screen')
        workspaces(wanted, req['primary'])
        token = os.urandom(12).hex()
        tx = dict(before=current, outputs=wanted, closed=closed, context=context, token=token,
                  primary=req['primary'], excluded=req['excluded'], allBars=bool(req['allBars']),
                  deadline=time.monotonic()+TIMEOUT)
        state.update(pending=tx, context=context)
        save(session, state)
        try:
            subprocess.Popen([sys.executable, __file__, json.dumps(dict(action='guard', token=token))],
                             start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL)
            apply(wanted, current)
            current = monitors()
        except Exception:
            rollback(state, monitors(), closed)
            save(session, state)
            raise
    if action == 'keep':
        if not tx or tx['token'] != req['token'] or not identical(current, tx['outputs']):
            raise ValueError('Layout expired or changed')
        chosen = {m['identity']: m['workspace'] for m in tx['outputs'] if m.get('workspace')}
        if chosen != overrides or state.get('primary') != tx['primary'] or state.get('temporary'):
            start_workspaces(tx['outputs'], tx['primary'])
        overrides = chosen
        prefs.setdefault('workspaces', {})[key(current)] = overrides
        prefs['allBars'] = tx['allBars']
        if all(active(m) for m in current):
            profiles[key(current)] = profile(current, tx['primary'], tx['excluded'])
        save(config, prefs)
        state.update(temporary=[m['name'] for m in current if not active(m)], primary=tx['primary'], excluded=tx['excluded'])
        state.pop('pending')
        save(session, state)
        tx = None
    options = tx or (state if state.get('context') == context and state.get('primary') else layout)
    if tx:
        overrides = {m['identity']: m.get('workspace', 0) for m in tx['outputs']}
    return dict(outputs=with_workspaces(current, overrides), primary=primary_screen(current, options.get('primary')),
                excluded=options.get('excluded', []),
                allBars=(tx or prefs).get('allBars', False), closed=closed, added=added,
                pending=tx['token'] if tx else '', remaining=math.ceil(tx['deadline']-time.monotonic()) if tx else 0)


def session_dir():
    return Path(os.environ['XDG_RUNTIME_DIR']) / 'hypr' / os.environ['HYPRLAND_INSTANCE_SIGNATURE']


def main():
    os.umask(0o077)
    req = json.loads(sys.argv[1])
    base = session_dir()
    config = Path(os.getenv('XDG_CONFIG_HOME') or Path.home()/'.config') / 'yozora/displays.json'
    guard_limit = time.monotonic() + TIMEOUT + 15
    while True:
        try:
            with (base/'yozora-displays.lock').open('a') as lock:
                fcntl.flock(lock, fcntl.LOCK_EX)
                result = handle(req, base/'yozora-displays.json', config)
            if req['action'] != 'guard':
                print(json.dumps(result))
                return
            if not result:
                return
        except (ValueError, OSError, KeyError, TypeError, subprocess.SubprocessError) as exc:
            if req['action'] != 'guard':
                print(json.dumps(dict(error=str(exc))))
                return
        if time.monotonic() > guard_limit or not base.exists():
            return
        time.sleep(.5)


if __name__ == '__main__':
    main()