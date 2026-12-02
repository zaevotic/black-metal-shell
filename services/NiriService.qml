pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
    id: root

    readonly property string socketPath: Quickshell.env("NIRI_SOCKET") || ""
    property var workspaces: []           // sorted list of workspace objects
    property var windows: []              // list of window objects
    property var activeWindow: null       // focused window object
    property bool inOverview: false
    property int _fsRev: 0

    // Reactive Wayland toplevel fullscreen watcher (zero-latency per-screen detection)
    Instantiator {
        model: ToplevelManager.toplevels
        delegate: Connections {
            required property var modelData
            target: modelData
            function onFullscreenChanged() { root._fsRev++ }
            function onActivatedChanged() { root._fsRev++ }
        }
    }

    function isFullscreenOnOutput(outputName) {
        void root._fsRev
        if (root.inOverview) return false
        const active = ToplevelManager.activeToplevel
        if (active && active.fullscreen) {
            if (!outputName || !active.screens || active.screens.length === 0) return true
            for (let i = 0; i < active.screens.length; i++) {
                if (active.screens[i] && active.screens[i].name === outputName) return true
            }
        }
        const list = ToplevelManager.toplevels ? ToplevelManager.toplevels.values : []
        for (let i = 0; i < list.length; i++) {
            const t = list[i]
            if (!t || !t.fullscreen || !t.activated) continue
            if (!outputName || !t.screens || t.screens.length === 0) return true
            for (let j = 0; j < t.screens.length; j++) {
                if (t.screens[j] && t.screens[j].name === outputName) return true
            }
        }
        return false
    }

    readonly property var koreanNumerals: ["일", "이", "삼", "사", "오", "육", "칠", "팔", "구", "십"]

    function workspaceLabel(ws) {
        if (!ws) return ""
        const idx = ws.idx || 1
        if (Config.workspaceStyle === "korean") {
            return (idx >= 1 && idx <= koreanNumerals.length) ? koreanNumerals[idx - 1] : String(idx)
        }
        if (Config.workspaceStyle === "dots") {
            return ws.is_focused ? "●" : "○"
        }
        return ws.name ? ws.name : String(idx)
    }

    function workspacesForOutput(outputName) {
        const list = root.workspaces || []
        const filtered = outputName ? list.filter(w => !w.output || w.output === outputName) : list
        return filtered.sort((a, b) => (a.idx || 0) - (b.idx || 0))
    }

    function workspaceHasWindows(wsId) {
        for (let i = 0; i < root.windows.length; i++) {
            if (root.windows[i].workspace_id === wsId) return true
        }
        return false
    }

    function _sendAction(actionObj) {
        if (!root.socketPath) return
        reqSocket.connected = true
        reqSocket.write(JSON.stringify({ Action: actionObj }) + "\n")
        reqSocket.flush()
    }

    function focusWorkspace(wsId) {
        _sendAction({ FocusWorkspace: { reference: { Id: wsId } } })
    }

    function focusWorkspaceIndex(idx) {
        _sendAction({ FocusWorkspace: { reference: { Index: idx } } })
    }

    function focusWorkspaceUp() {
        _sendAction({ FocusWorkspaceUp: {} })
    }

    function focusWorkspaceDown() {
        _sendAction({ FocusWorkspaceDown: {} })
    }

    function toggleOverview() {
        _sendAction({ ToggleOverview: {} })
    }

    function _updateActiveWindow() {
        let found = null
        for (let i = 0; i < root.windows.length; i++) {
            if (root.windows[i].is_focused) {
                found = root.windows[i]
                break
            }
        }
        root.activeWindow = found
    }

    function _handleEvent(ev) {
        if (!ev) return
        if (ev.WorkspacesChanged) {
            root.workspaces = ev.WorkspacesChanged.workspaces || []
        } else if (ev.WorkspaceActivated) {
            const actId = ev.WorkspaceActivated.id
            const focused = !!ev.WorkspaceActivated.focused
            root.workspaces = root.workspaces.map(ws => {
                const copy = Object.assign({}, ws)
                if (copy.id === actId) {
                    copy.is_active = true
                    if (focused) copy.is_focused = true
                } else {
                    if (focused) copy.is_focused = false
                }
                return copy
            })
        } else if (ev.WorkspaceUrgencyChanged) {
            const uId = ev.WorkspaceUrgencyChanged.id
            const urg = !!ev.WorkspaceUrgencyChanged.urgent
            root.workspaces = root.workspaces.map(ws => ws.id === uId ? Object.assign({}, ws, { is_urgent: urg }) : ws)
        } else if (ev.WindowsChanged) {
            root.windows = ev.WindowsChanged.windows || []
            _updateActiveWindow()
        } else if (ev.WindowOpenedOrChanged) {
            const w = ev.WindowOpenedOrChanged.window
            if (w) {
                const next = root.windows.filter(item => item.id !== w.id)
                if (w.is_focused) {
                    for (let i = 0; i < next.length; i++) next[i] = Object.assign({}, next[i], { is_focused: false })
                }
                next.push(w)
                root.windows = next
                _updateActiveWindow()
            }
        } else if (ev.WindowClosed) {
            const cid = ev.WindowClosed.id
            root.windows = root.windows.filter(w => w.id !== cid)
            _updateActiveWindow()
        } else if (ev.WindowFocusChanged) {
            const fid = ev.WindowFocusChanged.id
            root.windows = root.windows.map(w => Object.assign({}, w, { is_focused: (w.id === fid) }))
            _updateActiveWindow()
        } else if (ev.OverviewOpenedOrClosed) {
            root.inOverview = !!ev.OverviewOpenedOrClosed.is_open
        }
    }

    Socket {
        id: eventSocket
        path: root.socketPath
        connected: root.socketPath.length > 0

        onConnectionStateChanged: {
            if (connected) {
                write("\"EventStream\"\n")
                flush()
            } else if (root.socketPath.length > 0) {
                reconnectTimer.restart()
            }
        }

        parser: SplitParser {
            onRead: line => {
                if (!line || line.trim().length === 0) return
                try {
                    const obj = JSON.parse(line)
                    root._handleEvent(obj)
                } catch (e) {}
            }
        }
    }

    Socket {
        id: reqSocket
        path: root.socketPath
        connected: root.socketPath.length > 0
    }

    Timer {
        id: reconnectTimer
        interval: 1200
        repeat: false
        onTriggered: {
            eventSocket.connected = false
            Qt.callLater(() => { if (root.socketPath.length > 0) eventSocket.connected = true })
        }
    }
}
