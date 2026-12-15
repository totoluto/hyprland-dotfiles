# Yozora

Yozora is a Hyprland desktop configuration for Arch Linux and CachyOS. It includes a Quickshell desktop shell and managed Hyprland, lock-screen, wallpaper, terminal, and theme configuration. It is not a promise of roadmap features.

## Desktop

The three fixed islands group workspaces, time and playing media, and system controls. Click the clock to pick a date, then open Calendar or Reminders. Switch between Month, Week and Day; click a time slot to add an event. Ctrl+N creates an entry, Ctrl+T returns to today. Leave reminder dates empty for Inbox. The bell opens notification history. Super+D opens the launcher. Escape dismisses the current widget.

Press **Super+P** or click the monitor icon to duplicate, extend or use just the destination. A new screen triggers a prompt, not automatic sharing. Duplicate shows everything on the source. Choose **Keep changes** within 15 seconds or the layout rolls back.

**Super+I → Displays** opens arrangement, identification, mode, rotation, scale and island placement. Drag screens to snap their edges. Islands require 960 × 640 logical pixels; this never disables a screen. Confirmed extended layouts are remembered in `$XDG_CONFIG_HOME/yozora/displays.json` (default `~/.config/yozora/displays.json`). With external screens attached, closing the lid switches to external displays first. Opening it restores the extended layout. System suspend policy is unchanged. These controls require the running Yozora shell and Lua Hyprland; add the two bindings manually if you maintain your own config.

Yozora Settings runs separately from the gear or app menu. From this checkout, preview it with `qs -p quickshell/settings.qml`. Search with Ctrl+F. Preferences live in `$XDG_CONFIG_HOME/yozora/appearance.json` (default `~/.config/yozora/appearance.json`).

### Personalization

- **Settings → Terminal**: preview the bundled Fastfetch logo, import a PNG/JPEG/WebP, search installed built-in logos or hide the logo. **Apply** changes future Fastfetch runs. Image logos use Kitty graphics; the preview shows simplified system details and monochrome ASCII. Local PNG copies live under `fastfetch/logos` in your config directory. Only the recognized Yozora logo block in `fastfetch/config.jsonc` is replaced. If an installer update flags that file as modified, use **Restore default → Apply** first. This does not change shell startup files.

- **Settings → Wallpaper**: import PNG, JPEG or WebP with `python-pillow`. Select **All displays** to change the shared default, or pick one output and **Apply**. **Use default** clears its override. The gallery stores local PNG copies in `$XDG_CONFIG_HOME/yozora/wallpapers` (normally `~/.config/yozora/wallpapers`). Hyprpaper must be running. Super+L and the shell lock action use these preferences without changing idle or sleep policy.
- **Settings → Shortcuts**: click an action’s keys, choose modifiers and press the final key. Use the modifier buttons rather than firing a global shortcut. Escape cancels. Changes reload Hyprland. The editor checks named bindings and stores overrides in `yozora/shortcuts.tsv`, not the Lua file. Keycode bindings and application shortcuts may still conflict. The legacy config does not support editing. To opt in a personal Lua binding, replace its `hl.bind` call, e.g. `require("yozora.shortcuts")("Editor", "SUPER + G", hl.dsp.exec_cmd("kate"))`. Use a unique action name. Do not add a second copy of an existing binding.
- **SDDM** is separate from the installer. Preview the Qt 6 theme from this checkout with `sddm-greeter-qt6 --test-mode --theme "$PWD/sddm/yozora"`. It uses only the bundled Fuji image. Test mode does not validate authentication or launch a real desktop session.

### Calendar and reminders

Local entries stay local. The first shell launch imports the previous `agenda.json` without modifying it. Calendar state, including cached remote data, lives in `$XDG_STATE_HOME/yozora/calendar.json` (default `~/.local/state/yozora/`). It is user-private, not encrypted.

In **Settings → CalDAV**, enter one direct HTTPS DAV endpoint (for example `https://cloud.example.org/remote.php/dav/`) and username. Connect opens a separate password prompt. Use an app password with HTTP Basic authentication. Sync needs `python-icalendar`, `python-recurring-ical-events`, `zenity`, `libsecret` and an unlocked Secret Service keyring. There are no redirects or OAuth login flows.

