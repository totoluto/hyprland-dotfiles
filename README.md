<p align="center">
  <img src="./yozora.svg" width="128" alt="Yozora: Mount Fuji under a pink moon">
</p>

# Yozora

**Yozora (夜空)** means “night sky” in Japanese. It’s a Tokyo Night desktop for Arch Linux and CachyOS, built with Hyprland and Quickshell.

![Yozora desktop with workspace controls, appearance settings, a performance widget and Kitty running Fastfetch](./screenshots/image.png)

## Features

- Launch apps with **Super+D** and switch workspaces from the bar.
- Control music, sound, brightness, Wi-Fi and Bluetooth.
- Click the clock for your calendar and reminders, with optional CalDAV sync.
- Mirror or extend displays with **Super+P** and choose a wallpaper for each screen.
- Press **Super+I** to customize shortcuts, widget appearance and your Fastfetch logo.
- Match the desktop with a Hyprlock lock screen and an optional SDDM login theme.

## How to install

Download `yozora` and `yozora.sha256` from [GitHub Releases](https://github.com/totoluto/hyprland-dotfiles/releases). You’ll need Python 3.11+ and a regular user account with sudo access. No Git clone required.

From a TTY outside Hyprland, open the download directory and run:

```sh
sha256sum -c yozora.sha256 && chmod +x yozora
./yozora install --dry-run
```

Review the proposed changes before running `./yozora install`. The default keyboard layout is **Swiss German**.

Log in to Hyprland. For future updates, run `~/.local/bin/yozora update`.

See the [Yozora guide](./GUIDE.md) for optional setup, backups and troubleshooting.
