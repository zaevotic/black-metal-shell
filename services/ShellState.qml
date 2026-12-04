pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property bool launcherOpen: false
    property string launcherMode: "apps"    // "apps" | "clip" | "run"
    property bool wallpaperOpen: false
    property bool controlCenterOpen: false
    property string controlCenterPane: "main" // "main" | "wifi" | "bluetooth"
    property bool dashboardOpen: false
    property bool settingsOpen: false
    property bool powerMenuOpen: false
    property bool lockScreenOpen: false
    property bool lockPending: false
    property bool lockPreviewOpen: false
    property bool _previewReturnSettings: false
    signal beginLockCapture()
    readonly property bool anyPopupOpen: launcherOpen || wallpaperOpen || controlCenterOpen || dashboardOpen || settingsOpen || powerMenuOpen

    // Live OSD state
    property bool   osdVisible: false
    property string osdKind: "volume"       // "volume" | "brightness"
    property real   osdValue: 0.0           // 0.0 .. 1.0
    property bool   osdMuted: false
    property bool   _osdArmed: false

    Timer {
        id: armTimer
        interval: 1500
        running: true
        repeat: false
        onTriggered: root._osdArmed = true
    }

    Timer {
        id: osdHideTimer
        interval: 1700
        repeat: false
        onTriggered: root.osdVisible = false
    }

    Timer {
        id: lockDelayTimer
        interval: 280
        repeat: false
        onTriggered: root.beginLockCapture()
    }

    function showOsd(kind, value, muted) {
        if (!root._osdArmed || !Config.osdEnabled) return
        root.osdKind = kind
        root.osdValue = Math.max(0.0, Math.min(1.0, value))
        root.osdMuted = !!muted
        root.osdVisible = true
        osdHideTimer.restart()
    }

    function lockScreen() {
        if (lockScreenOpen || lockPending) return
        const hadPopup = anyPopupOpen || lockPreviewOpen
        _previewReturnSettings = false
        lockPreviewOpen = false
        closeAllPopups()
        lockPending = true
        lockDelayTimer.interval = hadPopup ? 280 : 15
        lockDelayTimer.restart()
    }

    function unlockScreen() {
        lockDelayTimer.stop()
        lockPending = false
        lockScreenOpen = false
    }

    function previewLockScreen(returnToSettings) {
        if (lockScreenOpen || lockPending) return
        _previewReturnSettings = !!returnToSettings
        closeAllPopups()
        lockPreviewOpen = true
    }

    function closeLockPreview() {
        const ret = _previewReturnSettings
        _previewReturnSettings = false
        lockPreviewOpen = false
        if (ret) settingsOpen = true
    }

    function closeAllPopups() {
        launcherOpen = false
        wallpaperOpen = false
        controlCenterOpen = false
        dashboardOpen = false
        settingsOpen = false
        powerMenuOpen = false
        lockPreviewOpen = false
    }

    function toggleExclusive(propName) {
        const wasOpen = root[propName]
        closeAllPopups()
        if (propName === "controlCenterOpen") root.controlCenterPane = "main"
        root[propName] = !wasOpen
    }

    function openControlCenter(pane) {
        const target = pane || "main"
        if (root.controlCenterOpen && root.controlCenterPane === target) {
            root.controlCenterOpen = false
            root.controlCenterPane = "main"
            return
        }
        closeAllPopups()
        root.controlCenterPane = target
        root.controlCenterOpen = true
    }
}
