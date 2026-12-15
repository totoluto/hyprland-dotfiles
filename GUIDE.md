# Yozora guide

## Desktop

The three fixed islands group workspaces, time and playing media, and system controls. Click the clock to pick a date, then open Calendar or Reminders. Switch between Month, Week and Day; click a time slot to add an event. Ctrl+N creates an entry, Ctrl+T returns to today. Leave reminder dates empty for Inbox. The bell opens notification history. Super+D opens the launcher. Escape dismisses the current widget.

**Super+I → Autostart** starts applications or scripts once per login. Choose an installed app, browse for an executable script, or enter an executable and arguments. Quote paths containing spaces. Commands run from your home directory without shell expansion. Only add trusted programs.

Leave placement at Default or select a workspace. For Discord, choose workspace 2 and check the suggested window class. If the splash and main windows have different classes, enter both separated by commas. Use `hyprctl -j clients | jq '.[].initialClass'` to check names. Each new matching window opens there without switching workspaces, even when opened later. You can still move it manually. Changes apply at next login; entries live in `$XDG_CONFIG_HOME/yozora/autostart.tsv`.

Press **Super+P** or click the monitor icon to duplicate, extend or use just the destination. A new screen triggers a prompt, not automatic sharing. Duplicate shows everything on the source. Choose **Keep changes** within 15 seconds or the layout rolls back.

**Super+I → Displays** opens arrangement, identification, mode, rotation, scale and island placement. Drag screens to snap their edges. Default workspace starts each independent display on a different workspace when you keep the assignment or reconnect the layout. Auto gives the primary display workspace 1 unless explicitly assigned elsewhere. Islands require 960 × 640 logical pixels; this never disables a screen. Confirmed extended layouts are remembered in `$XDG_CONFIG_HOME/yozora/displays.json` (default `~/.config/yozora/displays.json`). With external screens attached, closing the lid switches to external displays first. Opening it restores the extended layout. System suspend policy is unchanged. These controls require the running Yozora shell and Lua Hyprland; add the two bindings manually if you maintain your own config.

Yozora Settings runs separately from the gear or app menu. From this checkout, preview it with `qs -p quickshell/settings.qml`. Search with Ctrl+F. Preferences live in `$XDG_CONFIG_HOME/yozora/appearance.json` (default `~/.config/yozora/appearance.json`).

### Personalization

- **Settings → Terminal**: preview the bundled Fastfetch logo, import a PNG/JPEG/WebP, search installed built-in logos or hide the logo. **Apply** changes future Fastfetch runs. Image logos use Kitty graphics; the preview shows simplified system details and monochrome ASCII. Local PNG copies live under `fastfetch/logos` in your config directory. Only the recognized Yozora logo block in `fastfetch/config.jsonc` is replaced. The updater preserves personalized Fastfetch configurations. This does not change shell startup files.

- **Settings → Wallpaper**: import PNG, JPEG or WebP with `python-pillow`. Select **All displays** to change the shared default, or pick one output and **Apply**. **Use default** clears its override. The gallery stores local PNG copies in `$XDG_CONFIG_HOME/yozora/wallpapers` (normally `~/.config/yozora/wallpapers`). Hyprpaper must be running. Super+L and the shell lock action use these preferences without changing idle or sleep policy.
- **Settings → Shortcuts**: click an action’s keys, choose modifiers and press the final key. Use the modifier buttons rather than firing a global shortcut. Escape cancels. Changes reload Hyprland. The editor checks named bindings and stores overrides in `yozora/shortcuts.tsv`, not the Lua file. Keycode bindings and application shortcuts may still conflict. To opt in a personal Lua binding, replace its `hl.bind` call, e.g. `require("yozora.shortcuts")("Editor", "SUPER + G", hl.dsp.exec_cmd("kate"))`. Use a unique action name. Do not add a second copy of an existing binding.
- **SDDM** is an explicit installer opt-in. Preview the Qt 6 theme from this checkout with `sddm-greeter-qt6 --test-mode --theme "$PWD/sddm/yozora"`. It uses only the bundled Fuji image. Test mode does not validate authentication or launch a real desktop session.

### Calendar and reminders

Local entries stay local. The first shell launch imports the previous `agenda.json` without modifying it. Calendar state, including cached remote data, lives in `$XDG_STATE_HOME/yozora/calendar.json` (default `~/.local/state/yozora/`). It is user-private, not encrypted.

In **Settings → CalDAV**, enter one direct HTTPS DAV endpoint (for example `https://cloud.example.org/remote.php/dav/`) and username. Connect opens a separate password prompt. Use an app password with HTTP Basic authentication. Sync needs `python-icalendar`, `python-recurring-ical-events`, `zenity`, `libsecret` and an unlocked Secret Service keyring. There are no redirects or OAuth login flows.

Available event calendars and task lists sync automatically. Choose a writable destination when creating an entry; the default is local. The running shell checks every five minutes and after changes. Use **Sync now** to retry. Pending edits survive restart. Conflicts remain in Settings until you choose **Keep local** or **Use server**. Disconnect removes the local account cache and stored credential, not server data. Resolve pending changes first.

