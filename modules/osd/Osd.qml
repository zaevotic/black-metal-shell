import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services

PanelWindow {
    id: osdWin

    required property var modelData
    screen: modelData

    readonly property bool shown: ShellState.osdVisible
    readonly property bool hasBri: BrightnessService.available
    readonly property int earW: 16
    readonly property int bodyW: hasBri ? 376 : 216
    readonly property int bodyH: 36

    anchors {
        bottom: true
        left: true
        right: true
    }

    implicitHeight: bodyH + 6
    color: "transparent"
    visible: shown || notchHost.slideY < bodyH

    WlrLayershell.namespace: "black-metal-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}

    function volIcon() {
        if (AudioService.muted || AudioService.volumePercent === 0) return "\udb81\udd81"
        if (AudioService.volumePercent >= 65) return "\udb81\udd7e"
        if (AudioService.volumePercent >= 25) return "\udb81\udd80"
        return "\udb81\udd7f"
    }

    // Bottom-edge mirror concave notch (rises smoothly out of bottom bezel on vol/bri change)
    Item {
        id: notchHost
        property real slideY: osdWin.shown ? 0 : (osdWin.bodyH + 4)

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: osdWin.bodyW + osdWin.earW * 2
        height: osdWin.bodyH
        opacity: osdWin.shown ? 1.0 : 0.0
        transform: Translate { y: notchHost.slideY }

        Behavior on slideY  { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // Exact bottom-edge mirror of MediaIsland's cubic-Bezier concave notch
        Canvas {
            id: notchCanvas
            anchors.fill: parent

            property color fillCol: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.95)
            property color strokeCol: Theme.border
            property color accentCol: (ShellState.osdKind === "volume" && AudioService.muted) ? Theme.urgent : Theme.accentHi

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onFillColChanged: requestPaint()
            onStrokeColChanged: requestPaint()
            onAccentColChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const w = width
                const h = height
                const e = osdWin.earW
                const r = 12
                const filletY = Math.min(e, Math.max(6, h - r))

                // Filled notch fused flush to bottom screen edge (y = h)
                ctx.beginPath()
                ctx.moveTo(0, h)
                ctx.lineTo(w, h)
                // Smooth concave bottom-right flare curving up from y = h -> right wall
                ctx.bezierCurveTo(w - e * 0.55, h, w - e, h - filletY * 0.45, w - e, h - filletY)
                ctx.lineTo(w - e, r)
                ctx.quadraticCurveTo(w - e, 0, w - e - r, 0)
                ctx.lineTo(e + r, 0)
                ctx.quadraticCurveTo(e, 0, e, r)
                ctx.lineTo(e, h - filletY)
                // Smooth concave bottom-left flare curving down from left wall -> y = h
                ctx.bezierCurveTo(e, h - filletY * 0.45, e * 0.55, h, 0, h)
                ctx.closePath()

                ctx.fillStyle = fillCol
                ctx.fill()

                // Crisp hairline border tracing rising concave curves & top edge
                ctx.beginPath()
                ctx.moveTo(0, h - 0.5)
                ctx.bezierCurveTo(e * 0.55, h - 0.5, e, h - filletY * 0.45, e, h - filletY)
                ctx.lineTo(e, r)
                ctx.quadraticCurveTo(e, 0.5, e + r, 0.5)
                ctx.lineTo(w - e - r, 0.5)
                ctx.quadraticCurveTo(w - e, 0.5, w - e, r)
                ctx.lineTo(w - e, h - filletY)
                ctx.bezierCurveTo(w - e, h - filletY * 0.45, w - e * 0.55, h - 0.5, w, h - 0.5)
                ctx.strokeStyle = strokeCol
                ctx.lineWidth = 1
                ctx.stroke()

                // Centered dusty-rose top hairline crest
                const barW = Math.min(54, (w - e * 2) * 0.22)
                ctx.fillStyle = accentCol
                ctx.fillRect((w - barW) / 2, 0, barW, 2)
            }
        }

        // Shared Volume + Brightness readout inside the notch body
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: osdWin.earW + 16
            anchors.rightMargin: osdWin.earW + 16
            anchors.topMargin: 3
            spacing: 12

            // ---------- VOLUME METER ----------
            RowLayout {
                readonly property bool isActive: ShellState.osdKind === "volume"
                Layout.fillWidth: true
                spacing: 8
                opacity: isActive ? 1.0 : 0.48
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Text {
                    text: osdWin.volIcon()
                    color: AudioService.muted ? Theme.urgent : (parent.isActive ? Theme.accentHi : Theme.fgMuted)
                    font.family: Theme.fontMono
                    font.pixelSize: 15
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 5
                    radius: 3
                    color: Theme.surfaceAlt
                    border.color: Theme.borderSubtle
                    border.width: 1

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 1
                        radius: 2
                        width: Math.max(0, (parent.width - 2) * (AudioService.muted ? 0 : Math.min(1.0, AudioService.volume)))
                        color: AudioService.muted ? Theme.urgent : Theme.accentHi
                        Behavior on width { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }
                    }
                }

                Text {
                    text: AudioService.muted ? "MUTE" : (AudioService.volumePercent + "%")
                    color: AudioService.muted ? Theme.urgent : Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: 30
                }
            }

            // Divider
            Rectangle {
                visible: osdWin.hasBri
                Layout.preferredWidth: 1
                Layout.preferredHeight: 14
                color: Theme.borderSubtle
            }

            // ---------- BRIGHTNESS METER ----------
            RowLayout {
                visible: osdWin.hasBri
                readonly property bool isActive: ShellState.osdKind === "brightness"
                Layout.fillWidth: true
                spacing: 8
                opacity: isActive ? 1.0 : 0.48
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Text {
                    text: "\udb80\udcdf"
                    color: parent.isActive ? Theme.accentHi : Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 15
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 5
                    radius: 3
                    color: Theme.surfaceAlt
                    border.color: Theme.borderSubtle
                    border.width: 1

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 1
                        radius: 2
                        width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(1.0, BrightnessService.level)))
                        color: Theme.accentHi
                        Behavior on width { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }
                    }
                }

                Text {
                    text: BrightnessService.percent + "%"
                    color: Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: 30
                }
            }
        }
    }
}
