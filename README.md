<div align="center">

# `black-metal-shell`

Minimal obsidian, slate-grey, and dusty-rose **Quickshell** desktop shell built for **Niri**.  
Layer 4 continuation of **[black-metal-refind](https://github.com/zaevotic/black-metal-refind)**, **[black-metal-plymouth](https://github.com/zaevotic/black-metal-plymouth)**, and **[black-metal-sddm](https://github.com/zaevotic/black-metal-sddm)**.

`LAYER 04 // DESKTOP SHELL` · `QUICKSHELL 0.3` · `NIRI IPC` · `AWWW` · `MIT`

</div>

---

> **Full Stack Suite:** Completes the outside-in boot and desktop suite alongside **[black-metal-refind](https://github.com/zaevotic/black-metal-refind)** (`LAYER 01`), **[black-metal-plymouth](https://github.com/zaevotic/black-metal-plymouth)** (`LAYER 02`), and **[black-metal-sddm](https://github.com/zaevotic/black-metal-sddm)** (`LAYER 03`).

## Modules

- **Left Obsidian Rail (`modules/bar/Bar.qml`):** Slim 46px vertical rail matched to Niri's 8px gap grid with smooth fullscreen slide-out/in, liquid sliding workspace indicators (morph pills, Korean `일/이/삼`, or numeric), a live 14-band PipeWire vertical audio spectrum (`scripts/audio-spectrum.py`), rotated active window capsule, collapsible `SystemTray` drawer, stacked clock, and unified status cluster.
- **Top Concave Command Dock (`modules/bar/MediaIsland.qml`):** Seamless Bezier concave top notch that expands into a 3-tab HUD (`OVERVIEW [1]`, `MEDIA [2]`, `PERFORMANCE [3]`) with live weather (`wttr.in`), 2x2 quick toggles, interactive calendar, 54-bar soundwave seek scrubber, automatic HD YouTube/browser thumbnail resolver (`scripts/hd-art.py`), and dual-ring CPU/GPU/Memory arc gauges.
- **Right-Edge Concave Settings Studio (`modules/settings/SettingsWindow.qml`):** Android-style categorized settings drawer emerging from the right screen edge with dedicated `Profile` (including native GTK3 image upload via `scripts/pick-image.py`), `Wi-Fi` (inline passphrase prompt + `nmcli`), `Bluetooth` (native `Quickshell.Bluetooth` + `rfkill`), `Phone Link` (UI staging hub), `Display & Sound` (backlight + `wlsunset` warmth + PipeWire), `Notifications`, `Appearance` (6 obsidian presets + quick accent tints), `Wallpaper & Style` (transitions + live GPU wallpaper FX), `Widgets & Shell`, `Weather` (auto IP geolocation, custom location, Celsius/Fahrenheit), and `About Device`.
- **Bloom-Out Command Palette (`modules/launcher/Launcher.qml`):** Expands outward from the top-left Arch glyph with `APPS` (3-column grid or list), `CLIP` (`cliphist` history), `RUN` shell command runner, and an inline math calculator.
- **Obsidian Wallpaper Studio & Live FX (`modules/wallpaper/WallpaperPicker.qml`, `modules/wallpaper/WallpaperFxOverlay.qml`):** Two-screen `awww` wallpaper manager. The **Studio** screen shows a large live preview (with filters applied) next to tabbed `MOTION` (13 transitions, speed, origin), `DISPLAY` (resize, scale filter), `FILTERS` (presets plus blur, dim, contrast, saturation, tint, vignette, CRT scanlines, VHS glitch) and `COLOR` (theme presets, auto-matugen) options. **Select Wallpaper** opens the **Gallery**: recursive `~/Pictures/wallpapers` browser with folder tabs, search, favorites, randomizer, and `.gif` support. A `WlrLayer.Bottom` GPU overlay applies the filters in real time and plays its own fade, wipe, and iris transitions so wallpaper changes stay animated while filters are on.
- **Control Center (`modules/controlcenter/ControlCenter.qml`):** Blooms outward from the bottom-left status cluster with quick toggles, audio/brightness sliders, inline Wi-Fi and Bluetooth panes, and grouped notification history.
- **Skewed Power Menu & Bottom Mirror OSD (`modules/power/PowerMenu.qml`, `modules/osd/Osd.qml`):** 5 floating skewed obsidian parallelogram session cards (`LOCK`, `SUSPEND`, `LOGOUT`, `REBOOT`, `SHUTDOWN`) with two-step confirmation on destructive actions, plus a click-through bottom concave volume/brightness OSD notch.
- **Backdrop Scrim, Night Light FX & Toasts (`modules/backdrop/BackdropScrim.qml`, `modules/backdrop/NightLightFx.qml`, `modules/notifications/NotificationToasts.qml`):** `WlrLayer.Top` dimmer that dims desktop windows while keeping all `WlrLayer.Overlay` shell surfaces sharp and undimmed, blink-free warm spread Night Light transition, and top-right urgency-coded notification toasts.

## Themes

`black-metal-shell` ships with 6 built-in dark obsidian presets in `themes/` (`black-metal`, `crimson`, `ash`, `frost`, `violet`, `amber`) plus 7 live accent tint swatches in Settings. Active shell tokens are persisted in `~/.local/state/black-metal-shell/colors.json`.

## Dependencies (Arch Linux)

```bash
# Core shell & Wayland stack
sudo pacman -S quickshell niri awww brightnessctl networkmanager bluez pipewire wireplumber pipewire-pulse ttf-jetbrains-mono-nerd qt6-imageformats

# Clipboard history, night light, and native avatar picker
sudo pacman -S cliphist wl-clipboard wlsunset python-gobject gtk3
```

## Installation & Niri Setup

```bash
git clone https://github.com/zaevotic/black-metal-shell.git ~/repos/black-metal-shell
cd ~/repos/black-metal-shell
./install.sh
```

Add startup commands and IPC keybinds to `~/.config/niri/config.kdl`:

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
    Mod+Shift+Q { spawn "qs" "-c" "black-metal-shell" "ipc" "call" "power" "toggle"; }
}
```

## Planned Features

- **Matugen Dynamic Theming:** Full end-to-end wallpaper color extraction via `matugen` with automatic dark-obsidian tone clamping (initial scaffolding exists in `scripts/apply-theme.py`).
- **Layer 4 App Theme Unison:** Verified live palette synchronization across Niri (`colors.kdl`), Ghostty, GTK 3/4, Qt5ct/Qt6ct, and `btop` so desktop apps follow the active shell theme seamlessly.
- **Phone Link Integration:** Backend wiring for the Settings `Phone Link` hub (KDE Connect / Valent / ADB + `scrcpy`) covering notification mirroring, two-way clipboard sync, wireless file drop, battery telemetry, and screen mirroring.
- **Desktop Widgets:** Customizable floating desktop widgets (clock, weather, media, and system telemetry modules) anchored to the wallpaper layer with drag positioning and per-widget toggles in Settings.
- **Native Quickshell Lockscreen:** Built-in `WlSessionLock` + PAM obsidian lockscreen (currently `LOCK` in the Power Menu delegates to `hyprlock`, `swaylock`, or `waylock`).

## Inspiration & Credits

- Architecture and Quickshell patterns inspired by **[AnoRebel/AnoShell](https://github.com/AnoRebel/AnoShell)**, **[Ali-SZ/DankMaterialShell](https://github.com/Ali-SZ/DankMaterialShell)**, **[caelestia-dots/shell](https://github.com/caelestia-dots/shell)**, and **[noctalia-dev/noctalia](https://github.com/noctalia-dev/noctalia)**.
- Typography: [JetBrains Mono Nerd Font](https://www.nerdfonts.com/).

## License

MIT. See [LICENSE](LICENSE).
