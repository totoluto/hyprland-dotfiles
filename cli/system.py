"""Arch/CachyOS prerequisites. Only reviewed system actions use sudo."""
import json
import os
from pathlib import Path
import shutil
import subprocess

PACKAGES = """hyprland>=0.57.2 hyprpolkitagent quickshell>=0.3.2 hyprpaper hyprlock hyprpicker bubblewrap upower
kitty nautilus wl-clipboard brightnessctl playerctl flameshot>=15.0.0 grim slurp pipewire wireplumber
networkmanager bluez bluez-utils xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
qt5-wayland qt6-wayland qt6-declarative qt6-svg fontconfig ttf-dejavu noto-fonts noto-fonts-cjk
ttf-jetbrains-mono-nerd pacman-contrib fastfetch python python-pillow python-icalendar
python-recurring-ical-events libsecret gnome-keyring zenity zsh jq procps-ng sudo""".split()
UNITS = ['NetworkManager.service', 'bluetooth.service']


def confirm(question):
    if input(question + ' [y/N] ').strip().lower() not in ('y', 'yes'):
        raise ValueError('Cancelled.')


def query(*args):
    return subprocess.check_output(args, text=True, timeout=15, stderr=subprocess.PIPE).strip()


def missing(sddm):
    packages = PACKAGES + ['pulse-native-provider'] + (['sddm'] if sddm else [])
    result = subprocess.run(['pacman', '-T', *packages], capture_output=True, text=True, timeout=30)
    if result.returncode == 0:
        return []
    absent = result.stdout.splitlines()
    if result.returncode != 127 or not absent or not set(absent).issubset(packages):
        raise ValueError('Cannot check the pacman database: ' + result.stderr)
    return ['pipewire-pulse' if p == 'pulse-native-provider' else p.split('>=')[0] for p in absent]


def dependencies(sddm, dry):
    absent = missing(sddm)
    print('Missing packages:', ' '.join(absent) or 'none')
    if absent and not dry:
        if not shutil.which('sudo'):
            raise ValueError('Install and configure sudo for your desktop user first.')
        confirm('Install these packages with pacman?')
        subprocess.run(['sudo', 'pacman', '-S', '--needed', '--', *absent], check=True)
        if missing(sddm):
            raise ValueError('Dependencies still missing. Update the system and retry.')


def services(dry):
    pending = []
    for unit in UNITS:
        enabled = query('systemctl', 'show', '-p', 'UnitFileState', '--value', unit)
        if enabled != 'enabled' or query('systemctl', 'show', '-p', 'ActiveState', '--value', unit) != 'active':
            pending.append(unit)
    if 'NetworkManager.service' in pending and query('systemctl', 'show', '-p', 'ActiveState', '--value', 'NetworkManager.service') != 'active':
        alternatives = ['systemd-networkd.service', 'dhcpcd.service', 'dhcpcd@*.service', 'connman.service', 'iwd.service']
        if (query('systemctl', 'list-unit-files', '--no-legend', '--state=enabled,linked,enabled-runtime', *alternatives)
                or query('systemctl', 'list-units', '--no-legend', '--state=active,activating', *alternatives)):
            print('Network manager already configured. Leaving it unchanged; check network controls manually.')
            pending.remove('NetworkManager.service')
    print('Services to enable and start:', ' '.join(pending) or 'none')
    if pending and not dry:
        confirm('Enable and start the listed services?')
        subprocess.run(['sudo', 'systemctl', 'enable', '--now', *pending], check=True)
        for unit in pending:
            if query('systemctl', 'show', '-p', 'ActiveState', '--value', unit) != 'active':
                raise ValueError(f'{unit} did not start.')


def verify_lua(config):
    if not shutil.which('bwrap') or not Path('/usr/bin/Hyprland').is_file():
        raise ValueError('Lua verification requires bubblewrap (bwrap) and /usr/bin/Hyprland.')
    command = ['bwrap', '--unshare-all', '--die-with-parent', '--clearenv',
               '--ro-bind', '/usr', '/usr', '--symlink', 'usr/lib', '/lib',
               '--symlink', 'usr/lib', '/lib64', '--symlink', 'usr/bin', '/bin',
               '--dev', '/dev', '--tmpfs', '/tmp', '--dir', '/tmp/runtime',
               '--ro-bind', str(config), '/config', '--chdir', '/config/hypr',
               '--setenv', 'HOME', '/tmp', '--setenv', 'PATH', '/usr/bin',
               '--setenv', 'XDG_CONFIG_HOME', '/config',
               '--setenv', 'XDG_RUNTIME_DIR', '/tmp/runtime',
               # Hyprland 0.57.2 crashes if its offline IPC socket binds at /.
               '--remount-ro', '/']
    try:
        result = subprocess.run([*command, '--', '/usr/bin/Hyprland', '--verify-config',
                                 '--config', '/config/hypr/hyprland.lua'],
                                capture_output=True, text=True, timeout=30)
    except subprocess.TimeoutExpired as error:
        raise ValueError('Offline Hyprland Lua verification timed out; no files switched.') from error
    if result.returncode or 'config ok' not in result.stdout.splitlines():
        raise ValueError(f'Offline Hyprland Lua verification failed ({result.returncode}); '
                       f'no files switched.\n{result.stdout}{result.stderr}')


