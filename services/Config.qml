pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: (Quickshell.env("HOME") || "").replace(/\/+$/, "")
    readonly property string shellDir: Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
    readonly property string configDir: homeDir + "/.config/black-metal-shell"
    readonly property string configPath: configDir + "/config.json"
    readonly property string stateDir: homeDir + "/.local/state/black-metal-shell"

    // Reactive persistent settings
    property string profileName: (Quickshell.env("USER") || "user")
    property string profileBio: ""
    property string profileAvatar: ""                   // optional custom image path (falls back to ~/.face)
    property int    nightLightTemp: 3800                // 3200 | 3800 | 4500 | 5200
    property bool   weatherAutoLocation: true           // auto-detect city via IP geolocation
    property string weatherLocation: ""                 // custom city / postal code / lat,lon when auto is off
    property string weatherUnit: "C"                    // "C" | "F"
    property string themeMode: "static"                 // "static" | "matugen"
    property string themePreset: "black-metal"          // "black-metal" | "ash" | "crimson" | "frost" | "violet" | "amber"
    property string currentWallpaper: ""
    property string wallpaperDir: homeDir + "/Pictures/wallpapers"
    property string wallpaperTransition: "grow"         // grow | outer | wipe | wave | fade | left | right | top | bottom | center | any | random | none
    property real   wallpaperDuration: 1.1              // seconds
    property string wallpaperPosition: "center"         // center | top-left | top-right | bottom-left | bottom-right | any
    property string wallpaperResize: "crop"             // crop | fit | stretch | no
    property string wallpaperFilter: "Lanczos3"         // Lanczos3 | Mitchell | Nearest
    property var    wallpaperFavorites: []              // list of favorite file paths
    property bool   matugenOnWallpaper: false           // auto-run matugen when picking a wallpaper
    property bool   syncLayer4Apps: true                // propagate palette to niri, ghostty, gtk, qt, btop
    property string workspaceStyle: "dots"              // "dots" | "korean" | "numeric"
    property bool   clock24h: true
    property int    barWidth: 46
    property int    barMargin: 8
    property int    barHeight: 38
    property int    barMarginTop: 8
    property int    barMarginSide: 140
    property bool   showMediaInBar: true
    property bool   showVisualizer: true
    property bool   osdEnabled: true
    property bool   dndEnabled: false

    // Live Desktop Widgets
    property bool   widgetsEnabled: true
    property bool   widgetGreeting: true
    property bool   widgetVault: true
    property bool   widgetLyrics: true
    property bool   widgetCountdowns: true
    property bool   widgetSystem: true
    property string widgetBirthday: ""                  // "MM-DD" (e.g. "07-14")
    property string obsidianVaultPath: ""               // empty = auto-detect from Obsidian config
    property string lockLayout: "swiss"                 // "swiss" | "rail" | "landscape" | "hud"
    property string lockBackdrop: "screen"              // "screen" | "wallpaper"
    property real   lockBlur: 0.92                      // 0.0 .. 1.0
    property real   lockDim: 0.55                       // 0.0 .. 0.85
    property bool   lockShowMedia: true
    property bool   lockShowNotifications: true
    property bool   lockShowPower: true

    // Live Wallpaper Overlay / FX settings
    property real   wpFxBlur: 0.0                       // 0.0 .. 1.0
    property real   wpFxDim: 0.0                        // 0.0 .. 0.85
    property real   wpFxContrast: 0.0                   // -0.5 .. 0.8
    property real   wpFxSaturation: 0.0                 // -1.0 .. 0.8
    property real   wpFxBrightness: 0.0                 // -0.5 .. 0.5
    property real   wpFxTint: 0.0                       // 0.0 .. 1.0
    property real   wpFxHue: -1.0                       // -1.0 = theme accent, 0.0 .. 1.0 = custom HSL hue
    property real   wpFxVignette: 0.0                   // 0.0 .. 1.0
    property real   wpFxScanlines: 0.0                  // 0.0 .. 1.0
    property string wpFxGlitch: "off"                   // "off" | "subtle" | "heavy"
    property string wpFxPreset: "clean"                 // "clean" | "noir" | "frosted" | "rose" | "glitch" | "custom"

    readonly property bool wpFxNeedsPixel: (
        wpFxBlur > 0.005 ||
        Math.abs(wpFxContrast) > 0.005 ||
        Math.abs(wpFxSaturation) > 0.005 ||
        Math.abs(wpFxBrightness) > 0.005 ||
        wpFxTint > 0.005 ||
        wpFxGlitch !== "off"
    )
    readonly property bool wpFxAnyActive: (
        wpFxNeedsPixel ||
        wpFxDim > 0.005 ||
        wpFxVignette > 0.005 ||
        wpFxScanlines > 0.005
    )

    function applyWallpaperFxPreset(presetId) {
        if (presetId === "clean") {
            wpFxBlur = 0.0; wpFxDim = 0.0; wpFxContrast = 0.0; wpFxSaturation = 0.0
            wpFxBrightness = 0.0; wpFxTint = 0.0; wpFxHue = -1.0; wpFxVignette = 0.0; wpFxScanlines = 0.0; wpFxGlitch = "off"
        } else if (presetId === "noir") {
            wpFxBlur = 0.0; wpFxDim = 0.28; wpFxContrast = 0.28; wpFxSaturation = -1.0
            wpFxBrightness = 0.0; wpFxTint = 0.0; wpFxHue = -1.0; wpFxVignette = 0.58; wpFxScanlines = 0.0; wpFxGlitch = "off"
        } else if (presetId === "frosted") {
            wpFxBlur = 0.45; wpFxDim = 0.24; wpFxContrast = 0.06; wpFxSaturation = -0.15
            wpFxBrightness = 0.0; wpFxTint = 0.0; wpFxHue = -1.0; wpFxVignette = 0.38; wpFxScanlines = 0.0; wpFxGlitch = "off"
        } else if (presetId === "rose") {
            wpFxBlur = 0.08; wpFxDim = 0.22; wpFxContrast = 0.14; wpFxSaturation = -0.55
            wpFxBrightness = 0.0; wpFxTint = 0.28; wpFxHue = -1.0; wpFxVignette = 0.48; wpFxScanlines = 0.0; wpFxGlitch = "off"
        } else if (presetId === "glitch") {
            wpFxBlur = 0.0; wpFxDim = 0.16; wpFxContrast = 0.22; wpFxSaturation = -0.20
            wpFxBrightness = 0.0; wpFxTint = 0.10; wpFxHue = -1.0; wpFxVignette = 0.52; wpFxScanlines = 0.48; wpFxGlitch = "subtle"
        }
        wpFxPreset = presetId
        save()
    }

    property bool ready: false

    function expandPath(p) {
        if (!p) return ""
        if (p.startsWith("~/")) return homeDir + p.slice(1)
        return p
    }

    function isFavoriteWallpaper(path) {
        if (!path || !root.wallpaperFavorites) return false
        return root.wallpaperFavorites.indexOf(path) >= 0
    }

    function toggleFavoriteWallpaper(path) {
        if (!path) return
        const list = (root.wallpaperFavorites || []).slice()
        const idx = list.indexOf(path)
        if (idx >= 0) list.splice(idx, 1)
        else list.push(path)
        root.wallpaperFavorites = list
        root.save()
    }

    function save() {
        const payload = JSON.stringify({
            profileName: root.profileName,
            profileBio: root.profileBio,
            profileAvatar: root.profileAvatar,
            nightLightTemp: root.nightLightTemp,
            weatherAutoLocation: root.weatherAutoLocation,
            weatherLocation: root.weatherLocation,
            weatherUnit: root.weatherUnit,
            themeMode: root.themeMode,
            themePreset: root.themePreset,
            currentWallpaper: root.currentWallpaper,
            wallpaperDir: root.wallpaperDir,
            wallpaperTransition: root.wallpaperTransition,
            wallpaperDuration: root.wallpaperDuration,
            wallpaperPosition: root.wallpaperPosition,
            wallpaperResize: root.wallpaperResize,
            wallpaperFilter: root.wallpaperFilter,
            wallpaperFavorites: root.wallpaperFavorites,
            matugenOnWallpaper: root.matugenOnWallpaper,
            syncLayer4Apps: root.syncLayer4Apps,
            workspaceStyle: root.workspaceStyle,
            clock24h: root.clock24h,
            barHeight: root.barHeight,
            barMarginTop: root.barMarginTop,
            barMarginSide: root.barMarginSide,
            showMediaInBar: root.showMediaInBar,
            showVisualizer: root.showVisualizer,
            osdEnabled: root.osdEnabled,
            dndEnabled: root.dndEnabled,
            widgetsEnabled: root.widgetsEnabled,
            widgetGreeting: root.widgetGreeting,
            widgetVault: root.widgetVault,
            widgetLyrics: root.widgetLyrics,
            widgetCountdowns: root.widgetCountdowns,
            widgetSystem: root.widgetSystem,
            widgetBirthday: root.widgetBirthday,
            obsidianVaultPath: root.obsidianVaultPath,
            lockLayout: root.lockLayout,
            lockBackdrop: root.lockBackdrop,
            lockBlur: root.lockBlur,
            lockDim: root.lockDim,
            lockShowMedia: root.lockShowMedia,
            lockShowNotifications: root.lockShowNotifications,
            lockShowPower: root.lockShowPower,
            wpFxBlur: root.wpFxBlur,
            wpFxDim: root.wpFxDim,
            wpFxContrast: root.wpFxContrast,
            wpFxSaturation: root.wpFxSaturation,
            wpFxBrightness: root.wpFxBrightness,
            wpFxTint: root.wpFxTint,
            wpFxHue: root.wpFxHue,
            wpFxVignette: root.wpFxVignette,
            wpFxScanlines: root.wpFxScanlines,
            wpFxGlitch: root.wpFxGlitch,
            wpFxPreset: root.wpFxPreset
        }, null, 2) + "\n"
        saveProc.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$3\"", "sh", root.configDir, payload, root.configPath]
        saveProc.running = true
    }

    function saveDebounced() {
        saveDebounceTimer.restart()
    }

    Timer {
        id: saveDebounceTimer
        interval: 220
        repeat: false
        onTriggered: root.save()
    }

    Process { id: saveProc }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d.profileName !== undefined) root.profileName = String(d.profileName)
                if (d.profileBio !== undefined) root.profileBio = String(d.profileBio)
                if (d.profileAvatar !== undefined) root.profileAvatar = root.expandPath(String(d.profileAvatar))
                if (d.nightLightTemp !== undefined) root.nightLightTemp = parseInt(d.nightLightTemp, 10) || 3800
                if (d.weatherAutoLocation !== undefined) root.weatherAutoLocation = !!d.weatherAutoLocation
                if (d.weatherLocation !== undefined) root.weatherLocation = String(d.weatherLocation)
                if (d.weatherUnit === "F" || d.weatherUnit === "C") root.weatherUnit = d.weatherUnit
                if (d.themeMode !== undefined) root.themeMode = d.themeMode
                if (d.themePreset !== undefined) root.themePreset = d.themePreset
                if (d.currentWallpaper !== undefined) root.currentWallpaper = d.currentWallpaper
                if (d.wallpaperDir !== undefined) root.wallpaperDir = root.expandPath(d.wallpaperDir)
                if (d.wallpaperTransition !== undefined) root.wallpaperTransition = d.wallpaperTransition
                if (d.wallpaperDuration !== undefined) root.wallpaperDuration = Number(d.wallpaperDuration) || 1.1
                if (d.wallpaperPosition !== undefined) root.wallpaperPosition = d.wallpaperPosition
                if (d.wallpaperResize !== undefined) root.wallpaperResize = d.wallpaperResize
                if (d.wallpaperFilter !== undefined) root.wallpaperFilter = d.wallpaperFilter
                if (Array.isArray(d.wallpaperFavorites)) root.wallpaperFavorites = d.wallpaperFavorites
                if (d.matugenOnWallpaper !== undefined) root.matugenOnWallpaper = !!d.matugenOnWallpaper
                if (d.syncLayer4Apps !== undefined) root.syncLayer4Apps = !!d.syncLayer4Apps
                if (d.workspaceStyle !== undefined) root.workspaceStyle = d.workspaceStyle
                if (d.clock24h !== undefined) root.clock24h = !!d.clock24h
                if (d.barHeight !== undefined) root.barHeight = d.barHeight
                if (d.barMarginTop !== undefined) root.barMarginTop = d.barMarginTop
                if (d.barMarginSide !== undefined) root.barMarginSide = d.barMarginSide
                if (d.showMediaInBar !== undefined) root.showMediaInBar = !!d.showMediaInBar
                if (d.showVisualizer !== undefined) root.showVisualizer = !!d.showVisualizer
                if (d.osdEnabled !== undefined) root.osdEnabled = !!d.osdEnabled
                if (d.dndEnabled !== undefined) root.dndEnabled = !!d.dndEnabled
                if (d.widgetsEnabled !== undefined) root.widgetsEnabled = !!d.widgetsEnabled
                if (d.widgetGreeting !== undefined) root.widgetGreeting = !!d.widgetGreeting
                if (d.widgetVault !== undefined) root.widgetVault = !!d.widgetVault
                if (d.widgetLyrics !== undefined) root.widgetLyrics = !!d.widgetLyrics
                if (d.widgetCountdowns !== undefined) root.widgetCountdowns = !!d.widgetCountdowns
                if (d.widgetSystem !== undefined) root.widgetSystem = !!d.widgetSystem
                if (d.widgetBirthday !== undefined) root.widgetBirthday = String(d.widgetBirthday)
                if (d.obsidianVaultPath !== undefined) root.obsidianVaultPath = root.expandPath(String(d.obsidianVaultPath))
                if (d.lockLayout === "swiss" || d.lockLayout === "rail" || d.lockLayout === "landscape" || d.lockLayout === "hud") {
                    root.lockLayout = d.lockLayout
                }
                if (d.lockBackdrop === "wallpaper" || d.lockBackdrop === "screen") {
                    root.lockBackdrop = d.lockBackdrop
                }
                if (d.lockBlur !== undefined) root.lockBlur = Math.max(0, Math.min(1, Number(d.lockBlur) || 0))
                if (d.lockDim !== undefined) root.lockDim = Math.max(0, Math.min(0.85, Number(d.lockDim) || 0))
                if (d.lockShowMedia !== undefined) root.lockShowMedia = !!d.lockShowMedia
                if (d.lockShowNotifications !== undefined) root.lockShowNotifications = !!d.lockShowNotifications
                if (d.lockShowPower !== undefined) root.lockShowPower = !!d.lockShowPower
                if (d.wpFxBlur !== undefined) root.wpFxBlur = Math.max(0, Math.min(1, Number(d.wpFxBlur) || 0))
                if (d.wpFxDim !== undefined) root.wpFxDim = Math.max(0, Math.min(0.85, Number(d.wpFxDim) || 0))
                if (d.wpFxContrast !== undefined) root.wpFxContrast = Math.max(-0.5, Math.min(0.8, Number(d.wpFxContrast) || 0))
                if (d.wpFxSaturation !== undefined) root.wpFxSaturation = Math.max(-1.0, Math.min(0.8, Number(d.wpFxSaturation) || 0))
                if (d.wpFxBrightness !== undefined) root.wpFxBrightness = Math.max(-0.5, Math.min(0.5, Number(d.wpFxBrightness) || 0))
                if (d.wpFxTint !== undefined) root.wpFxTint = Math.max(0, Math.min(1.0, Number(d.wpFxTint) || 0))
                if (d.wpFxHue !== undefined) root.wpFxHue = Number(d.wpFxHue)
                if (d.wpFxVignette !== undefined) root.wpFxVignette = Math.max(0, Math.min(1, Number(d.wpFxVignette) || 0))
                if (d.wpFxScanlines !== undefined) root.wpFxScanlines = Math.max(0, Math.min(1, Number(d.wpFxScanlines) || 0))
                if (d.wpFxGlitch !== undefined) root.wpFxGlitch = String(d.wpFxGlitch)
                if (d.wpFxPreset !== undefined) root.wpFxPreset = String(d.wpFxPreset)
            } catch (e) {
                console.warn("[Config] parse error:", e)
            }
            root.ready = true
        }
        onLoadFailed: {
            root.ready = true
            root.save()
        }
        onFileChanged: reload()
    }
}
