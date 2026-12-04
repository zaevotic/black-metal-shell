//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.backdrop
import qs.modules.bar
import qs.modules.osd
import qs.modules.launcher
import qs.modules.wallpaper
import qs.modules.controlcenter
import qs.modules.notifications
import qs.modules.settings
import qs.modules.power
import qs.modules.widgets
import qs.modules.lockscreen

ShellRoot {
    id: root

    // Force-initialize autonomous background singletons on startup
    Component.onCompleted: {
        void Config
        void Theme
        void ShellState
        void NiriService
        void AudioService
        void BrightnessService
        void MediaService
        void VisualizerService
        void WeatherService
        void SystemInfoService
        void WallpaperService
        void NotificationService
        void SystemStatsService
        void LyricsService
        void VaultService
    }

    // Per-monitor surfaces
    Variants {
        model: Quickshell.screens
        WallpaperFxOverlay {}
    }

    Variants {
        model: Quickshell.screens
        DesktopWidgets {}
    }

    Variants {
        model: Quickshell.screens
        BackdropScrim {}
    }

    Variants {
        model: Quickshell.screens
        NightLightFx {}
    }

    Variants {
        model: Quickshell.screens
        Bar {}
    }

    Variants {
        model: Quickshell.screens
        MediaIsland {}
    }

    Variants {
        model: Quickshell.screens
        Osd {}
    }

    Variants {
        model: Quickshell.screens
        NotificationToasts {}
    }

    // Lazy-loaded interactive overlays
    Launcher {}
    WallpaperPicker {}
    ControlCenter {}
    SettingsWindow {}
    PowerMenu {}
    LockScreen {}

    // ------------------------------------------------------------------
    // IPC Handlers — trigger from ~/.config/niri/config.kdl via:
    //   qs -p ~/repos/black-metal-shell ipc call <target> <method>
    // ------------------------------------------------------------------
    IpcHandler {
        target: "launcher"
        function toggle(): void {
            if (ShellState.launcherOpen && ShellState.launcherMode === "apps") {
                ShellState.launcherOpen = false
            } else if (ShellState.launcherOpen) {
                ShellState.launcherMode = "apps"
            } else {
                ShellState.closeAllPopups()
                ShellState.launcherMode = "apps"
                ShellState.launcherOpen = true
            }
        }
        function open(): void {
            if (!ShellState.launcherOpen) ShellState.closeAllPopups()
            ShellState.launcherMode = "apps"
            ShellState.launcherOpen = true
        }
        function clipboard(): void {
            if (ShellState.launcherOpen && ShellState.launcherMode === "clip") {
                ShellState.launcherOpen = false
            } else if (ShellState.launcherOpen) {
                ShellState.launcherMode = "clip"
            } else {
                ShellState.closeAllPopups()
                ShellState.launcherMode = "clip"
                ShellState.launcherOpen = true
            }
        }
        function run(): void {
            if (ShellState.launcherOpen && ShellState.launcherMode === "run") {
                ShellState.launcherOpen = false
            } else if (ShellState.launcherOpen) {
                ShellState.launcherMode = "run"
            } else {
                ShellState.closeAllPopups()
                ShellState.launcherMode = "run"
                ShellState.launcherOpen = true
            }
        }
        function close(): void { ShellState.launcherOpen = false }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { ShellState.toggleExclusive("wallpaperOpen") }
        function open(): void   { ShellState.closeAllPopups(); ShellState.wallpaperOpen = true }
        function close(): void  { ShellState.wallpaperOpen = false }
        function rescan(): void { WallpaperService.refresh() }
        function random(): void { WallpaperService.applyRandom(null) }
    }

    IpcHandler {
        target: "controlcenter"
        function toggle(): void { ShellState.toggleExclusive("controlCenterOpen") }
        function close(): void  { ShellState.controlCenterOpen = false }
    }

    IpcHandler {
        target: "dashboard"
        function toggle(): void { ShellState.toggleExclusive("dashboardOpen") }
        function close(): void  { ShellState.dashboardOpen = false }
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { ShellState.toggleExclusive("settingsOpen") }
        function open(): void   { ShellState.closeAllPopups(); ShellState.settingsOpen = true }
        function close(): void  { ShellState.settingsOpen = false }
    }

    IpcHandler {
        target: "power"
        function toggle(): void { ShellState.toggleExclusive("powerMenuOpen") }
        function close(): void  { ShellState.powerMenuOpen = false }
    }

    IpcHandler {
        target: "theme"
        function setStatic(name: string): void { Theme.applyStatic(name) }
        function setMatugen(path: string): void { Theme.applyMatugen(path) }
        function reapply(): void {
            if (Config.themeMode === "matugen" && Config.currentWallpaper.length > 0) {
                Theme.applyMatugen(Config.currentWallpaper)
            } else {
                Theme.applyStatic(Config.themePreset)
            }
        }
    }

    IpcHandler {
        target: "audio"
        function up(): void { AudioService.stepVolume(0.05) }
        function down(): void { AudioService.stepVolume(-0.05) }
        function mute(): void { AudioService.toggleMute() }
        function micMute(): void { AudioService.toggleMicMute() }
    }

    IpcHandler {
        target: "brightness"
        function up(): void { BrightnessService.step(5) }
        function down(): void { BrightnessService.step(-5) }
    }

    IpcHandler {
        target: "media"
        function playPause(): void { MediaService.playPause() }
        function next(): void      { MediaService.next() }
        function previous(): void  { MediaService.previous() }
    }

    IpcHandler {
        target: "notifications"
        function clear(): void     { NotificationService.clearAll() }
        function toggleDnd(): void {
            Config.dndEnabled = !Config.dndEnabled
            Config.save()
        }
    }

    IpcHandler {
        target: "shell"
        function closeAll(): void { ShellState.closeAllPopups() }
    }

    IpcHandler {
        target: "lock"
        function lock(): void   { ShellState.lockScreen() }
        function toggle(): void {
            if (!ShellState.lockScreenOpen) ShellState.lockScreen()
        }
    }
}
