pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

Singleton {
    id: root

    readonly property var players: Mpris.players ? Mpris.players.values : []
    property int selectedIndex: -1

    readonly property var activePlayer: {
        const list = root.players
        if (!list || list.length === 0) return null
        if (root.selectedIndex >= 0 && root.selectedIndex < list.length && list[root.selectedIndex]) {
            return list[root.selectedIndex]
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) return list[i]
        }
        return list[0] || null
    }

    readonly property bool hasPlayer: activePlayer !== null
    readonly property bool isPlaying: activePlayer ? !!activePlayer.isPlaying : false
    readonly property string title: activePlayer ? (activePlayer.trackTitle || activePlayer.identity || "") : ""
    readonly property string artist: activePlayer ? (activePlayer.trackArtist || "") : ""
    readonly property string album: activePlayer ? (activePlayer.trackAlbum || "") : ""
    readonly property string identity: activePlayer ? (activePlayer.identity || "") : ""
    readonly property string rawArtUrl: activePlayer ? (activePlayer.trackArtUrl || "") : ""
    readonly property string trackUrl: {
        if (!activePlayer) return ""
        try {
            const m = activePlayer.metadata
            if (m && m["xesam:url"]) return String(m["xesam:url"])
        } catch (e) {}
        return ""
    }

    property string hdArtUrl: ""
    property var hdCache: ({})
    property string activeJobKey: ""

    readonly property string artUrl: hdArtUrl.length > 0 ? hdArtUrl : rawArtUrl

    // Stable key for HD artwork resolution (ignore rotating /tmp chromium filenames when title+artist match)
    readonly property string artTrackKey: {
        if (!hasPlayer || (!title && !rawArtUrl)) return ""
        const stableRaw = rawArtUrl.startsWith("http") ? rawArtUrl : ""
        return identity + "|" + title + "|" + artist + "|" + trackUrl + "|" + stableRaw
    }

    onArtTrackKeyChanged: scheduleArtUpgrade()
    Component.onCompleted: scheduleArtUpgrade()

    function scheduleArtUpgrade() {
        const key = root.artTrackKey
        if (!key) {
            root.hdArtUrl = ""
            hdArtDebounce.stop()
            return
        }
        if (root.hdCache[key]) {
            root.hdArtUrl = root.hdCache[key]
            hdArtDebounce.stop()
            return
        }
        root.hdArtUrl = ""
        if (root.shouldUpgradeArt()) {
            hdArtDebounce.restart()
        } else {
            hdArtDebounce.stop()
        }
    }

    function shouldUpgradeArt() {
        const raw = root.rawArtUrl
        const turl = root.trackUrl
        const idl = root.identity.toLowerCase()
        if (raw.indexOf("ytimg.com") !== -1 || turl.indexOf("youtube.com") !== -1 || turl.indexOf("youtu.be") !== -1) return true
        if (raw.indexOf("googleusercontent.com") !== -1 || raw.indexOf("yt3.ggpht.com") !== -1) return true
        const browsers = ["brave", "chromium", "chrome", "vivaldi", "edge", "opera", "firefox", "zen", "librewolf"]
        for (let i = 0; i < browsers.length; i++) {
            if (idl.indexOf(browsers[i]) !== -1) {
                if (!raw || raw.startsWith("file://") || raw.startsWith("data:")) return true
            }
        }
        return false
    }

    Timer {
        id: hdArtDebounce
        interval: 150
        repeat: false
        onTriggered: {
            const key = root.artTrackKey
            if (!key || !root.shouldUpgradeArt()) return
            if (hdArtProc.running) hdArtProc.running = false
            root.activeJobKey = key
            hdArtProc.command = [
                "python3",
                Config.shellDir + "/scripts/hd-art.py",
                root.title,
                root.artist,
                root.rawArtUrl,
                root.identity,
                root.trackUrl
            ]
            hdArtProc.running = true
        }
    }

    Process {
        id: hdArtProc
        running: false
        stdout: SplitParser {
            onRead: line => {
                const url = (line || "").trim()
                if (!url) return
                const jobKey = root.activeJobKey
                if (jobKey) {
                    const nextCache = Object.assign({}, root.hdCache)
                    nextCache[jobKey] = url
                    root.hdCache = nextCache
                }
                if (jobKey === root.artTrackKey) {
                    root.hdArtUrl = url
                }
            }
        }
    }

    readonly property real position: activePlayer ? (activePlayer.position || 0) : 0
    readonly property real length: activePlayer ? (activePlayer.length || 0) : 0
    readonly property bool canSeek: activePlayer ? (!!activePlayer.canSeek && length > 0) : false

    readonly property bool shuffleSupported: activePlayer ? !!activePlayer.shuffleSupported : false
    readonly property bool shuffle: activePlayer ? !!activePlayer.shuffle : false

    readonly property bool loopSupported: activePlayer ? !!activePlayer.loopSupported : false
    readonly property int  loopState: activePlayer ? (activePlayer.loopState || 0) : 0

    function selectPlayer(idx) {
        if (idx >= 0 && idx < root.players.length) root.selectedIndex = idx
    }

    function togglePlaying() {
        if (activePlayer && activePlayer.canTogglePlaying) activePlayer.togglePlaying()
    }

    function playPause() {
        togglePlaying()
    }

    function next() {
        if (activePlayer && activePlayer.canGoNext) activePlayer.next()
    }

    function previous() {
        if (activePlayer && activePlayer.canGoPrevious) activePlayer.previous()
    }

    function seekTo(seconds) {
        if (!activePlayer || !canSeek) return
        activePlayer.position = Math.max(0, Math.min(length, seconds))
    }

    function toggleShuffle() {
        if (activePlayer && shuffleSupported) activePlayer.shuffle = !activePlayer.shuffle
    }

    function cycleLoop() {
        if (!activePlayer || !loopSupported) return
        const next = (loopState + 1) % 3
        activePlayer.loopState = next
    }

    function refreshPosition() {
        if (activePlayer && activePlayer.positionSupported) {
            activePlayer.positionChanged()
        }
    }

    function formatTime(sec) {
        const s = Math.max(0, Math.floor(sec || 0))
        const m = Math.floor(s / 60)
        const r = s % 60
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0")
    }
}