The editor supports single-day events, notes, dated or undated tasks and completion. Complex items including recurring meetings are read-only. Recurring events expand around the selected date. While Yozora runs, timed events notify 30 minutes before the start and timed reminders at their due time. All-day events and date-only reminders notify at 09:00 local time. Undated tasks do not notify. Missed tasks surface as overdue; past event starts are not replayed. These are local rules, not server alarm settings.

Use the popup or bell history to snooze for **10 minutes** or **1 hour**, or **Complete** an editable task. Dismissing an alert does not complete the task. Do Not Disturb keeps alerts in history without popups. Active alerts return silently after restart. The shell does not wake a sleeping device.

## Standalone installation

Use a current Arch Linux or CachyOS system with Python 3.11+, pacman, systemd and a regular account with sudo access. The **yozora** asset on [GitHub Releases](https://github.com/totoluto/hyprland-dotfiles/releases) contains the desktop and its installer. No clone, Git, AUR helper or persistent connection to a checkout is required. Download the executable and its checksum from the same trusted release. Review the dry run first, then run the installation from a TTY outside Hyprland:

```sh
sha256sum -c yozora.sha256
chmod +x yozora
./yozora install --dry-run
./yozora install
```

The CLI checks dependencies including Hyprland, Quickshell, portals, fonts, audio, calendar and image support. It asks before `sudo pacman -S --needed` and before enabling NetworkManager and Bluetooth. Review pacman's own transaction. Update your system first if the package databases are stale. An existing alternative network manager is not replaced. The Lua session starts Hyprpaper and the authentication agent. The default keyboard is Swiss German (`ch`, `de_nodeadkeys`); review it before logging in.

Optional flags on install or update:

- `--zsh` adds only an interactive Kitty Fastfetch hook to `~/.zshrc`. It does not change your login shell or replace your prompt.
- `--sddm` installs the bundled theme and enables SDDM for the next boot with separate approval. It never restarts your active display manager or replaces an enabled alternative. Check for conflicting theme settings in `/etc/sddm.conf`. Keep a TTY available when testing login. Numbered backups are kept alongside replaced system files.

## Updates and checks

The installed executable is `~/.local/bin/yozora`. Add that directory to PATH or use the full path. Run `doctor` after logging in; it distinguishes missing dependencies from session checks that need a logged-in desktop. Manually verify authentication, screen sharing, clipboard and audio.

```sh
yozora version
yozora doctor
yozora update --dry-run
yozora update
yozora update --file ~/Downloads/yozora
yozora update --bundled --dry-run
```

Online updates download the latest stable release, check the asset SHA-256 against GitHub metadata and match its version with the release tag. This trusts the GitHub repository and release account; it is not an independent signature. `--file` runs the supplied installer, including for dry runs: **only use trusted, verified releases**. `--bundled` reapplies the running executable's release without fetching. Local deployment needs no network if all system dependencies are already present. Release files do not include Arch packages. Downgrades are refused.

### Files and recovery

Yozora copies regular files into XDG config and data directories (normally `~/.config` and `~/.local/share`), including the GTK theme, fonts and Settings entry. Symlinked destinations are refused. No entire config directory is replaced. Runtime preferences, imported wallpapers, calendar data and unrelated files remain local. Changed files are compared with the last installed hashes. Local edits survive if the release did not change that file. When both changed, you must confirm replacement or cancel. A legacy `hyprland.conf` must be backed up and removed with consent to switch to Lua. Obsolete files are removed only if unmodified. The CLI never reads release files from a checkout at runtime.

The manifest and private backups live under `$XDG_STATE_HOME/yozora/installer` (default `~/.local/state/yozora/installer`). Retain backups while checking the new session. An unsuccessful user-file transaction restores prior files. After interruption rerun the downloaded installer with `install` for a fresh setup or `update --bundled` for an existing installation. Recovery stops on unexpected edits. Package, service and login-manager changes are separate and not rolled back. Do not delete old backups or linked personal configurations as a shortcut.

### Releasing Yozora

For user-facing changes, run `npm ci --ignore-scripts` with Node 24 and `npm run changeset`. Choose a patch, minor or major bump and write a user-facing summary. Commit the generated `.changeset/*.md` alongside the change. Node is for maintainers only; nothing is published to npm.

After checks pass on `master`, Actions opens or updates **Release Yozora** from `changeset-release/master`. Review the version, lockfile and changelog before merging. Only merging that branch into `master` triggers the release job. It tests the merged commit, builds the executable, verifies its checksum and publishes `yozora` and `yozora.sha256` on the matching `vX.Y.Z` GitHub release. Do not tag manually. The repository must allow Actions to create pull requests.

Ubuntu CI skips the full Arch installation test. Before merging, run the suite with Hyprland and bubblewrap on Arch or CachyOS.

### Building a local candidate

From a clean reviewed checkout on Arch or CachyOS, for example:

```sh
python3 -B -m unittest discover -s tests
python3 cli/build.py 1.0.0 dist/yozora
(cd dist && sha256sum yozora > yozora.sha256)
dist/yozora version
dist/yozora install --dry-run
```

The builder reads tracked desktop paths and materializes internal theme links as regular files. The version is supplied at build time. A release does not include the repository, tests or developer tools.