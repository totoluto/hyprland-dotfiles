# Yozora

Yozora is a Hyprland desktop configuration for Arch Linux and CachyOS. It includes a Quickshell desktop shell and managed Hyprland, lock-screen, wallpaper, terminal, and theme configuration. It is not a promise of roadmap features.

## Desktop

The three fixed islands group workspaces, time and playing media, and system controls. Click the clock to pick a day and add local reminders or all-day events. The bell opens notification history. Super+D opens the launcher. Escape dismisses the current widget.

Press **Super+P** or click the monitor icon to duplicate, extend or use just the destination. A new screen triggers a prompt, not automatic sharing. Duplicate shows everything on the source. Choose **Keep changes** within 15 seconds or the layout rolls back.

**Super+I → Displays** opens arrangement, identification, mode, rotation, scale and island placement. Drag screens to snap their edges. Islands require 960 × 640 logical pixels; this never disables a screen. Confirmed extended layouts are remembered in `$XDG_CONFIG_HOME/yozora/displays.json` (default `~/.config/yozora/displays.json`). With external screens attached, closing the lid switches to external displays first. Opening it restores the extended layout. System suspend policy is unchanged. These controls require the running Yozora shell and Lua Hyprland; add the two bindings manually if you maintain your own config.

Yozora Settings runs separately from the gear or app menu. From this checkout, preview it with `qs -p quickshell/settings.qml`. Search with Ctrl+F. Preferences live in `$XDG_CONFIG_HOME/yozora/appearance.json` (default `~/.config/yozora/appearance.json`). Agenda data is local to the Quickshell instance; it does not sync or fire alarms yet.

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
