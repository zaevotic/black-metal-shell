pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Typography
    readonly property string fontMono: "JetBrainsMono Nerd Font"
    readonly property int radiusSm: 6
    readonly property int radiusMd: 10
    readonly property int radiusLg: 12

    // Default black-metal dusty-rose obsidian tokens (synced with Layers 01-03)
    property string activeName: "black-metal"
    property color bg: "#08090A"
    property color surface: "#111216"
    property color surfaceAlt: "#181A20"
    property color surfaceHover: "#20232B"
    property color borderSubtle: "#2D3139"
    property color border: "#484E5A"
    property color fg: "#DADBDC"
    property color fgMuted: "#C2C8D2"
    property color fgDim: "#949CA8"
    property color accent: "#BE5A66"
    property color accentHi: "#D47A86"
    property color accentSoft: "#A45C66"
    property color accentBg: "#24161A"
    property color urgent: "#E06C75"
    property color ok: "#8FA89B"
    property color warn: "#C9A574"

    property string lastError: ""

    readonly property var presets: [
        { id: "black-metal", label: "Black Metal", sub: "Dusty Rose",    bg: "#08090A", surface: "#181A20", accent: "#BE5A66", accentHi: "#D47A86" },
        { id: "crimson",     label: "Crimson",     sub: "Deep Blood",    bg: "#070708", surface: "#191518", accent: "#B23A48", accentHi: "#D15866" },
        { id: "ash",         label: "Ash",         sub: "Monochrome",    bg: "#08090A", surface: "#181A1E", accent: "#A6AFBC", accentHi: "#CFD6E0" },
        { id: "frost",       label: "Frost",       sub: "Glacial Slate", bg: "#08090B", surface: "#161B22", accent: "#6A99B5", accentHi: "#8AB8D4" },
        { id: "violet",      label: "Violet",      sub: "Nocturne",      bg: "#08080B", surface: "#191722", accent: "#8F6CB8", accentHi: "#AD8CD6" },
        { id: "amber",       label: "Amber",       sub: "Ember Ash",     bg: "#090807", surface: "#1C1915", accent: "#C4884E", accentHi: "#DDA46A" }
    ]

    readonly property var accentSwatches: [
        { name: "Rose",    accent: "#BE5A66", hi: "#D47A86", soft: "#A45C66", bg: "#24161A" },
        { name: "Blood",   accent: "#B23A48", hi: "#D15866", soft: "#8C2F39", bg: "#261216" },
        { name: "Silver",  accent: "#A6AFBC", hi: "#CFD6E0", soft: "#7E8794", bg: "#1D2026" },
        { name: "Glacier", accent: "#6A99B5", hi: "#8AB8D4", soft: "#547B94", bg: "#152028" },
        { name: "Violet",  accent: "#8F6CB8", hi: "#AD8CD6", soft: "#745796", bg: "#1E1629" },
        { name: "Sage",    accent: "#6B9E8A", hi: "#8ABCA8", soft: "#537C6C", bg: "#14221D" },
        { name: "Amber",   accent: "#C4884E", hi: "#DDA46A", soft: "#9E6E3F", bg: "#261B12" }
    ]

    function applyAccentSwatch(sw) {
        if (!sw) return
        root.accent = sw.accent
        root.accentHi = sw.hi
        root.accentSoft = sw.soft
        root.accentBg = sw.bg
    }

    function _applyColorMap(name, c) {
        if (!c) return
        root.activeName = name || "black-metal"
        if (c.bg) root.bg = c.bg
        if (c.surface) root.surface = c.surface
        if (c.surface_alt) root.surfaceAlt = c.surface_alt
        if (c.surface_hover) root.surfaceHover = c.surface_hover
        if (c.border_subtle) root.borderSubtle = c.border_subtle
        if (c.border) root.border = c.border
        if (c.fg) root.fg = c.fg
        if (c.fg_muted) root.fgMuted = c.fg_muted
        if (c.fg_dim) root.fgDim = c.fg_dim
        if (c.accent) root.accent = c.accent
        if (c.accent_hi) root.accentHi = c.accent_hi
        if (c.accent_soft) root.accentSoft = c.accent_soft
        if (c.accent_bg) root.accentBg = c.accent_bg
        if (c.urgent) root.urgent = c.urgent
        if (c.ok) root.ok = c.ok
        if (c.warn) root.warn = c.warn
    }

    function applyStatic(presetId) {
        const id = presetId || Config.themePreset || "black-metal"
        const jsonPath = Config.shellDir + "/themes/" + id + ".json"
        Config.themeMode = "static"
        Config.themePreset = id
        Config.save()

        const targets = Config.syncLayer4Apps ? "niri,ghostty,gtk,qt,btop" : ""
        applyProc.command = [
            "python3", Config.shellDir + "/scripts/apply-theme.py",
            "--static", jsonPath,
            "--targets", targets
        ]
        applyProc.running = true
    }

    function applyMatugen(wallpaperPath) {
        const img = wallpaperPath || Config.currentWallpaper
        if (!img) {
            root.lastError = "No wallpaper selected for matugen"
            return
        }
        Config.themeMode = "matugen"
        Config.save()
        const targets = Config.syncLayer4Apps ? "niri,ghostty,gtk,qt,btop" : ""
        applyProc.command = [
            "python3", Config.shellDir + "/scripts/apply-theme.py",
            "--matugen", img,
            "--targets", targets
        ]
        applyProc.running = true
    }

    Process {
        id: applyProc
        stderr: SplitParser {
            onRead: line => { root.lastError = line }
        }
        onExited: (code, status) => {
            if (code === 0) {
                root.lastError = ""
                reloadDebounce.restart()
            }
        }
    }

    Timer {
        id: reloadDebounce
        interval: 90
        repeat: false
        onTriggered: activeColorsFile.reload()
    }

    FileView {
        id: activeColorsFile
        path: Config.stateDir + "/colors.json"
        watchChanges: true
        onLoaded: {
            try {
                const d = JSON.parse(text())
                root._applyColorMap(d.name, d.colors)
            } catch (e) {
                console.warn("[Theme] failed reading colors.json:", e)
            }
        }
        onFileChanged: reloadDebounce.restart()
    }
}
