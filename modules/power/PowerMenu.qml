import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services

Scope {
    id: powerScope

    PanelWindow {
        id: powerWin

        readonly property bool open: ShellState.powerMenuOpen
        property real animP: open ? 1.0 : 0.0
        Behavior on animP { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "transparent"
        visible: open || animP > 0.01

        WlrLayershell.namespace: "black-metal-power"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        property int selectedIndex: 0
        property int armedIndex: -1

        readonly property var actions: [
            {
                idx: "01",
                key: "1",
                label: "LOCK",
                desc: "Lock display session",
                icon: "\udb80\udf3e",
                danger: false,
                confirm: false,
                cmd: [
                    "sh", "-c",
                    "if [ -f \"$HOME/.local/share/quickshell-lockscreen/lock.sh\" ]; then exec sh \"$HOME/.local/share/quickshell-lockscreen/lock.sh\"; " +
                    "elif command -v hyprlock >/dev/null 2>&1; then exec hyprlock; " +
                    "elif command -v swaylock >/dev/null 2>&1; then exec swaylock; " +
                    "elif command -v waylock >/dev/null 2>&1; then exec waylock; " +
                    "else loginctl lock-session; notify-send 'black-metal-shell' 'No screen locker installed yet'; fi"
                ]
            },
            {
                idx: "02",
                key: "2",
                label: "SUSPEND",
                desc: "Low-power RAM sleep",
                icon: "\udb82\udd04",
                danger: false,
                confirm: false,
                cmd: ["systemctl", "suspend"]
            },
            {
                idx: "03",
                key: "3",
                label: "LOGOUT",
                desc: "Exit Niri session",
                icon: "\udb80\udf43",
                danger: false,
                confirm: true,
                cmd: ["niri", "msg", "action", "quit", "--skip-confirmation"]
            },
            {
                idx: "04",
                key: "4",
                label: "REBOOT",
                desc: "Restart system",
                icon: "\udb81\udf09",
                danger: false,
                confirm: true,
                cmd: ["systemctl", "reboot"]
            },
            {
                idx: "05",
                key: "5",
                label: "SHUTDOWN",
                desc: "Power off hardware",
                icon: "\udb81\udc25",
                danger: true,
                confirm: true,
                cmd: ["systemctl", "poweroff"]
            }
        ]

        onOpenChanged: {
            if (open) {
                selectedIndex = 0
                armedIndex = -1
                armResetTimer.stop()
                focusTimer.restart()
            } else {
                armedIndex = -1
                armResetTimer.stop()
            }
        }

        onSelectedIndexChanged: {
            if (armedIndex !== selectedIndex) {
                armedIndex = -1
                armResetTimer.stop()
            }
        }

        Timer {
            id: focusTimer
            interval: 16
            repeat: false
            onTriggered: keyCatcher.forceActiveFocus()
        }

        Timer {
            id: armResetTimer
            interval: 4000
            repeat: false
            onTriggered: powerWin.armedIndex = -1
        }

        function triggerIndex(idx) {
            const a = actions[idx]
            if (!a) return
            selectedIndex = idx
            if (a.confirm && armedIndex !== idx) {
                armedIndex = idx
                armResetTimer.restart()
                return
            }
            armedIndex = -1
            armResetTimer.stop()
            ShellState.powerMenuOpen = false
            if (a.label === "LOCK") {
                ShellState.lockScreen()
            } else {
                Quickshell.execDetached(a.cmd)
            }
        }

        // Transparent click-outside catcher
        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.powerMenuOpen = false
        }

        // Full keyboard control
        Item {
            id: keyCatcher
            focus: powerWin.open
            Keys.onEscapePressed: {
                if (powerWin.armedIndex >= 0) {
                    powerWin.armedIndex = -1
                    armResetTimer.stop()
                } else {
                    ShellState.powerMenuOpen = false
                }
            }
            Keys.onLeftPressed: powerWin.selectedIndex = (powerWin.selectedIndex - 1 + powerWin.actions.length) % powerWin.actions.length
            Keys.onRightPressed: powerWin.selectedIndex = (powerWin.selectedIndex + 1) % powerWin.actions.length
            Keys.onReturnPressed: powerWin.triggerIndex(powerWin.selectedIndex)
            Keys.onEnterPressed: powerWin.triggerIndex(powerWin.selectedIndex)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_1 || event.key === Qt.Key_L) { powerWin.selectedIndex = 0; event.accepted = true }
                else if (event.key === Qt.Key_2 || event.key === Qt.Key_S) { powerWin.selectedIndex = 1; event.accepted = true }
                else if (event.key === Qt.Key_3 || event.key === Qt.Key_E) { powerWin.selectedIndex = 2; event.accepted = true }
                else if (event.key === Qt.Key_4 || event.key === Qt.Key_R) { powerWin.selectedIndex = 3; event.accepted = true }
                else if (event.key === Qt.Key_5 || event.key === Qt.Key_P) { powerWin.selectedIndex = 4; event.accepted = true }
            }
        }

        // ==================== CENTERED FLOATING SKEWED OBSIDIAN CARDS ====================
        Column {
            anchors.centerIn: parent
            spacing: 22

            Row {
                id: cardRow
                anchors.horizontalCenter: parent.horizontalCenter
                // Negative spacing matches card slant so diagonal edges sit at a clean 12px parallel gap
                spacing: -26

                Repeater {
                    model: powerWin.actions

                    delegate: Item {
                        id: blade
                        required property var modelData
                        required property int index

                        readonly property bool sel: index === powerWin.selectedIndex
                        readonly property bool armed: index === powerWin.armedIndex
                        readonly property color accent: (armed || modelData.danger) ? Theme.urgent : Theme.accentHi

                        readonly property real skew: 38
                        property real bodyW: sel ? 196 : 128
                        readonly property real cardH: 344

                        // Staggered entrance/exit progress per blade
                        readonly property real stagger: index * 0.07
                        readonly property real localP: Math.max(0.0, Math.min(1.0, (powerWin.animP - stagger) / (1.0 - stagger)))

                        width: bodyW + skew
                        height: cardH
                        z: sel ? 10 : index

                        Behavior on bodyW { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                        opacity: localP
                        scale: bMa.pressed ? 0.96 : (0.92 + 0.08 * localP)
                        transform: [
                            Translate { y: (1.0 - blade.localP) * 34 },
                            Translate {
                                y: blade.sel ? -16 : 0
                                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
                            }
                        ]
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        // Crisp matte-obsidian skewed parallelogram painted via Canvas (zero text distortion!)
                        Canvas {
                            id: bladeCanvas
                            anchors.fill: parent

                            property color fillCol: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, blade.sel ? 0.97 : 0.91)
                            property color borderCol: blade.armed ? Theme.urgent : (blade.sel ? blade.accent : Theme.borderSubtle)
                            property color washCol: blade.sel ? Qt.rgba(blade.accent.r, blade.accent.g, blade.accent.b, 0.16) : Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.03)
                            property real  bWidth: blade.sel ? 1.5 : 1.0

                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onFillColChanged: requestPaint()
                            onBorderColChanged: requestPaint()
                            onWashColChanged: requestPaint()
                            onBWidthChanged: requestPaint()

                            Behavior on borderCol { ColorAnimation { duration: 180 } }

                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                const w = width
                                const h = height
                                const sk = blade.skew
                                const bw = w - sk
                                const r = 9
                                const pad = 1

                                // 4 parallelogram corners: TL(sk,0), TR(w,0), BR(bw,h), BL(0,h)
                                function traceCard() {
                                    ctx.beginPath()
                                    ctx.moveTo(sk + r, pad)
                                    ctx.arcTo(w - pad, pad, bw - pad, h - pad, r)
                                    ctx.arcTo(bw - pad, h - pad, pad, h - pad, r)
                                    ctx.arcTo(pad, h - pad, sk + pad, pad, r)
                                    ctx.arcTo(sk + pad, pad, w - pad, pad, r)
                                    ctx.closePath()
                                }

                                traceCard()
                                ctx.fillStyle = fillCol
                                ctx.fill()

                                // Subtle vertical obsidian + accent wash inside card
                                ctx.save()
                                traceCard()
                                ctx.clip()
                                const grad = ctx.createLinearGradient(sk, 0, 0, h)
                                grad.addColorStop(0.0, washCol)
                                grad.addColorStop(0.55, "transparent")
                                grad.addColorStop(1.0, blade.sel ? Qt.rgba(blade.accent.r, blade.accent.g, blade.accent.b, 0.08) : "transparent")
                                ctx.fillStyle = grad
                                ctx.fillRect(0, 0, w, h)

                                // Top slanted accent crest inside the parallelogram
                                const crestW = blade.sel ? (bw * 0.52) : (bw * 0.28)
                                ctx.fillStyle = blade.sel ? blade.accent : Theme.borderSubtle
                                ctx.fillRect(sk + (bw - crestW) / 2, pad, crestW, 2.5)
                                ctx.restore()

                                // Crisp outline
                                traceCard()
                                ctx.strokeStyle = borderCol
                                ctx.lineWidth = bWidth
                                ctx.stroke()
                            }
                        }

                        // Top index + key pill aligned to top-center of the slanted spine
                        Row {
                            anchors.top: parent.top
                            anchors.topMargin: 18
                            x: blade.skew * 0.90 + (blade.bodyW - width) / 2
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: blade.modelData.idx
                                color: blade.sel ? blade.accent : Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.bold: true
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18
                                height: 18
                                radius: 4
                                color: Theme.surfaceAlt
                                border.color: blade.sel ? blade.accent : Theme.borderSubtle
                                border.width: 1

                                Text {
                                    anchors.centerIn: parent
                                    text: blade.modelData.key
                                    color: blade.sel ? blade.accent : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }

                        // Center upright hero icon inside obsidian reticle (exact geometric center)
                        Item {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -12
                            width: 78
                            height: 78

                            Rectangle {
                                anchors.centerIn: parent
                                width: blade.sel ? 78 : 56
                                height: width
                                radius: width / 2
                                color: "transparent"
                                border.color: blade.accent
                                border.width: 1
                                opacity: blade.sel ? 0.45 : 0.0
                                Behavior on width   { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                                Behavior on opacity { NumberAnimation { duration: 180 } }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: blade.sel ? 62 : 50
                                height: width
                                radius: width / 2
                                color: Theme.surfaceAlt
                                border.color: blade.sel ? blade.accent : Theme.borderSubtle
                                border.width: blade.sel ? 1.5 : 1
                                Behavior on width        { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }
                                Behavior on border.color { ColorAnimation  { duration: 160 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: blade.modelData.icon
                                    color: blade.sel ? blade.accent : Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: blade.sel ? 28 : 22
                                    Behavior on color { ColorAnimation { duration: 160 } }
                                }
                            }
                        }

                        // Bottom upright label + description + arm/confirm pill aligned to lower slant spine
                        Column {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 22
                            x: blade.skew * 0.16 + 10
                            width: blade.bodyW - 20
                            spacing: 6

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: blade.modelData.label
                                color: blade.sel ? Theme.fg : Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: blade.sel ? 14 : 11
                                font.bold: true
                                font.letterSpacing: blade.sel ? 1.6 : 0.8
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: blade.armed ? "CLICK OR ENTER" : blade.modelData.desc
                                color: blade.armed ? Theme.urgent : Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                opacity: blade.sel ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 170 } }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: blade.sel ? Math.min(144, parent.width) : 0
                                height: blade.sel ? 26 : 0
                                radius: 6
                                color: blade.armed
                                    ? Theme.urgent
                                    : Qt.rgba(blade.accent.r, blade.accent.g, blade.accent.b, 0.16)
                                border.color: blade.accent
                                border.width: blade.sel ? 1 : 0
                                opacity: blade.sel ? 1.0 : 0.0
                                clip: true

                                Behavior on width   { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                Behavior on height  { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                                Behavior on color   { ColorAnimation  { duration: 150 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: blade.armed ? "CONFIRM" : (blade.modelData.confirm ? "ARM" : "EXECUTE")
                                    color: blade.armed ? Theme.bg : Theme.fg
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }
                            }
                        }

                        // Clean parallelogram-accurate hit zone (no overlap stealing between adjacent blades)
                        MouseArea {
                            id: bMa
                            x: blade.skew * 0.42
                            y: 0
                            width: blade.bodyW - 4
                            height: parent.height
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: powerWin.selectedIndex = blade.index
                            onClicked: powerWin.triggerIndex(blade.index)
                        }
                    }
                }
            }

            // Minimal floating HUD keybind pill centered below the 5 skewed cards
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: hintTxt.implicitWidth + 28
                height: 28
                radius: 8
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.92)
                border.color: Theme.borderSubtle
                border.width: 1
                opacity: powerWin.animP
                transform: Translate { y: (1.0 - powerWin.animP) * 14 }

                Text {
                    id: hintTxt
                    anchors.centerIn: parent
                    text: powerWin.armedIndex >= 0
                        ? "ARMED  ·  CLICK OR PRESS ENTER TO CONFIRM  ·  ESC CANCEL"
                        : "←→ OR 1–5 SELECT  ·  L / S / E / R / P  ·  ↵ RUN  ·  ESC CLOSE"
                    color: powerWin.armedIndex >= 0 ? Theme.urgent : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: powerWin.armedIndex >= 0
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
            }
        }
    }
}
