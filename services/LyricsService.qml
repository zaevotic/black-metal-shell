pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool   loading: false
    property bool   hasSynced: false
    property var    lines: []          // [{ time, text }]
    property var    plainLines: []     // fallback unsynced lines
    property int    activeIndex: -1
    property string _activeKey: ""

    readonly property string trackKey: (MediaService.hasPlayer && MediaService.title.length > 0)
        ? (MediaService.title + "|" + MediaService.artist + "|" + Math.round(MediaService.length))
        : ""

    readonly property string prevLine: {
        if (!hasSynced || lines.length === 0) return ""
        if (activeIndex <= 0) return ""
        return lines[activeIndex - 1].text || ""
    }

    readonly property string currentLine: {
        if (hasSynced && lines.length > 0) {
            if (activeIndex >= 0 && activeIndex < lines.length) return lines[activeIndex].text || ""
            return "♪  ·  ·  ·"
        }
        if (loading) return "fetching synced lyrics..."
        if (plainLines.length > 0) return plainLines[0]
        return MediaService.hasPlayer ? "no synced lyrics found" : ""
    }

    readonly property string nextLine: {
        if (hasSynced && lines.length > 0) {
            const ni = activeIndex + 1
            if (ni >= 0 && ni < lines.length) return lines[ni].text || ""
            return ""
        }
        if (!loading && plainLines.length > 1) return plainLines[1]
        return ""
    }

    onTrackKeyChanged: scheduleFetch()

    Connections {
        target: Config
        function onWidgetsEnabledChanged() { scheduleFetch() }
        function onWidgetLyricsChanged() { scheduleFetch() }
    }

    function scheduleFetch() {
        const key = root.trackKey
        root.lines = []
        root.plainLines = []
        root.hasSynced = false
        root.activeIndex = -1

        if (!key || !Config.widgetsEnabled || !Config.widgetLyrics) {
            root.loading = false
            fetchDebounce.stop()
            return
        }
        root.loading = true
        fetchDebounce.restart()
    }

    function updatePosition() {
        if (!hasSynced || lines.length === 0) return
        const pos = MediaService.position + 0.15
        let idx = -1
        for (let i = 0; i < lines.length; i++) {
            if (lines[i].time <= pos) idx = i
            else break
        }
        if (idx !== root.activeIndex) {
            root.activeIndex = idx
        }
    }

    Timer {
        id: fetchDebounce
        interval: 260
        repeat: false
        onTriggered: {
            const key = root.trackKey
            if (!key) return
            if (fetchProc.running) fetchProc.running = false
            root._activeKey = key
            fetchProc.command = [
                "python3",
                Config.shellDir + "/scripts/fetch-lyrics.py",
                MediaService.title,
                MediaService.artist,
                String(Math.round(MediaService.length || 0))
            ]
            fetchProc.running = true
        }
    }

    Process {
        id: fetchProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._activeKey !== root.trackKey) return
                root.loading = false
                const raw = (text || "").trim()
                if (!raw) return
                try {
                    const d = JSON.parse(raw)
                    root.hasSynced = !!d.synced
                    root.lines = Array.isArray(d.lines) ? d.lines : []
                    root.plainLines = Array.isArray(d.plain) ? d.plain : []
                    root.updatePosition()
                } catch (e) {}
            }
        }
        onExited: {
            if (root._activeKey === root.trackKey) root.loading = false
        }
    }

    // Smooth 350ms playback sync while Lyrics widget is visible & music is playing
    Timer {
        interval: 350
        running: Config.widgetsEnabled && Config.widgetLyrics && MediaService.isPlaying
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            MediaService.refreshPosition()
            root.updatePosition()
        }
    }
}
