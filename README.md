<div align="center">

# `black-metal-shell`

Minimal obsidian, slate-grey, and dusty-rose **Quickshell** desktop shell built for **Niri**.  
Layer 4 of the setup after **[black-metal-refind](https://github.com/zaevotic/black-metal-refind)**, **[black-metal-plymouth](https://github.com/zaevotic/black-metal-plymouth)**, and **[black-metal-sddm](https://github.com/zaevotic/black-metal-sddm)**.

`LAYER 04 // DESKTOP SHELL` · `QUICKSHELL 0.3` · `NIRI IPC` · `AWWW` · `MIT`

</div>

---

> **Full Stack Suite:** Wraps up the boot-to-desktop suite alongside **[black-metal-refind](https://github.com/zaevotic/black-metal-refind)** (`LAYER 01`), **[black-metal-plymouth](https://github.com/zaevotic/black-metal-plymouth)** (`LAYER 02`), and **[black-metal-sddm](https://github.com/zaevotic/black-metal-sddm)** (`LAYER 03`).

## Modules

- **Left Obsidian Rail** (`modules/bar/Bar.qml`, `components/TrayMenu.qml`): 46px Niri rail with workspace pills, a live PipeWire audio spectrum, custom obsidian tray menu, clock, and status icons.
- **Top Concave Command Dock** (`modules/bar/MediaIsland.qml`): Expanding Bezier notch with Overview, Media (soundwave scrubber + HD cover art), and Performance (CPU/GPU/RAM gauges) tabs.
- **Settings Studio** (`modules/settings/SettingsWindow.qml`): Right-edge drawer for Profile, Wi-Fi, Bluetooth, Display & Sound, Notifications, Appearance, Wallpaper & Style, Widgets, Lock Screen, Weather (with city autocomplete), and About.
- **Native Session Lockscreen** (`modules/lockscreen/LockScreen.qml`): `WlSessionLock` + PAM locker with 4 layout presets, `grim` live-blur or wallpaper backdrop, media/notification privacy toggles, and a non-locking Safe Preview.
- **Command Palette** (`modules/launcher/Launcher.qml`): App launcher, `cliphist` clipboard picker, shell runner, and quick math calculator.
- **Wallpaper Studio & Live FX** (`modules/wallpaper/WallpaperPicker.qml`, `WallpaperFxOverlay.qml`): `awww` wallpaper browser plus a real-time GPU filter overlay (blur, dim, contrast, hue/tint, vignette, CRT scanlines, VHS glitch, and transitions).
- **Concave Desktop Widgets** (`modules/widgets/DesktopWidgets.qml`): Dual-wing 3D concave overlay with Greeter, synced `lrclib.net` Lyrics + album art, interactive Obsidian Vault graph, countdown rings, and CPU/RAM/Temp scopes.
- **Control Center** (`modules/controlcenter/ControlCenter.qml`): Quick toggles, volume/brightness sliders, inline Wi-Fi/Bluetooth panes, and grouped notification history.
- **Power Menu, OSD & Overlays** (`modules/power/PowerMenu.qml`, `modules/osd/Osd.qml`, `modules/backdrop/`, `modules/notifications/`): Skewed power action cards, bottom volume/brightness OSD notch, Night Light FX, backdrop dimmer, and notification toasts.

## Themes

Comes with 6 dark obsidian presets in `themes/` (`black-metal`, `crimson`, `ash`, `frost`, `violet`, `amber`) and 7 live accent swatches in Settings. Active colors get saved to `~/.local/state/black-metal-shell/colors.json`.

## Dependencies (Arch Linux)

```bash
# Core shell & Wayland stack
sudo pacman -S quickshell niri awww brightnessctl networkmanager bluez pipewire wireplumber pipewire-pulse ttf-jetbrains-mono-nerd qt6-imageformats

# Clipboard history, night light, lockscreen live blur, and native avatar picker
sudo pacman -S cliphist wl-clipboard wlsunset grim python-gobject gtk3
```

## Installation & Niri Setup

```bash
git clone https://github.com/zaevotic/black-metal-shell.git ~/repos/black-metal-shell
cd ~/repos/black-metal-shell
./install.sh
```

Add startup commands and IPC keybinds to `~/.config/niri/config.kdl` (or wherever you want as long as niri can validate it lol):

```kdl
spawn-at-startup "awww-daemon"
spawn-at-startup "wl-paste" "--watch" "cliphist" "store"
spawn-at-startup "qs" "-c" "black-metal-shell" "-d"

binds {
    Mod+Space { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "launcher" "toggle"; }
    Mod+V { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "launcher" "clipboard"; }
    Mod+Slash { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "wallpaper" "toggle"; }
    Mod+N { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "controlcenter" "toggle"; }
    Mod+Shift+N { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "notifications" "clear"; }
    Mod+D { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "dashboard" "toggle"; }
    Mod+Comma { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "settings" "toggle"; }
    Mod+L { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "lock" "lock"; }
    Mod+Shift+Q { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "power" "toggle"; }
}
```

## Planned Features

- **Matugen Dynamic Theming:** Full wallpaper color extraction via `matugen` with dark-obsidian tone clamping so bright wallpapers don't blow out the UI (`scripts/apply-theme.py` already has the initial setup).
- **Layer 4 App Theme Unison:** Finishing touches on live palette syncing across Niri (`colors.kdl`), Ghostty, GTK 3/4, Qt5ct/Qt6ct, and `btop` so apps follow the active shell theme out of the box.
- **Phone Link Integration:** Backend wiring for the Settings `Phone Link` hub (KDE Connect / Valent / ADB + `scrcpy`) covering notification mirroring, two-way clipboard sync, wireless file drop, battery telemetry, and screen mirroring. Exploring my options right now.

## Inspiration & Credits

- Built from scratch, with Quickshell and Niri architecture patterns inspired by **[AnoRebel/AnoShell](https://github.com/AnoRebel/AnoShell)**, **[Ali-SZ/DankMaterialShell](https://github.com/Ali-SZ/DankMaterialShell)**, **[caelestia-dots/shell](https://github.com/caelestia-dots/shell)**, and **[noctalia-dev/noctalia](https://github.com/noctalia-dev/noctalia)**.
- Typography: [JetBrains Mono Nerd Font](https://www.nerdfonts.com/).

## License

MIT. See [LICENSE](LICENSE).
