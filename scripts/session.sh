#!/usr/bin/env bash
set -uo pipefail

mode=${1:-}
if [[ $# != 1 || ( $mode != --doctor && $mode != --packages && $mode != --services ) ]]; then
  echo 'Usage: session.sh --doctor|--packages|--services' >&2
  exit 2
fi

packages=(hyprland lua hyprpolkitagent quickshell hyprpaper hyprlock hyprpicker bubblewrap upower
  kitty nautilus wl-clipboard brightnessctl playerctl flameshot grim slurp
  pipewire wireplumber networkmanager bluez bluez-utils
  xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk qt5-wayland qt6-wayland
  fontconfig ttf-dejavu noto-fonts-cjk ttf-jetbrains-mono-nerd
  pacman-contrib fastfetch git python python-pillow python-icalendar python-recurring-ical-events libsecret zenity zsh jq procps-ng sudo)

command_ok() { command -v "$1" >/dev/null 2>&1; }
confirm() { local answer; read -r -p "$1 [y/N] " answer && [[ $answer == [yY] || $answer == [yY][eE][sS] ]]; }
require_sudo() {
  if ((EUID != 0)) && ! command_ok sudo; then
    echo 'sudo is unavailable; rerun this opt-in command as root.' >&2
    exit 1
  fi
}

if [[ $mode == --packages ]]; then
  [[ $(uname -s) == Linux ]] && command_ok pacman || { echo 'Package installation requires Arch/CachyOS pacman.' >&2; exit 1; }
  # Do not replace an existing PulseAudio-compatible server.
  if pacman -T pulse-native-provider >/dev/null; then :
  elif [[ $? == 127 ]]; then packages+=(pipewire-pulse)
  else echo 'Could not check for an installed audio server.' >&2; exit 1
  fi
  if missing=$(pacman -T "${packages[@]}"); then
    echo 'All session role packages are installed.'
    exit 0
  elif [[ $? != 127 || -z $missing ]]; then
    echo 'Could not read installed session packages from pacman.' >&2
    exit 1
  fi
  mapfile -t missing <<< "$missing"
  printf 'Packages to install: %s\n' "${missing[*]}"
  require_sudo
  confirm 'Install these packages with pacman?' || { echo 'Cancelled; no changes made.'; exit 1; }
  if ((EUID == 0)); then exec pacman -S --needed -- "${missing[@]}"; fi
  exec sudo pacman -S --needed -- "${missing[@]}"
fi

if [[ $mode == --services ]]; then
  alternatives=(systemd-networkd.service dhcpcd.service 'dhcpcd@*.service' connman.service iwd.service wicd.service)
  pending=()
  for unit in NetworkManager.service bluetooth.service; do
    state=$(systemctl show -p LoadState -p ActiveState -p UnitFileState "$unit") || exit 1
    if ! grep -qx 'LoadState=loaded' <<< "$state" ||
       ! grep -qx 'ActiveState=inactive' <<< "$state" || ! grep -qx 'UnitFileState=disabled' <<< "$state"; then
      printf 'Leaving %s unchanged (%s).\n' "$unit" "${state//$'\n'/, }"
      continue
    fi
    if [[ $unit == NetworkManager.service ]]; then
      enabled=$(systemctl list-unit-files --no-legend --state=enabled,enabled-runtime,linked,linked-runtime "${alternatives[@]}") || exit 1
      active=$(systemctl list-units --no-legend --state=active,activating "${alternatives[@]}") || exit 1
      if [[ -n $enabled || -n $active ]]; then
        echo 'Leaving NetworkManager.service unchanged: another network manager is active or enabled.'
        continue
      fi
    fi
    pending+=("$unit")
  done
  ((${#pending[@]})) || exit 0
  require_sudo
  confirm "Enable and start ${pending[*]}?" || { echo 'Cancelled; no changes made.'; exit 1; }
  if ((EUID == 0)); then exec systemctl enable --now "${pending[@]}"; fi
  exec sudo systemctl enable --now "${pending[@]}"
fi

failed=0
report() {
  local status=$1 role=$2 detail=$3 fix=${4:-}
  printf '%-10s %-22s %s\n' "$status" "$role" "$detail"
  if [[ $status != OK ]]; then
    printf '           Fix: %s\n' "$fix"
    failed=1
  fi
}

check_commands() {
  local role=$1 cmd absent=()
  shift
  for cmd; do command_ok "$cmd" || absent+=("$cmd"); done
  if ((${#absent[@]})); then
    report FAILED "$role" "Missing commands: ${absent[*]}" 'Run install.sh --packages, then rerun the doctor.'
    return 1
  fi
  report OK "$role" "$* available"
}

font_covers() {
  fc-list -f '%{family}\n' "$1:charset=$2" | tr ',' '\n' | grep -Fxi -- "$1" >/dev/null
}

check_commands 'Calendar credentials' secret-tool zenity
if python3 -B -c 'import icalendar, recurring_ical_events' >/dev/null 2>&1; then
  report OK 'CalDAV' 'Calendar and recurrence support installed'
else
  report UNVERIFIED 'CalDAV' 'Local agenda only' 'Install python-icalendar and python-recurring-ical-events for sync.'
fi
check_commands Terminal kitty
check_commands 'File manager' nautilus
check_commands Clipboard wl-copy wl-paste
check_commands 'Desktop helpers' hyprlock hyprpicker brightnessctl playerctl flameshot grim slurp nmcli bluetoothctl checkupdates fastfetch git python3 zsh
if pacman -Q qt5-wayland qt6-wayland >/dev/null 2>&1; then
  report OK 'Qt Wayland' 'Qt 5 and Qt 6 Wayland packages installed'
else
  report FAILED 'Qt Wayland' 'Could not confirm both Wayland plugin packages' 'Check pacman; install qt5-wayland and qt6-wayland.'
fi
sans=$(fc-match -f '%{family[0]}' sans 2>/dev/null)
if [[ -n $sans ]] && font_covers "$sans" '0041 0061' && font_covers 'Noto Sans CJK JP' '3042 65e5' &&
   font_covers 'JetBrainsMono Nerd Font Propo' f013; then
  report OK Fonts 'Sans, Noto Sans CJK JP, and JetBrainsMono Nerd Font Propo have the expected glyphs'
else
  report FAILED Fonts 'Missing font or expected glyphs (Latin, Japanese or icons)' 'Install fontconfig, ttf-dejavu, noto-fonts-cjk and ttf-jetbrains-mono-nerd; check fontconfig.'
fi

tools_ok=yes
check_commands 'Doctor tools' hyprctl qs jq busctl systemctl pgrep || tools_ok=no
if [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  report UNVERIFIED Session 'NOT LOGGED IN to Hyprland; live checks skipped' 'Run install.sh --doctor from a terminal in the logged-in Hyprland session.'
  exit 1
fi
[[ $tools_ok == yes ]] || exit 1
if ! binds=$(hyprctl -j binds 2>/dev/null) || ! jq -e 'type == "array"' >/dev/null <<< "$binds"; then
  report UNVERIFIED Session 'Cannot reach the selected Hyprland instance; live checks skipped' 'Run install.sh --doctor from a terminal in the logged-in Hyprland session.'
  exit 1
fi

running() { pgrep -u "$EUID" -x "$1" >/dev/null; }
bus() { busctl --user --auto-start=no --timeout=3s "$@"; }
bus_daemon() {
  bus --json=short call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus "$@" | jq -er '.data[0]'
}

if systemctl --user is-active --quiet hyprpolkitagent.service; then
  report OK Authentication 'hyprpolkitagent user service active'
else
  report FAILED Authentication 'hyprpolkitagent user service inactive or missing' 'Install hyprpolkitagent and check its user service and session autostart.'
fi

if {
  owner=$(bus_daemon GetNameOwner s org.freedesktop.Notifications) && [[ $owner == :* ]] &&
    pid=$(bus_daemon GetConnectionUnixProcessID s "$owner") &&
    server=$(bus --json=short call "$owner" /org/freedesktop/Notifications org.freedesktop.Notifications GetServerInformation | jq -er 'select(.type == "ssss") | .data[0]')
} 2>/dev/null; then
  if [[ ${server,,} != quickshell ]]; then
    report FAILED Notifications "Competing notification server: $server" 'If switching to Quickshell, stop the competing daemon and remove its autostart.'
  elif pgrep -u "$EUID" -x 'quickshell|qs' | grep -Fx -- "$pid" >/dev/null; then
    report OK Notifications 'Quickshell owns org.freedesktop.Notifications and answered GetServerInformation'
  else
    report FAILED Notifications 'D-Bus owner is not a Quickshell process for this user' 'Check the owner of org.freedesktop.Notifications and your Quickshell session.'
  fi
else
  report FAILED Notifications 'No running notification owner answered GetServerInformation' 'Check Quickshell startup and NotificationServer on this user bus.'
fi

if running hyprpaper; then
  report OK Wallpaper 'hyprpaper running as this user (systemd or session autostart)'
else
  report FAILED Wallpaper 'No hyprpaper process for this user' 'Install hyprpaper and check your existing session autostart or user service and wallpaper paths.'
fi

# The installed CLI lists all targets; `qs ipc show hub` is not supported.
if ! targets=$(qs ipc show 2>/dev/null) || ! awk '
  $1 == "target" { hub = ($2 == "hub") }
  hub && $1 == "function" && $2 ~ /^toggle\(/ { found = 1 }
  END { exit !found }
' <<< "$targets"; then
  report FAILED 'Launcher and shell' 'Quickshell did not expose hub.toggle via IPC' 'Check Quickshell startup and that the active shell config includes the hub.'
elif jq -e 'any(.[]; .submap == "" and .dispatcher == "exec" and
    (.arg | test("^(qs|quickshell)\\s+ipc\\s+call\\s+hub\\s+(toggle|show)\\s*$")))' >/dev/null <<< "$binds"; then
  report OK 'Launcher and shell' 'Quickshell hub IPC and a live launcher binding found'
# shortcut: Lua reports dispatcher IDs, not commands; verify the action manually until IPC exposes them.
elif jq -e 'any(.[]; .submap == "" and .modmask == 64 and (.key | ascii_upcase) == "D" and
    .dispatcher == "HL.Dispatcher(exec_cmd)" and (.arg | test("^[0-9]+$")))' >/dev/null <<< "$binds"; then
  report UNVERIFIED 'Launcher and shell' 'Hub IPC and live Super+D found; Hyprland hides the Lua command' 'Press Super+D yourself to confirm it opens the launcher.'
else
  report FAILED 'Launcher and shell' 'Hub IPC works, but no known live launcher binding found' 'Check your Hyprland binds for qs ipc call hub toggle and test the shortcut.'
fi

if command_ok wpctl && running pipewire && running wireplumber; then
  report OK Audio 'PipeWire and WirePlumber running as this user; wpctl available'
else
  report FAILED Audio 'Missing wpctl or a current-user PipeWire/WirePlumber process' 'Install pipewire and wireplumber; check their user units without replacing your audio server.'
fi

portal_path=/org/freedesktop/portal/desktop
if ! bus get-property org.freedesktop.portal.Desktop "$portal_path" org.freedesktop.portal.FileChooser version >/dev/null 2>&1; then
  report FAILED 'XDG portal' 'No live FileChooser interface on the desktop portal' 'Check xdg-desktop-portal.service and configure a FileChooser backend (GTK is the default fallback package).'
elif ! bus get-property org.freedesktop.impl.portal.desktop.hyprland "$portal_path" org.freedesktop.impl.portal.ScreenCast version >/dev/null 2>&1; then
  report FAILED 'XDG portal' 'FileChooser available; Hyprland ScreenCast backend not responding' 'Check xdg-desktop-portal-hyprland and its user service and session environment.'
else
  report OK 'XDG portal' 'FileChooser frontend and Hyprland ScreenCast backend answered without activation'
fi
exit "$failed"