def doctor(sddm=False):
    failed = []
    def check(label, probe):
        try:
            ok = bool(probe())
        except (OSError, ValueError, KeyError, IndexError, subprocess.SubprocessError):
            ok = False
        print('OK' if ok else 'FAILED', label)
        if not ok:
            failed.append(label)

    absent = missing(sddm)
    check('Packages' + (': missing ' + ' '.join(absent) if absent else ''), lambda: not absent)
    for unit in UNITS:
        check(unit, lambda: query('systemctl', 'show', '-p', 'ActiveState', '--value', unit) == 'active')
    for command in ('kitty', 'nautilus', 'wl-copy', 'wl-paste', 'hyprlock', 'fastfetch', 'secret-tool', 'zenity'):
        check(command, lambda: shutil.which(command))
    check('Python calendar and image modules', lambda: query('/usr/bin/python3', '-I', '-c',
          'import PIL, icalendar, recurring_ical_events; print("ok")') == 'ok')
    for font, glyph in [('Noto Sans CJK JP', '65e5'), ('JetBrainsMono Nerd Font Mono', 'f013')]:
        check(font, lambda: font in query('fc-list', '-f', '%{family}', f'{font}:charset={glyph}'))
    if sddm:
        check('SDDM', lambda: Path('/etc/systemd/system/display-manager.service').resolve().name == 'sddm.service'
              and Path('/usr/share/sddm/themes/yozora/Main.qml').is_file())
    if not os.getenv('HYPRLAND_INSTANCE_SIGNATURE'):
        print('UNVERIFIED: log into Hyprland and run yozora doctor again.')
        return False
    check('Launcher binding', lambda: any(b.get('description', '').startswith('Yozora|Launcher|')
          for b in json.loads(query('hyprctl', '-j', 'binds'))))
    check('Shell IPC', lambda: 'function toggle(' in query('qs', 'ipc', 'show').split('target hub')[1].split('target ')[0])
    check('Wallpaper', lambda: ': /' in query('hyprctl', 'hyprpaper', 'listactive'))
    for unit in ('hyprpolkitagent', 'pipewire', 'wireplumber'):
        check(unit, lambda: query('systemctl', '--user', 'is-active', unit) == 'active')
    bus = ['busctl', '--user', '--auto-start=no', '--timeout=3s']
    check('Notifications', lambda: 'quickshell' in query(*bus, 'call', 'org.freedesktop.Notifications',
          '/org/freedesktop/Notifications', 'org.freedesktop.Notifications', 'GetServerInformation').lower())
    for backend, interface in [('portal.Desktop', 'portal.FileChooser'), ('impl.portal.desktop.hyprland', 'impl.portal.ScreenCast')]:
        check(interface, lambda: query(*bus, 'get-property', 'org.freedesktop.' + backend,
              '/org/freedesktop/portal/desktop', 'org.freedesktop.' + interface, 'version'))
    return not failed

def login_theme(archive, folder, dry):
    manager = Path('/etc/systemd/system/display-manager.service')
    if manager.is_symlink() and manager.resolve().name != 'sddm.service':
        raise ValueError('Another login manager is enabled. Not replacing it.')
    theme = Path('/usr/share/sddm/themes/yozora')
    files = {theme/name: archive.read('sddm/yozora/' + name) for name in ('Main.qml', 'fuji.jpg', 'metadata.desktop')}
    files[Path('/etc/sddm.conf.d/90-yozora.conf')] = b'[Theme]\nCurrent=yozora\n'
    changed = []
    for target, data in files.items():
        if target.resolve() != target or target.is_symlink() or (target.exists() and not target.is_file()):
            raise ValueError(f'Refusing linked system path: {target}')
        if not target.exists() or target.read_bytes() != data:
            print('SDDM: install' if not target.exists() else 'SDDM: back up and replace', target)
            changed.append(target)
    if dry or (not changed and manager.is_symlink()):
        return
    confirm('Install the login theme and enable SDDM for next boot (no live restart)?')
    for target in changed:
        source = folder/target.name
        source.write_bytes(files[target])
        subprocess.run(['sudo', 'install', '-D', '--backup=numbered', '-m644', '--', str(source), str(target)], check=True)
        if target.read_bytes() != files[target]:
            raise ValueError(f'Could not verify {target}')
    subprocess.run(['sudo', 'systemctl', 'enable', 'sddm.service'], check=True)
    if manager.resolve().name != 'sddm.service':
        raise ValueError('Check the SDDM service before logging out.')
