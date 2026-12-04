import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.components

PanelWindow {
    id: notchWin

    required property var modelData
    screen: modelData

    readonly property string outputName: modelData ? (modelData.name || "") : ""
    readonly property bool expanded: ShellState.dashboardOpen
    readonly property bool hasMedia: MediaService.hasPlayer && MediaService.title.length > 0
    property bool notchReady: false
    readonly property bool hiddenByFullscreen: !notchReady || (!expanded && NiriService.isFullscreenOnOutput(outputName))

    Timer {
        id: notchEnterTimer
        interval: 180
        running: true
        repeat: false
        onTriggered: notchWin.notchReady = true
    }

    property int activeTab: 0    // 0 = Overview, 1 = Media, 2 = Performance
    property int monthOffset: 0

    onExpandedChanged: {
        if (!expanded) monthOffset = 0
    }

    function switchTab(idx) {
        if (idx === activeTab) return
        tabSlideAnim.fromX = idx > activeTab ? 22 : -22
        activeTab = idx
        tabSlideAnim.restart()
    }

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: (expanded || notchHost.height > 32) ? (screen ? screen.height : 1080) : 30
    color: "transparent"
    visible: Config.showMediaInBar || expanded

    WlrLayershell.namespace: "black-metal-notch"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: expanded ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusiveZone: Config.showMediaInBar ? 28 : 0

    mask: Region {
        x: notchWin.expanded ? 0 : notchHost.x
        y: 0
        width: notchWin.hiddenByFullscreen ? 0 : (notchWin.expanded ? notchWin.width : notchHost.width)
        height: notchWin.hiddenByFullscreen ? 0 : (notchWin.expanded ? notchWin.height : notchHost.height)
    }

    Timer {
        interval: 1000
        running: notchWin.expanded && MediaService.isPlaying
        repeat: true
        triggeredOnStart: true
        onTriggered: MediaService.refreshPosition()
    }

    Shortcut { enabled: notchWin.expanded; sequence: "Escape"; onActivated: ShellState.dashboardOpen = false }
    Shortcut { enabled: notchWin.expanded; sequence: "1";      onActivated: notchWin.switchTab(0) }
    Shortcut { enabled: notchWin.expanded; sequence: "2";      onActivated: notchWin.switchTab(1) }
    Shortcut { enabled: notchWin.expanded; sequence: "3";      onActivated: notchWin.switchTab(2) }
    Shortcut { enabled: notchWin.expanded; sequence: "Tab";    onActivated: notchWin.switchTab((notchWin.activeTab + 1) % 3) }

    // Transparent outside-click catcher when expanded
    MouseArea {
        visible: notchWin.expanded
        anchors.fill: parent
        onClicked: ShellState.dashboardOpen = false
    }

    // Reusable sleek vinyl fallback cover (matches mockup when no album art is loaded)
    component VinylFallback: Rectangle {
        id: vf
        color: Qt.rgba(Theme.accentSoft.r * 0.42 + 0.08, Theme.accentSoft.g * 0.30 + 0.06, Theme.accentSoft.b * 0.55 + 0.14, 1.0)
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.78
            height: width
            radius: width / 2
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.45)
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.36
            height: width
            radius: width / 2
            color: Theme.surfaceAlt
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.max(6, parent.width * 0.09)
            height: width
            radius: width / 2
            color: Theme.bg
        }
    }

    // Reusable compact Quick Toggle Pill for Overview 2x2 grid
    component QuickChip: Rectangle {
        id: qc
        property string icon: ""
        property string label: ""
        property bool   active: false
        signal clicked()

        width: 91
        height: 36
        radius: 9
        color: active ? Theme.accentBg : (qcMa.containsMouse ? Theme.surfaceHover : Theme.bg)
        border.color: active ? Theme.accentHi : (qcMa.containsMouse ? Theme.border : Theme.borderSubtle)
        border.width: 1
        scale: qcMa.pressed ? 0.94 : (qcMa.containsMouse ? 1.03 : 1.0)

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }

        Row {
            anchors.centerIn: parent
            spacing: 6
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qc.icon
                color: qc.active ? Theme.accentHi : Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 13
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qc.label
                color: qc.active ? Theme.fg : Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: qc.active
                font.letterSpacing: 0.6
                Behavior on color { ColorAnimation { duration: 120 } }
            }
        }

        MouseArea {
            id: qcMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: qc.clicked()
        }
    }

    // Reusable dual-ring circular obsidian arc gauge for Performance tab
    component ArcGauge: Item {
        id: gauge
        property real   primaryFrac: 0.0
        property real   secondaryFrac: 0.0
        property string primaryText: "--"
        property string primaryLabel: ""
        property string secondaryText: ""
        property string secondaryLabel: ""
        property string footerTag: ""
        property bool   hotAlert: false

        property real animPrim: Math.max(0, Math.min(1, primaryFrac))
        property real animSec:  Math.max(0, Math.min(1, secondaryFrac))
        Behavior on animPrim { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on animSec  { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

        Canvas {
            id: gaugeCanvas
            anchors.fill: parent
            property real pVal: gauge.animPrim
            property real sVal: gauge.animSec
            property color pCol: gauge.hotAlert ? Theme.urgent : Theme.accentHi
            property color sCol: Theme.fgMuted
            property color trkCol: Theme.borderSubtle

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPValChanged: requestPaint()
            onSValChanged: requestPaint()
            onPColChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const rOuter = Math.min(cx, cy) - 10
                const startA = Math.PI * 0.72
                const sweep = Math.PI * 1.56

                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.arc(cx, cy, rOuter, startA, startA + sweep)
                ctx.strokeStyle = Qt.rgba(trkCol.r, trkCol.g, trkCol.b, 0.55)
                ctx.lineWidth = 8
                ctx.stroke()

                if (pVal > 0.005) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, rOuter, startA, startA + sweep * pVal)
                    ctx.strokeStyle = pCol
                    ctx.lineWidth = 8
                    ctx.stroke()
                }

                const rInner = rOuter - 13
                ctx.beginPath()
                ctx.arc(cx, cy, rInner, startA, startA + sweep)
                ctx.strokeStyle = Qt.rgba(trkCol.r, trkCol.g, trkCol.b, 0.25)
                ctx.lineWidth = 3
                ctx.stroke()

                if (sVal > 0.005) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, rInner, startA, startA + sweep * sVal)
                    ctx.strokeStyle = Qt.rgba(sCol.r, sCol.g, sCol.b, 0.75)
                    ctx.lineWidth = 3
                    ctx.stroke()
                }
            }
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -4
            spacing: 2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: gauge.primaryText
                color: gauge.hotAlert ? Theme.urgent : Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: gauge.width >= 210 ? 30 : 24
                font.bold: true
                Behavior on color { ColorAnimation { duration: 180 } }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: gauge.primaryLabel
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.letterSpacing: 0.8
            }

            Row {
                visible: gauge.secondaryText.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 4
                spacing: 4
                Text { text: gauge.secondaryText; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                Text { text: gauge.secondaryLabel; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
            }
        }

        Rectangle {
            visible: gauge.footerTag.length > 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            width: tagTxt.implicitWidth + 16
            height: 20
            radius: 6
            color: Theme.surfaceAlt
            border.color: Theme.borderSubtle
            border.width: 1
            Text {
                id: tagTxt
                anchors.centerIn: parent
                text: gauge.footerTag
                color: Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 0.6
            }
        }
    }

    // ==================== UNIFIED TOP-EDGE CONCAVE NOTCH ====================
    readonly property int earW: expanded ? 20 : 14
    readonly property int collapsedW: hasMedia
        ? Math.min(340, Math.max(220, compactMediaRow.implicitWidth + 28))
        : Math.max(176, compactIdleRow.implicitWidth + 28)
    readonly property int bodyW: expanded ? 856 : collapsedW
    readonly property int bodyH: expanded ? 454 : 28

    Item {
        id: notchHost
        anchors.horizontalCenter: parent.horizontalCenter
        y: notchWin.hiddenByFullscreen ? -36 : 0
        width: notchWin.bodyW + notchWin.earW * 2
        height: notchWin.bodyH
        opacity: notchWin.hiddenByFullscreen ? 0.0 : 1.0

        Behavior on y       { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        Behavior on width   { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on height  { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

        // Seamless obsidian notch with smooth cubic-Bezier concave curves fused to y = 0
        Canvas {
            id: notchCanvas
            anchors.fill: parent

            property color fillCol: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, notchWin.expanded ? 0.96 : 0.93)
            property color strokeCol: notchWin.expanded ? Theme.border : (trayMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle)
            property color accentCol: (notchWin.expanded || MediaService.isPlaying) ? Theme.accentHi : Theme.borderSubtle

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
                const e = notchWin.earW
                const r = Math.min(notchWin.expanded ? 14 : 11, Math.max(4, h - e))
                const filletY = Math.min(e, Math.max(6, h - r))

                ctx.beginPath()
                ctx.moveTo(0, 0)
                ctx.lineTo(w, 0)
                ctx.bezierCurveTo(w - e * 0.55, 0, w - e, filletY * 0.45, w - e, filletY)
                ctx.lineTo(w - e, h - r)
                ctx.quadraticCurveTo(w - e, h, w - e - r, h)
                ctx.lineTo(e + r, h)
                ctx.quadraticCurveTo(e, h, e, h - r)
                ctx.lineTo(e, filletY)
                ctx.bezierCurveTo(e, filletY * 0.45, e * 0.55, 0, 0, 0)
                ctx.closePath()

                ctx.fillStyle = fillCol
                ctx.fill()

                ctx.beginPath()
                ctx.moveTo(0, 0.5)
                ctx.bezierCurveTo(e * 0.55, 0.5, e, filletY * 0.45, e, filletY)
                ctx.lineTo(e, h - r)
                ctx.quadraticCurveTo(e, h - 0.5, e + r, h - 0.5)
                ctx.lineTo(w - e - r, h - 0.5)
                ctx.quadraticCurveTo(w - e, h - 0.5, w - e, h - r)
                ctx.lineTo(w - e, filletY)
                ctx.bezierCurveTo(w - e, filletY * 0.45, w - e * 0.55, 0.5, w, 0.5)
                ctx.strokeStyle = strokeCol
                ctx.lineWidth = 1
                ctx.stroke()

                const barW = Math.min(notchWin.expanded ? 96 : 36, (w - e * 2) * 0.24)
                ctx.fillStyle = accentCol
                ctx.fillRect((w - barW) / 2, h - 2, barW, 2)
            }
        }

        // Clipped content area inside the notch body
        Item {
            id: bodyStage
            x: notchWin.earW
            y: 0
            width: parent.width - notchWin.earW * 2
            height: parent.height
            clip: true

            MouseArea {
                id: trayMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: notchWin.expanded ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                    if (!notchWin.expanded) ShellState.toggleExclusive("dashboardOpen")
                }
                onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
            }

            // =================================================================
            // 1A. COLLAPSED NOTCH — MEDIA PLAYING (28px tall, lowkey)
            // =================================================================
            RowLayout {
                id: compactMediaRow
                visible: !notchWin.expanded && notchWin.hasMedia
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                spacing: 8

                Item {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    scale: trayMa.containsMouse ? 1.08 : 1.0
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                    ClippingRectangle {
                        id: miniDisc
                        anchors.fill: parent
                        radius: 10
                        color: Theme.surfaceAlt
                        antialiasing: true

                        RotationAnimation on rotation {
                            from: 0
                            to: 360
                            duration: 18000
                            loops: Animation.Infinite
                            running: notchWin.hasMedia && !notchWin.expanded && !notchWin.hiddenByFullscreen
                            paused: !MediaService.isPlaying
                        }

                        Image {
                            anchors.fill: parent
                            source: MediaService.artUrl || ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            mipmap: true
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !MediaService.artUrl
                            text: "\udb81\udf5a"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: "transparent"
                        border.color: MediaService.isPlaying ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1
                        antialiasing: true
                    }
                }

                Row {
                    visible: MediaService.isPlaying
                    Layout.alignment: Qt.AlignVCenter
                    height: 12
                    spacing: 2
                    Repeater {
                        model: [
                            { lo: 3, hi: 9, dur: 450 },
                            { lo: 5, hi: 11, dur: 330 },
                            { lo: 3, hi: 8, dur: 510 }
                        ]
                        delegate: Rectangle {
                            id: miniEq
                            required property var modelData
                            width: 1.8
                            height: modelData.hi
                            radius: 1
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.accentHi

                            SequentialAnimation on height {
                                running: MediaService.isPlaying && !notchWin.expanded
                                loops: Animation.Infinite
                                NumberAnimation { from: miniEq.modelData.lo; to: miniEq.modelData.hi; duration: miniEq.modelData.dur; easing.type: Easing.InOutSine }
                                NumberAnimation { from: miniEq.modelData.hi; to: miniEq.modelData.lo; duration: miniEq.modelData.dur; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }

                Text {
                    Layout.maximumWidth: 160
                    text: MediaService.title
                    color: trayMa.containsMouse ? Theme.fg : Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: MediaService.isPlaying
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 11; color: Theme.borderSubtle }

                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Rectangle {
                        width: 18; height: 18; radius: 5
                        color: cPrevMa.containsMouse ? Theme.surfaceHover : "transparent"
                        scale: cPrevMa.pressed ? 0.85 : (cPrevMa.containsMouse ? 1.12 : 1.0)
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                        Text { anchors.centerIn: parent; text: "\udb81\udcae"; color: cPrevMa.containsMouse ? Theme.fg : Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                        MouseArea { id: cPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.previous() }
                    }

                    Rectangle {
                        width: 19; height: 19; radius: 5
                        color: cPpMa.containsMouse ? Theme.accentBg : "transparent"
                        scale: cPpMa.pressed ? 0.85 : (cPpMa.containsMouse ? 1.14 : 1.0)
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                        Text { anchors.centerIn: parent; text: MediaService.isPlaying ? "\udb80\udfe4" : "\udb81\udc0a"; color: cPpMa.containsMouse || MediaService.isPlaying ? Theme.accentHi : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 11 }
                        MouseArea { id: cPpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.togglePlaying() }
                    }

                    Rectangle {
                        width: 18; height: 18; radius: 5
                        color: cNextMa.containsMouse ? Theme.surfaceHover : "transparent"
                        scale: cNextMa.pressed ? 0.85 : (cNextMa.containsMouse ? 1.12 : 1.0)
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                        Text { anchors.centerIn: parent; text: "\udb81\udcad"; color: cNextMa.containsMouse ? Theme.fg : Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                        MouseArea { id: cNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.next() }
                    }
                }
            }

            // =================================================================
            // 1B. COLLAPSED NOTCH — IDLE / NO MEDIA (28px tall)
            // =================================================================
            RowLayout {
                id: compactIdleRow
                visible: !notchWin.expanded && !notchWin.hasMedia
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 5; Layout.preferredHeight: 5; radius: 3
                    color: Theme.accentHi
                    SequentialAnimation on opacity {
                        running: !notchWin.expanded && !notchWin.hasMedia && !notchWin.hiddenByFullscreen
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.30; duration: 1200; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.30; to: 1.0; duration: 1200; easing.type: Easing.InOutSine }
                    }
                }

                Text { text: SystemInfoService.timeStr; color: trayMa.containsMouse ? Theme.fg : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                Text { text: "·"; color: Theme.border; font.family: Theme.fontMono; font.pixelSize: 11 }
                Text {
                    text: WeatherService.ready ? (WeatherService.icon + " " + WeatherService.tempDisplay) : SystemInfoService.dateStr
                    color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 11
                }
                Text { text: "\udb80\udd40"; color: trayMa.containsMouse ? Theme.accentHi : Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10; opacity: trayMa.containsMouse ? 1.0 : 0.5 }
            }

            // =================================================================
            // 2. DESCENDED 3-TAB OBSIDIAN COMMAND DOCK (Fixed 856 x 454 inner stage
            //    so layouts NEVER reflow or scramble during the notch morph animation)
            // =================================================================
            Item {
                id: expandedDock
                anchors.horizontalCenter: parent.horizontalCenter
                y: notchWin.expanded ? 0 : -14
                width: 856
                height: 454
                opacity: notchWin.expanded ? 1.0 : 0.0
                visible: opacity > 0.02

                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on y       { NumberAnimation { duration: 230; easing.type: Easing.OutCubic } }

                // ==================== TOP HEADER WITH CENTERED PILL TAB TRACK ====================
                Item {
                    id: dockHeader
                    x: 18
                    y: 14
                    width: 820
                    height: 38

                    // Left: Live Hostname badge
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        height: 20
                        spacing: 8

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6; height: 6; radius: 3
                            color: Theme.accentHi
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: SystemInfoService.hostname.toUpperCase()
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            font.bold: true
                            font.letterSpacing: 1.4
                        }
                    }

                    // Dead-center: Recessed pill track holding OVERVIEW [1] | MEDIA [2] | PERFORMANCE [3]
                    Rectangle {
                        anchors.centerIn: parent
                        width: tabTrackRow.implicitWidth + 10
                        height: 38
                        radius: 12
                        color: Theme.surfaceAlt
                        border.color: Theme.borderSubtle
                        border.width: 1

                        Row {
                            id: tabTrackRow
                            anchors.centerIn: parent
                            spacing: 4

                            Repeater {
                                model: [
                                    { idx: 0, icon: "\udb81\udd70", label: "OVERVIEW",    key: "1" },
                                    { idx: 1, icon: "\udb81\udf5a", label: "MEDIA",       key: "2" },
                                    { idx: 2, icon: "\udb81\udcc5", label: "PERFORMANCE", key: "3" }
                                ]
                                delegate: Rectangle {
                                    id: tTab
                                    required property var modelData
                                    readonly property bool act: notchWin.activeTab === modelData.idx

                                    width: ttRow.implicitWidth + 24
                                    height: 30
                                    radius: 9
                                    color: act ? Theme.accentBg : (ttMa.containsMouse ? Theme.surfaceHover : "transparent")
                                    border.color: act ? Theme.accentHi : "transparent"
                                    border.width: 1
                                    scale: ttMa.pressed ? 0.95 : 1.0

                                    Behavior on color        { ColorAnimation  { duration: 140 } }
                                    Behavior on border.color { ColorAnimation  { duration: 140 } }
                                    Behavior on scale        { NumberAnimation { duration: 100 } }

                                    Row {
                                        id: ttRow
                                        anchors.centerIn: parent
                                        height: 18
                                        spacing: 7

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: tTab.modelData.icon
                                            color: tTab.act ? Theme.accentHi : (ttMa.containsMouse ? Theme.fg : Theme.fgDim)
                                            font.family: Theme.fontMono
                                            font.pixelSize: 13
                                            Behavior on color { ColorAnimation { duration: 130 } }
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: tTab.modelData.label
                                            color: tTab.act ? Theme.accentHi : (ttMa.containsMouse ? Theme.fgMuted : Theme.fgDim)
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            font.bold: tTab.act
                                            font.letterSpacing: 0.8
                                            Behavior on color { ColorAnimation { duration: 130 } }
                                        }

                                        // Boxed shortcut key pill [1] / [2] / [3]
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 16; height: 16; radius: 4
                                            color: tTab.act ? Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.16) : Theme.bg
                                            border.color: tTab.act ? Theme.accentSoft : Theme.borderSubtle
                                            border.width: 1
                                            Text {
                                                anchors.centerIn: parent
                                                text: tTab.modelData.key
                                                color: tTab.act ? Theme.accentHi : Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 9
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: ttMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: notchWin.switchTab(tTab.modelData.idx)
                                    }
                                }
                            }
                        }
                    }

                    // Right: Uptime + Settings tune icon + Collapse icon
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 30
                        spacing: 7

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: SystemStatsService.uptimeStr.length > 0
                            text: {
                                const u = SystemStatsService.uptimeStr
                                    .replace(/hours?/, "h").replace(/minutes?/, "m").replace(/days?/, "d")
                                    .replace(/,\s*/g, " ").replace(/\s+/g, " ")
                                return "up " + u
                            }
                            color: Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            width: 96
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30; height: 30; radius: 9
                            color: hSetMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                            border.color: hSetMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                            border.width: 1
                            scale: hSetMa.pressed ? 0.90 : (hSetMa.containsMouse ? 1.07 : 1.0)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                            Text { anchors.centerIn: parent; text: "\udb81\ude2e"; color: hSetMa.containsMouse ? Theme.accentHi : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 14 }
                            MouseArea {
                                id: hSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: ShellState.toggleExclusive("settingsOpen")
                            }
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30; height: 30; radius: 9
                            color: colMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                            border.color: colMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                            border.width: 1
                            scale: colMa.pressed ? 0.90 : (colMa.containsMouse ? 1.07 : 1.0)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                            Text { anchors.centerIn: parent; text: "\udb80\udd43"; color: colMa.containsMouse ? Theme.accentHi : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 13 }
                            MouseArea { id: colMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ShellState.dashboardOpen = false }
                        }
                    }
                }

                // ==================== ANIMATED 3-TAB CONTENT STAGE (820 x 376) ====================
                Item {
                    id: tabStage
                    x: 18
                    y: 64
                    width: 820
                    height: 376
                    clip: true

                    property real slideX: 0
                    transform: Translate { x: tabStage.slideX }

                    ParallelAnimation {
                        id: tabSlideAnim
                        property real fromX: 22
                        NumberAnimation { target: tabStage; property: "slideX";  from: tabSlideAnim.fromX; to: 0;   duration: 210; easing.type: Easing.OutCubic }
                        NumberAnimation { target: tabStage; property: "opacity"; from: 0.25;               to: 1.0; duration: 170; easing.type: Easing.OutCubic }
                    }

                    // =========================================================
                    // TAB 0: OVERVIEW (EXACT FIXED-GRID GEOMETRY: 218 + 340 + 238 = 820)
                    // =========================================================
                    Item {
                        visible: notchWin.activeTab === 0
                        anchors.fill: parent

                        // ---------- COL 1: WEATHER (140px) + QUICK 2x2 (180px) ----------
                        Item {
                            x: 0
                            y: 0
                            width: 218
                            height: 330

                            // Weather Card
                            Rectangle {
                                x: 0; y: 0
                                width: 218; height: 140
                                radius: 12
                                color: wMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                border.color: wMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                                border.width: 1
                                scale: wMa.pressed ? 0.97 : 1.0
                                Behavior on color { ColorAnimation { duration: 130 } }
                                Behavior on border.color { ColorAnimation { duration: 130 } }
                                Behavior on scale { NumberAnimation { duration: 100 } }

                                Item {
                                    anchors.fill: parent
                                    anchors.margins: 14

                                    Text {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        text: "WEATHER"
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        font.letterSpacing: 1.0
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        width: 104
                                        horizontalAlignment: Text.AlignRight
                                        text: WeatherService.location ? WeatherService.location.toUpperCase() : "LOCAL"
                                        color: Theme.accentHi
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        y: 22
                                        text: WeatherService.tempDisplay
                                        color: Theme.fg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 28
                                        font.bold: true
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        y: 62
                                        text: WeatherService.condition || (WeatherService.ready ? "Clear" : "Syncing...")
                                        color: Theme.fgMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.bottom: parent.bottom
                                        text: "FEELS " + WeatherService.feelsLikeDisplay
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        text: "HUM " + WeatherService.humidity + "%"
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                    }
                                }

                                MouseArea {
                                    id: wMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: WeatherService.refresh()
                                }
                            }

                            // QUICK 2x2 Toggles Card
                            Rectangle {
                                x: 0; y: 150
                                width: 218; height: 180
                                radius: 12
                                color: Theme.surfaceAlt
                                border.color: Theme.borderSubtle
                                border.width: 1

                                Text {
                                    x: 14; y: 14
                                    text: "QUICK"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.letterSpacing: 1.1
                                }

                                Grid {
                                    x: 14; y: 38
                                    columns: 2
                                    rowSpacing: 10
                                    columnSpacing: 8

                                    QuickChip {
                                        width: 91; height: 38
                                        icon: SystemInfoService.wifiEnabled ? "\udb82\udd28" : "\udb82\udd2d"
                                        label: "WI-FI"
                                        active: SystemInfoService.wifiEnabled
                                        onClicked: SystemInfoService.toggleWifi()
                                    }

                                    QuickChip {
                                        width: 91; height: 38
                                        icon: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
                                        label: "BT"
                                        active: SystemInfoService.btEnabled
                                        onClicked: SystemInfoService.toggleBluetooth()
                                    }

                                    QuickChip {
                                        width: 91; height: 38
                                        icon: Config.dndEnabled ? "\udb80\udc9b" : "\udb80\udc9a"
                                        label: "DND"
                                        active: Config.dndEnabled
                                        onClicked: { Config.dndEnabled = !Config.dndEnabled; Config.save() }
                                    }

                                    QuickChip {
                                        width: 91; height: 38
                                        icon: "\udb81\udd94"
                                        label: "NIGHT"
                                        active: SystemInfoService.nightLightEnabled
                                        onClicked: SystemInfoService.toggleNightLight()
                                    }
                                }
                            }
                        }

                        // ---------- COL 2: BIG CLOCK (92px) + SPACIOUS CALENDAR (228px) ----------
                        Item {
                            x: 230
                            y: 0
                            width: 340
                            height: 330

                            // Clock Card
                            Rectangle {
                                x: 0; y: 0
                                width: 340; height: 92
                                radius: 12
                                color: Theme.surfaceAlt
                                border.color: Theme.borderSubtle
                                border.width: 1

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: SystemInfoService.timeFullStr
                                        color: Theme.fg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 34
                                        font.bold: true
                                        font.letterSpacing: 1.4
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: SystemInfoService.dateFullStr
                                        color: Theme.accentHi
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        font.letterSpacing: 1.1
                                    }
                                }
                            }

                            // Calendar Card
                            Rectangle {
                                id: calCard
                                x: 0; y: 102
                                width: 340; height: 228
                                radius: 12
                                color: Theme.surfaceAlt
                                border.color: Theme.borderSubtle
                                border.width: 1
                                clip: true

                                readonly property var viewDate: new Date(
                                    SystemInfoService.now.getFullYear(),
                                    SystemInfoService.now.getMonth() + notchWin.monthOffset,
                                    1
                                )
                                readonly property int year: viewDate.getFullYear()
                                readonly property int month: viewDate.getMonth()
                                readonly property bool isCurrentMonth: year === SystemInfoService.now.getFullYear() && month === SystemInfoService.now.getMonth()
                                readonly property int today: SystemInfoService.now.getDate()
                                readonly property int firstDow: new Date(year, month, 1).getDay()
                                readonly property int daysInMonth: new Date(year, month + 1, 0).getDate()
                                readonly property int numRows: Math.ceil((firstDow + daysInMonth) / 7)
                                readonly property int cellH: numRows >= 6 ? 24 : 28

                                // Month Navigation Header
                                Item {
                                    x: 14; y: 12
                                    width: 312; height: 20

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 22; height: 20; radius: 5
                                        color: prevM.containsMouse ? Theme.surfaceHover : "transparent"
                                        scale: prevM.pressed ? 0.85 : (prevM.containsMouse ? 1.12 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 110 } }
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                        Text { anchors.centerIn: parent; text: "‹"; color: prevM.containsMouse ? Theme.accentHi : Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 14 }
                                        MouseArea {
                                            id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { calSlideAnim.fromVal = -14; notchWin.monthOffset -= 1; calSlideAnim.restart() }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: Qt.formatDate(calCard.viewDate, "MMMM yyyy").toUpperCase()
                                        color: notchWin.monthOffset === 0 ? Theme.fg : Theme.accentHi
                                        font.family: Theme.fontMono
                                        font.pixelSize: 11
                                        font.bold: true
                                        font.letterSpacing: 1.2
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { calSlideAnim.fromVal = 0; notchWin.monthOffset = 0; calSlideAnim.restart() } }
                                    }

                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 22; height: 20; radius: 5
                                        color: nextM.containsMouse ? Theme.surfaceHover : "transparent"
                                        scale: nextM.pressed ? 0.85 : (nextM.containsMouse ? 1.12 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 110 } }
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                        Text { anchors.centerIn: parent; text: "›"; color: nextM.containsMouse ? Theme.accentHi : Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 14 }
                                        MouseArea {
                                            id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { calSlideAnim.fromVal = 14; notchWin.monthOffset += 1; calSlideAnim.restart() }
                                        }
                                    }
                                }

                                // Calendar Body (Weekday Row + Dynamic 5/6-Row Day Grid)
                                Item {
                                    id: calBody
                                    x: 14; y: 40
                                    width: 312; height: 176

                                    property real slideX: 0
                                    transform: Translate { x: calBody.slideX }

                                    ParallelAnimation {
                                        id: calSlideAnim
                                        property real fromVal: 14
                                        NumberAnimation { target: calBody; property: "slideX";  from: calSlideAnim.fromVal; to: 0;   duration: 180; easing.type: Easing.OutCubic }
                                        NumberAnimation { target: calBody; property: "opacity"; from: 0.35;                 to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                                    }

                                    // 7 Weekday Headers (7 * 41 + 6 * 4 = 311px)
                                    Row {
                                        x: 0; y: 0
                                        spacing: 4
                                        Repeater {
                                            model: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
                                            delegate: Text {
                                                required property string modelData
                                                width: 41
                                                height: 16
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                text: modelData
                                                color: Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 9
                                                font.bold: true
                                            }
                                        }
                                    }

                                    // Exact 7-Column Day Grid
                                    Grid {
                                        x: 0; y: 20
                                        columns: 7
                                        columnSpacing: 4
                                        rowSpacing: 2

                                        Repeater {
                                            model: calCard.numRows * 7
                                            delegate: Rectangle {
                                                id: dayCell
                                                required property int index
                                                readonly property int dayNum: index - calCard.firstDow + 1
                                                readonly property bool valid: dayNum >= 1 && dayNum <= calCard.daysInMonth
                                                readonly property bool isToday: calCard.isCurrentMonth && valid && dayNum === calCard.today

                                                width: 41
                                                height: calCard.cellH
                                                radius: 7
                                                color: isToday ? Theme.accentBg : "transparent"
                                                border.color: isToday ? Theme.accentHi : "transparent"
                                                border.width: 1

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: dayCell.valid ? String(dayCell.dayNum) : ""
                                                    color: dayCell.isToday ? Theme.accentHi : Theme.fgMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    font.bold: dayCell.isToday
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ---------- COL 3: DEDICATED FULL-HEIGHT MEDIA CARD (238 x 330) ----------
                        Rectangle {
                            x: 582
                            y: 0
                            width: 238
                            height: 330
                            radius: 12
                            color: Theme.surfaceAlt
                            border.color: MediaService.isPlaying ? Theme.accentSoft : Theme.borderSubtle
                            border.width: 1
                            clip: true

                            Item {
                                visible: notchWin.hasMedia
                                anchors.fill: parent
                                anchors.margins: 14

                                // Top status + player source
                                Text {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    text: MediaService.isPlaying ? "PLAYING" : "PAUSED"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.letterSpacing: 1.0
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    text: (MediaService.identity || "MEDIA").toUpperCase().slice(0, 12)
                                    color: Theme.accentHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: notchWin.switchTab(1)
                                    }
                                }

                                // Centered 106x106 rounded album art (click jumps to full Media tab)
                                ClippingRectangle {
                                    id: ovArtBox
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 24
                                    width: 106
                                    height: 106
                                    radius: 14
                                    color: Theme.bg
                                    antialiasing: true

                                    property string trackKey: MediaService.title + "|" + MediaService.artUrl
                                    onTrackKeyChanged: if (notchWin.expanded) ovPopAnim.restart()

                                    ParallelAnimation {
                                        id: ovPopAnim
                                        NumberAnimation { target: ovArtBox; property: "scale";   from: 0.92; to: 1.0; duration: 190; easing.type: Easing.OutBack }
                                        NumberAnimation { target: ovArtBox; property: "opacity"; from: 0.50; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                                    }

                                    VinylFallback { anchors.fill: parent; visible: ovArtImg.status !== Image.Ready }

                                    Image {
                                        id: ovArtImg
                                        anchors.fill: parent
                                        source: MediaService.artUrl || ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                        mipmap: true
                                        visible: status === Image.Ready
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: notchWin.switchTab(1)
                                    }
                                }

                                // 2-line wrapped centered Title + Artist
                                Column {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    y: 142
                                    spacing: 3

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: MediaService.title
                                        color: Theme.fg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                        font.bold: true
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        visible: MediaService.artist.length > 0
                                        text: MediaService.artist
                                        color: Theme.accentHi
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                // Seek bar + timestamps
                                Item {
                                    visible: MediaService.length > 0
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    y: 210
                                    height: 30

                                    Item {
                                        id: ovSeek
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        y: 0
                                        height: 12
                                        readonly property real frac: MediaService.length > 0
                                            ? Math.max(0, Math.min(1, MediaService.position / MediaService.length))
                                            : 0

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width
                                            height: ovSeekMa.containsMouse ? 5 : 4
                                            radius: 2
                                            color: Theme.borderSubtle
                                            Rectangle {
                                                width: ovSeek.frac * parent.width
                                                height: parent.height
                                                radius: 2
                                                color: Theme.accentHi
                                            }
                                        }
                                        MouseArea {
                                            id: ovSeekMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: MediaService.canSeek
                                            cursorShape: MediaService.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            function doSeek(mx) { MediaService.seekTo(Math.max(0, Math.min(1, mx / width)) * MediaService.length) }
                                            onClicked: mouse => doSeek(mouse.x)
                                            onPositionChanged: mouse => { if (pressed) doSeek(mouse.x) }
                                        }
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.bottom: parent.bottom
                                        text: MediaService.formatTime(MediaService.position)
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        text: MediaService.formatTime(MediaService.length)
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                    }
                                }

                                // Crisp centered Prev / Play-Pause / Next pinned cleanly at bottom
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    height: 36
                                    spacing: 8

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32; height: 32; radius: 8
                                        color: ePrevMa.containsMouse ? Theme.surfaceHover : Theme.bg
                                        border.color: Theme.borderSubtle; border.width: 1
                                        scale: ePrevMa.pressed ? 0.88 : (ePrevMa.containsMouse ? 1.08 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                        Text { anchors.centerIn: parent; text: "\udb81\udcae"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 14 }
                                        MouseArea { id: ePrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.previous() }
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 40; height: 36; radius: 9
                                        color: ePpMa.containsMouse ? Theme.accent : Theme.accentBg
                                        border.color: Theme.accentHi; border.width: 1
                                        scale: ePpMa.pressed ? 0.88 : (ePpMa.containsMouse ? 1.09 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 110 } }
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                        Text { anchors.centerIn: parent; text: MediaService.isPlaying ? "\udb80\udfe4" : "\udb81\udc0a"; color: ePpMa.containsMouse ? Theme.bg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 16 }
                                        MouseArea { id: ePpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.togglePlaying() }
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32; height: 32; radius: 8
                                        color: eNextMa.containsMouse ? Theme.surfaceHover : Theme.bg
                                        border.color: Theme.borderSubtle; border.width: 1
                                        scale: eNextMa.pressed ? 0.88 : (eNextMa.containsMouse ? 1.08 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                        Text { anchors.centerIn: parent; text: "\udb81\udcad"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 14 }
                                        MouseArea { id: eNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.next() }
                                    }
                                }
                            }

                            Column {
                                visible: !notchWin.hasMedia
                                anchors.centerIn: parent
                                spacing: 10
                                VinylFallback { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 14; opacity: 0.55 }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "NO MEDIA ACTIVE"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10; font.letterSpacing: 1.0 }
                            }
                        }

                        // ---------- OVERVIEW BOTTOM BAR: CPU / RAM / GPU + WALLS + HINTS ----------
                        Rectangle {
                            x: 0; y: 340
                            width: 820; height: 36
                            radius: 10
                            color: Theme.surfaceAlt
                            border.color: Theme.borderSubtle
                            border.width: 1

                            // Left: CPU / RAM / GPU inline progress bars
                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                height: 18
                                spacing: 18

                                Repeater {
                                    model: [
                                        { label: "CPU", val: SystemStatsService.cpuPercent },
                                        { label: "RAM", val: SystemStatsService.ramPercent },
                                        { label: "GPU", val: SystemStatsService.gpuPercent }
                                    ]
                                    delegate: Row {
                                        id: miniStat
                                        required property var modelData
                                        height: 18
                                        spacing: 7

                                        Text { anchors.verticalCenter: parent.verticalCenter; text: miniStat.modelData.label; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: miniStat.modelData.val + "%"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true; width: 28 }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 44; height: 4; radius: 2
                                            color: Theme.borderSubtle
                                            Rectangle {
                                                width: Math.max(0, Math.min(1, miniStat.modelData.val / 100.0)) * parent.width
                                                height: parent.height
                                                radius: 2
                                                color: miniStat.modelData.val >= 80 ? Theme.urgent : Theme.accentHi
                                                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                                            }
                                        }
                                    }
                                }
                            }

                            // Right: Clickable WALLS shortcut + keyboard hints
                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                height: 22
                                spacing: 16

                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: wallsRow.implicitWidth + 8
                                    height: 22
                                    scale: wBtnMa.pressed ? 0.93 : (wBtnMa.containsMouse ? 1.05 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                    Row {
                                        id: wallsRow
                                        anchors.centerIn: parent
                                        height: 16
                                        spacing: 5
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: "\udb83\ude09"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 12 }
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: "WALLS"; color: wBtnMa.containsMouse ? Theme.fg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.8 }
                                    }

                                    MouseArea {
                                        id: wBtnMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ShellState.toggleExclusive("wallpaperOpen")
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "1-3 SWITCH · ESC CLOSE"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }

                    // =========================================================
                    // TAB 1: FULL MEDIA STAGE WITH WAVEFORM SCRUBBER (MOCKUP 1)
                    // =========================================================
                    ColumnLayout {
                        visible: notchWin.activeTab === 1
                        anchors.fill: parent
                        spacing: 12

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // Standby when no player active
                            Column {
                                visible: !notchWin.hasMedia
                                anchors.centerIn: parent
                                spacing: 12
                                VinylFallback { anchors.horizontalCenter: parent.horizontalCenter; width: 120; height: 120; radius: 18; opacity: 0.65 }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "NO ACTIVE MEDIA PLAYER"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 1.2 }
                            }

                            RowLayout {
                                visible: notchWin.hasMedia
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                anchors.topMargin: 6
                                anchors.bottomMargin: 4
                                spacing: 28

                                // LEFT: Large 262x262 Rounded Square Album Cover (Mockup 1!)
                                ClippingRectangle {
                                    id: bigMediaArt
                                    Layout.preferredWidth: 262
                                    Layout.minimumWidth: 262
                                    Layout.maximumWidth: 262
                                    Layout.preferredHeight: 262
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 16
                                    color: Theme.surfaceAlt
                                    antialiasing: true

                                    VinylFallback { anchors.fill: parent; visible: bigArtImg.status !== Image.Ready }

                                    Image {
                                        id: bigArtImg
                                        anchors.fill: parent
                                        source: MediaService.artUrl || ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                        mipmap: true
                                        visible: status === Image.Ready
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 16
                                        color: "transparent"
                                        border.color: Theme.borderSubtle
                                        border.width: 1
                                    }
                                }

                                // RIGHT: Status + Title + Live Waveform Scrubber + Transport + Volume Capsule
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 12

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            text: MediaService.isPlaying ? "PLAYING" : "PAUSED"
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            font.letterSpacing: 1.2
                                        }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: MediaService.players
                                            delegate: Rectangle {
                                                id: mpPill
                                                required property var modelData
                                                required property int index
                                                readonly property bool isAct: modelData === MediaService.activePlayer
                                                Layout.preferredWidth: mpTxt.implicitWidth + 18
                                                Layout.preferredHeight: 24
                                                radius: 7
                                                color: isAct ? Theme.accentBg : Theme.surfaceAlt
                                                border.color: isAct ? Theme.accentHi : Theme.borderSubtle
                                                border.width: 1
                                                Text {
                                                    id: mpTxt
                                                    anchors.centerIn: parent
                                                    text: (mpPill.modelData.identity || ("P" + (mpPill.index + 1))).toUpperCase().slice(0, 12)
                                                    color: mpPill.isAct ? Theme.accentHi : Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    font.bold: mpPill.isAct
                                                    font.letterSpacing: 0.8
                                                }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.selectPlayer(mpPill.index) }
                                            }
                                        }
                                    }

                                    // Big 2-line bold Title + dusty-rose Artist
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Text {
                                            Layout.fillWidth: true
                                            text: MediaService.title
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 22
                                            font.bold: true
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            visible: MediaService.artist.length > 0
                                            text: MediaService.artist
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Interactive 52-Bar Soundwave Seek Scrubber (Mockup 1 signature!)
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Item {
                                            id: waveTrack
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 36

                                            readonly property real frac: MediaService.length > 0
                                                ? Math.max(0, Math.min(1, MediaService.position / MediaService.length))
                                                : 0

                                            Canvas {
                                                id: waveCanvas
                                                anchors.fill: parent
                                                property real pFrac: waveTrack.frac
                                                property string tSeed: MediaService.title
                                                property var specBars: VisualizerService.bars

                                                onWidthChanged: requestPaint()
                                                onPFracChanged: requestPaint()
                                                onTSeedChanged: requestPaint()
                                                onSpecBarsChanged: if (notchWin.expanded && notchWin.activeTab === 1 && MediaService.isPlaying) requestPaint()

                                                onPaint: {
                                                    const ctx = getContext("2d")
                                                    ctx.reset()
                                                    const count = 54
                                                    const w = width
                                                    const h = height
                                                    const midY = h / 2
                                                    const step = w / count
                                                    const barW = Math.max(2, Math.min(3.5, step * 0.48))
                                                    const seedStr = tSeed || "black-metal"
                                                    let hash = 7
                                                    for (let k = 0; k < seedStr.length; k++) hash = (hash * 31 + seedStr.charCodeAt(k)) & 0xffff

                                                    const live = MediaService.isPlaying && specBars && specBars.length > 0
                                                    const playedCol = Theme.accentHi
                                                    const idleCol = Theme.borderSubtle

                                                    ctx.lineCap = "round"
                                                    for (let i = 0; i < count; i++) {
                                                        // Sculpted organic waveform envelope
                                                        const base = 0.22 + 0.52 * Math.abs(Math.sin((i + 1) * 0.47 + hash * 0.01) * Math.cos(i * 0.23 + hash * 0.03))
                                                        let amp = base
                                                        if (live) {
                                                            const bIdx = Math.floor((i / count) * specBars.length)
                                                            amp = Math.min(1.0, base * 0.55 + (specBars[bIdx] || 0) * 0.65)
                                                        }
                                                        const bh = Math.max(4, amp * (h - 4))
                                                        const bx = i * step + step * 0.5
                                                        const isPlayed = (i / count) <= pFrac

                                                        ctx.beginPath()
                                                        ctx.moveTo(bx, midY - bh / 2)
                                                        ctx.lineTo(bx, midY + bh / 2)
                                                        ctx.strokeStyle = isPlayed ? playedCol : idleCol
                                                        ctx.lineWidth = barW
                                                        ctx.stroke()
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: MediaService.canSeek
                                                cursorShape: MediaService.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                function doSeek(mx) { MediaService.seekTo(Math.max(0, Math.min(1, mx / width)) * MediaService.length) }
                                                onClicked: mouse => doSeek(mouse.x)
                                                onPositionChanged: mouse => { if (pressed) doSeek(mouse.x) }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            visible: MediaService.length > 0
                                            Text { text: MediaService.formatTime(MediaService.position); color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                            Item { Layout.fillWidth: true }
                                            Text { text: MediaService.formatTime(MediaService.length); color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                        }
                                    }

                                    // Centered Transport Controls (Shuffle | Prev | Hero Play | Next | Loop)
                                    RowLayout {
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 9
                                            color: MediaService.shuffle ? Theme.accentBg : (bShMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                            border.color: MediaService.shuffle ? Theme.accentHi : Theme.borderSubtle; border.width: 1
                                            opacity: MediaService.shuffleSupported ? 1.0 : 0.4
                                            scale: bShMa.pressed ? 0.90 : (bShMa.containsMouse ? 1.08 : 1.0)
                                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                            Text { anchors.centerIn: parent; text: "\udb81\udc9f"; color: MediaService.shuffle ? Theme.accentHi : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 14 }
                                            MouseArea { id: bShMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.toggleShuffle() }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 38; Layout.preferredHeight: 38; radius: 10
                                            color: bPrMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                            border.color: bPrMa.containsMouse ? Theme.border : Theme.borderSubtle; border.width: 1
                                            scale: bPrMa.pressed ? 0.90 : (bPrMa.containsMouse ? 1.08 : 1.0)
                                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                            Text { anchors.centerIn: parent; text: "\udb81\udcae"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 16 }
                                            MouseArea { id: bPrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.previous() }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 54; Layout.preferredHeight: 48; radius: 14
                                            color: bPpMa.containsMouse ? Theme.accent : Theme.accentBg
                                            border.color: Theme.accentHi; border.width: 1.5
                                            scale: bPpMa.pressed ? 0.90 : (bPpMa.containsMouse ? 1.08 : 1.0)
                                            Behavior on color { ColorAnimation { duration: 110 } }
                                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                            Text { anchors.centerIn: parent; text: MediaService.isPlaying ? "\udb80\udfe4" : "\udb81\udc0a"; color: bPpMa.containsMouse ? Theme.bg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 20 }
                                            MouseArea { id: bPpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.togglePlaying() }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 38; Layout.preferredHeight: 38; radius: 10
                                            color: bNxMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                            border.color: bNxMa.containsMouse ? Theme.border : Theme.borderSubtle; border.width: 1
                                            scale: bNxMa.pressed ? 0.90 : (bNxMa.containsMouse ? 1.08 : 1.0)
                                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                            Text { anchors.centerIn: parent; text: "\udb81\udcad"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 16 }
                                            MouseArea { id: bNxMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.next() }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 9
                                            color: MediaService.loopState !== 0 ? Theme.accentBg : (bLpMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                            border.color: MediaService.loopState !== 0 ? Theme.accentHi : Theme.borderSubtle; border.width: 1
                                            opacity: MediaService.loopSupported ? 1.0 : 0.4
                                            scale: bLpMa.pressed ? 0.90 : (bLpMa.containsMouse ? 1.08 : 1.0)
                                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                            Text { anchors.centerIn: parent; text: MediaService.loopState === 1 ? "\udb81\udc58" : "\udb81\udc56"; color: MediaService.loopState !== 0 ? Theme.accentHi : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 14 }
                                            MouseArea { id: bLpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MediaService.cycleLoop() }
                                        }
                                    }

                                    Item { Layout.fillHeight: true }

                                    // Enclosed Full-Width Volume Capsule
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 36
                                        radius: 10
                                        color: Theme.surfaceAlt
                                        border.color: Theme.borderSubtle
                                        border.width: 1

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            spacing: 12

                                            Text {
                                                text: AudioService.muted ? "\udb81\udd81" : "\udb81\udd7e"
                                                color: AudioService.muted ? Theme.urgent : Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 15
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: AudioService.toggleMute() }
                                            }

                                            HudSlider {
                                                Layout.fillWidth: true
                                                value: AudioService.muted ? 0 : Math.min(1.0, AudioService.volume)
                                                muted: AudioService.muted
                                                onMoved: val => AudioService.setVolume(val)
                                            }

                                            Text {
                                                text: AudioService.muted ? "MUTE" : (AudioService.volumePercent + "%")
                                                color: Theme.fg
                                                font.family: Theme.fontMono
                                                font.pixelSize: 11
                                                font.bold: true
                                                Layout.preferredWidth: 34
                                                horizontalAlignment: Text.AlignRight
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Matching Bottom Footer Pill
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Theme.surfaceAlt
                            border.color: Theme.borderSubtle
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: notchWin.hasMedia
                                        ? ((MediaService.isPlaying ? "NOW PLAYING" : "PAUSED") + " · " + (MediaService.identity || "MEDIA").toUpperCase())
                                        : "MEDIA STANDBY"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.letterSpacing: 0.8
                                }
                                Item { Layout.fillWidth: true }
                                Text { text: "1-3 SWITCH · ESC CLOSE"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                            }
                        }
                    }

                    // =========================================================
                    // TAB 2: PERFORMANCE TELEMETRY GAUGES
                    // =========================================================
                    ColumnLayout {
                        visible: notchWin.activeTab === 2
                        anchors.fill: parent
                        spacing: 12

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 28

                            Item { Layout.fillWidth: true }

                            ArcGauge {
                                Layout.preferredWidth: 204
                                Layout.minimumWidth: 204
                                Layout.maximumWidth: 204
                                Layout.preferredHeight: 204
                                Layout.alignment: Qt.AlignVCenter
                                primaryFrac: Math.min(1.0, SystemStatsService.gpuTemp / 95.0)
                                secondaryFrac: SystemStatsService.gpuPercent / 100.0
                                primaryText: SystemStatsService.gpuTemp > 0 ? (SystemStatsService.gpuTemp + "°C") : "--°C"
                                primaryLabel: "GPU TEMP"
                                secondaryText: SystemStatsService.gpuPercent + "%"
                                secondaryLabel: "USAGE"
                                footerTag: SystemInfoService.gpuShort
                                hotAlert: SystemStatsService.gpuTemp >= 82
                            }

                            ArcGauge {
                                Layout.preferredWidth: 242
                                Layout.minimumWidth: 242
                                Layout.maximumWidth: 242
                                Layout.preferredHeight: 242
                                Layout.alignment: Qt.AlignVCenter
                                primaryFrac: Math.min(1.0, SystemStatsService.cpuTemp / 100.0)
                                secondaryFrac: SystemStatsService.cpuPercent / 100.0
                                primaryText: SystemStatsService.cpuTemp > 0 ? (SystemStatsService.cpuTemp + "°C") : (SystemStatsService.cpuPercent + "%")
                                primaryLabel: SystemStatsService.cpuTemp > 0 ? "CPU TEMP" : "CPU LOAD"
                                secondaryText: SystemStatsService.cpuPercent + "%"
                                secondaryLabel: "USAGE"
                                footerTag: SystemInfoService.cpuShort
                                hotAlert: SystemStatsService.cpuTemp >= 88
                            }

                            ArcGauge {
                                Layout.preferredWidth: 204
                                Layout.minimumWidth: 204
                                Layout.maximumWidth: 204
                                Layout.preferredHeight: 204
                                Layout.alignment: Qt.AlignVCenter
                                primaryFrac: SystemStatsService.ramPercent / 100.0
                                secondaryFrac: SystemStatsService.diskPercent / 100.0
                                primaryText: SystemStatsService.ramUsedGiB > 0 ? (SystemStatsService.ramUsedGiB.toFixed(1) + " GiB") : (SystemStatsService.ramPercent + "%")
                                primaryLabel: "MEMORY · " + SystemStatsService.ramPercent + "%"
                                secondaryText: Math.round(SystemStatsService.diskUsedGiB) + "G"
                                secondaryLabel: "NVME"
                                footerTag: "DISK " + SystemStatsService.diskPercent + "%"
                                hotAlert: SystemStatsService.ramPercent >= 88
                            }

                            Item { Layout.fillWidth: true }
                        }

                        Item { Layout.fillHeight: true }

                        // Matching Bottom Telemetry Pill
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Theme.surfaceAlt
                            border.color: Theme.borderSubtle
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 18

                                Text {
                                    text: "RAM  " + SystemStatsService.ramUsedGiB.toFixed(1) + " / " + SystemStatsService.ramTotalGiB.toFixed(1) + " GiB"
                                    color: Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                }

                                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 12; color: Theme.borderSubtle }

                                Text {
                                    text: "NVME  " + SystemStatsService.diskUsedGiB.toFixed(0) + " / " + SystemStatsService.diskTotalGiB.toFixed(0) + " GiB (" + SystemStatsService.diskPercent + "%)"
                                    color: Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                }

                                Item { Layout.fillWidth: true }

                                Text { text: "1-3 SWITCH · ESC CLOSE"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                            }
                        }
                    }
                }
            }
        }
    }
}
