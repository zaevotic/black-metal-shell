import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Slow, subtle, blink-free Night Light spread transition.
// Warmth softly diffuses outward on enable and gently recedes on disable.
// 100% click-through (mask: Region {}) and hidden (visible: false) when idle.
PanelWindow {
    id: nlWin

    required property var modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: activeAnim

    WlrLayershell.namespace: "black-metal-nightlight-fx"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}

    property bool   activeAnim: false
    property int    tempK: 3800
    property real   spread: 0.0         // 0.0 = clear, 1.0 = full screen warm
    property real   veilAlpha: 0.0      // master opacity of the warm tint

    readonly property color tintColor: {
        if (tempK <= 3300) return "#FF7E2E"
        if (tempK <= 3900) return "#FF9B48"
        if (tempK <= 4600) return "#FFB672"
        return "#FFD09C"
    }

    readonly property real targetAlpha: {
        if (tempK <= 3300) return 0.18
        if (tempK <= 3900) return 0.14
        if (tempK <= 4600) return 0.11
        return 0.09
    }

    Connections {
        target: SystemInfoService
        function onNightLightAnimating(animMode, targetTemp) {
            nlWin.tempK = targetTemp
            onSeq.stop()
            offSeq.stop()
            tempSeq.stop()
            nlWin.activeAnim = true

            if (animMode === "on") {
                nlWin.spread = 0.0
                nlWin.veilAlpha = nlWin.targetAlpha
                onSeq.restart()
            } else if (animMode === "off") {
                nlWin.spread = 1.0
                nlWin.veilAlpha = nlWin.targetAlpha
                offSeq.restart()
            } else {
                nlWin.spread = 0.0
                nlWin.veilAlpha = nlWin.targetAlpha * 0.65
                tempSeq.restart()
            }
        }
    }

    // ON: Calm 900ms outward spread across the screen, then quiet handoff to wlsunset (engages at 880ms)
    SequentialAnimation {
        id: onSeq
        NumberAnimation { target: nlWin; property: "spread"; from: 0.0; to: 1.0; duration: 900; easing.type: Easing.InOutCubic }
        NumberAnimation { target: nlWin; property: "veilAlpha"; to: 0.0; duration: 420; easing.type: Easing.OutQuad }
        ScriptAction { script: nlWin.activeAnim = false }
    }

    // OFF: Starts warm as wlsunset releases immediately (zero blink), then calmly recedes back to daylight
    SequentialAnimation {
        id: offSeq
        NumberAnimation { target: nlWin; property: "spread"; from: 1.0; to: 0.0; duration: 850; easing.type: Easing.InOutCubic }
        ScriptAction { script: { nlWin.veilAlpha = 0.0; nlWin.activeAnim = false } }
    }

    // TEMP CHANGE: Slow gentle spread of the new warmth tone
    SequentialAnimation {
        id: tempSeq
        NumberAnimation { target: nlWin; property: "spread"; from: 0.0; to: 1.0; duration: 700; easing.type: Easing.InOutCubic }
        NumberAnimation { target: nlWin; property: "veilAlpha"; to: 0.0; duration: 360; easing.type: Easing.OutQuad }
        ScriptAction { script: nlWin.activeAnim = false }
    }

    Canvas {
        id: spreadCanvas
        anchors.fill: parent
        visible: nlWin.activeAnim

        property real s: nlWin.spread
        property real a: nlWin.veilAlpha
        property color c: nlWin.tintColor

        onSChanged: requestPaint()
        onAChanged: requestPaint()
        onCChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (a <= 0.002 || s <= 0.001 || width <= 0 || height <= 0) return

            const cx = width * 0.5
            const cy = height * 0.5
            const diag = Math.hypot(cx, cy)
            const feather = 260
            // At s = 1.0, inner solid radius exceeds diag so the entire screen is uniformly warm
            const outerR = s * (diag + feather)
            const innerR = Math.max(0, outerR - feather)

            const grad = ctx.createRadialGradient(cx, cy, innerR, cx, cy, Math.max(1, outerR))
            grad.addColorStop(0.0, Qt.rgba(c.r, c.g, c.b, a))
            grad.addColorStop(1.0, "transparent")

            ctx.fillStyle = grad
            ctx.fillRect(0, 0, width, height)
        }
    }
}