Available event calendars and task lists sync automatically. Choose a writable destination when creating an entry; the default is local. The running shell checks every five minutes and after changes. Use **Sync now** to retry. Pending edits survive restart. Conflicts remain in Settings until you choose **Keep local** or **Use server**. Disconnect removes the local account cache and stored credential, not server data. Resolve pending changes first.

The editor supports single-day events, notes, dated or undated tasks and completion. Complex items including recurring meetings are read-only. Recurring events expand around the selected date. While Yozora runs, timed events notify 30 minutes before the start and timed reminders at their due time. All-day events and date-only reminders notify at 09:00 local time. Undated tasks do not notify. Missed tasks surface as overdue; past event starts are not replayed. These are local rules, not server alarm settings.

Use the popup or bell history to snooze for **10 minutes** or **1 hour**, or **Complete** an editable task. Dismissing an alert does not complete the task. Do Not Disturb keeps alerts in history without popups. Active alerts return silently after restart. The shell does not wake a sleeping device.

## Install or update

Use an up-to-date Arch/CachyOS system with Git, Python 3, bubblewrap (`bwrap`), and a Lua-capable Hyprland; Hyprland 0.57.2 is the tested version. From a terminal:

```sh
git clone https://github.com/totoluto/hyprland-dotfiles.git
cd hyprland-dotfiles
./install.sh --packages
./install.sh --dry-run
./install.sh
```

The default installs configuration only: it does not install packages, enable services, reload Hyprland, or remove existing configuration. Review the dry-run paths and resolve any reported conflict before proceeding. The installer stages and validates a versioned release, preserves managed-file backups, and stops rather than overwriting detected local changes. Put reviewed local files under `~/.config/yozora/overrides/config/` or `~/.config/yozora/overrides/data/`, then run `./install.sh --update`. The dashboard is retired. Keep personal plugin files outside the managed tree; they are no longer loaded.

`./install.sh --packages` and `./install.sh --services` are separate, explicit opt-ins. They inspect before proposing package installation or service enablement and ask for confirmation. `./install.sh --doctor` reports dependency checks and, from a logged-in Hyprland session, checks session roles. Its Super+D launcher check is explicitly UNVERIFIED when Lua hides the bound command; press Super+D yourself to confirm it opens the launcher. A successful install is not proof that the desktop works: after login, run the doctor and manually verify authentication prompts, notifications and actions, wallpaper on each display, launcher shortcut and app launch, terminal, file manager, clipboard copy/paste, audio, file chooser, and screen sharing. Check the display and font rendering too.

## Existing Hyprland configurations

The shipped baseline is Lua (`hypr/hyprland.lua`); it selects the Swiss German keyboard layout (`ch`, `de_nodeadkeys`). Check that keyboard change before logging in, especially if you rely on a different layout.

For a clean setup, the installer manages `~/.config/hypr/hyprland.lua`. For an existing Lua config, `./install.sh --keep-lua --dry-run` previews keeping that file and installing the separate `~/.config/hypr/yozora/baseline.lua`. After install, review the baseline for overlapping settings and startup commands; only then manually add `require("yozora.baseline")` to your personal Lua config if appropriate. The baseline is not merged into your config automatically.

If you have a legacy `hyprland.conf`, mixed Lua and `.conf` configuration, a symlinked config, or a custom launch path, inspect and back up your setup yourself first. Do not delete or replace either config to make installation pass. The installer refuses an existing legacy `.conf` and custom launch paths; for mixed configurations, manually decide which settings to adopt into Lua and resolve the conflict before installing. Keep original files and symlink targets intact until you have logged in and verified the result.

## Update and recovery

Fetch/review the repository changes, then preview and apply with `./install.sh --dry-run` and `./install.sh --update`. Releases use migration version 1; the installer checks compatibility with its recorded version and XDG paths. Keep the printed release/backup path. If a managed update needs reverting, run `./install.sh --rollback`; this restores managed files only, not packages, services, or manual edits. If deployment is interrupted, the installer requires `./install.sh --rollback` before another operation: it restores the interrupted transaction when the prior release is still active, or finishes bookkeeping without changing files if the new release was already published. If active state matches neither side, it stops and points to the recorded state for inspection. Never remove backups or personal configs as a recovery shortcut.

For the retired migration command, see [migration notes](migration/README.md).