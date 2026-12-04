import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services

// Live Desktop Widgets Layer (WlrLayer.Bottom, 100% click-through).
// Sits strictly ABOVE WallpaperFxOverlay and strictly BELOW normal Niri windows & popups.
PanelWindow {
    id: widgetWin

    required property var modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    property bool _remapping: false
    visible: Config.ready && Config.widgetsEnabled && !_remapping

    WlrLayershell.namespace: "black-metal-widgets"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    mask: Region {
        x: Config.widgetsEnabled && Config.widgetVault ? (deskStage.x + rightWing.x + vaultWidget.x) : 0
        y: Config.widgetsEnabled && Config.widgetVault ? (deskStage.y + rightWing.y + vaultWidget.y) : 0
        width: Config.widgetsEnabled && Config.widgetVault ? vaultWidget.width : 0
        height: Config.widgetsEnabled && Config.widgetVault ? vaultWidget.height : 0
    }

    // Ensure DesktopWidgets always stacks ABOVE WallpaperFxOverlay when FX activate on startup or toggle
    function remapAboveFx() {
        if (!Config.ready || !Config.widgetsEnabled) return
        _remapping = true
        remapTimer.restart()
    }

    Timer {
        id: remapTimer
        interval: 30
        repeat: false
        onTriggered: widgetWin._remapping = false
    }

    property real leftEnterP: 0.0
    property real rightEnterP: 0.0
    Behavior on leftEnterP  { NumberAnimation { duration: 540; easing.type: Easing.OutCubic } }
    Behavior on rightEnterP { NumberAnimation { duration: 540; easing.type: Easing.OutCubic } }

    Timer {
        id: leftEnterTimer
        interval: 260
        repeat: false
        onTriggered: widgetWin.leftEnterP = 1.0
    }

    Timer {
        id: rightEnterTimer
        interval: 360
        repeat: false
        onTriggered: widgetWin.rightEnterP = 1.0
    }

    readonly property bool widgetsActive: Config.ready && Config.widgetsEnabled
    onWidgetsActiveChanged: {
        if (widgetsActive) {
            leftEnterP = 0.0
            rightEnterP = 0.0
            leftEnterTimer.restart()
            rightEnterTimer.restart()
        } else {
            leftEnterTimer.stop()
            rightEnterTimer.stop()
            leftEnterP = 0.0
            rightEnterP = 0.0
        }
    }

    Component.onCompleted: {
        if (widgetsActive) {
            leftEnterTimer.restart()
            rightEnterTimer.restart()
        }
    }

    Connections {
        target: Config
        function onWpFxAnyActiveChanged() {
            if (Config.wpFxAnyActive) widgetWin.remapAboveFx()
        }
    }

    // Reusable horizontal countdown ring row for the right-wing vertical stack
    component RingMeter: Item {
        id: rm
        property real   frac: 0.0
        property string centerText: "--"
        property string titleText: ""
        property string valueText: ""
        property string subText: ""

        width: 340
        height: 52

        property real animFrac: Math.max(0, Math.min(1, frac))
        Behavior on animFrac { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }

        Canvas {
            id: ringCanvas
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            height: 48

            property real val: rm.animFrac
            property color arcCol: Theme.accentHi
            property color trkCol: Theme.borderSubtle

            onWidthChanged: requestPaint()
            onValChanged: requestPaint()
            onArcColChanged: requestPaint()
            onTrkColChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const r = 19
                const startA = -Math.PI / 2

                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                ctx.strokeStyle = Qt.rgba(trkCol.r, trkCol.g, trkCol.b, 0.48)
                ctx.lineWidth = 3.5
                ctx.stroke()

                if (val > 0.005) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, startA, startA + Math.PI * 2 * val)
                    ctx.strokeStyle = arcCol
                    ctx.lineWidth = 3.5
                    ctx.stroke()
                }
            }

            Text {
                anchors.centerIn: parent
                text: rm.centerText
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: true
            }
        }

        Column {
            anchors.left: ringCanvas.right
            anchors.leftMargin: 14
            anchors.right: valTxt.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                width: parent.width
                text: rm.titleText
                color: Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.0
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: rm.subText
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 9
                elide: Text.ElideRight
            }
        }

        Text {
            id: valTxt
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: rm.valueText
            color: Theme.fg
            font.family: Theme.fontMono
            font.pixelSize: 14
            font.bold: true
        }
    }

    // Safe desktop stage inset past the left rail and top concave notch
    Item {
        id: deskStage
        anchors.fill: parent
        anchors.leftMargin: Config.barWidth + Config.barMargin + 28
        anchors.rightMargin: 32
        anchors.topMargin: 50
        anchors.bottomMargin: 30

        // =============================================================
        // LEFT CONCAVE WING (Greeter + Synced Lyrics on ONE shared 3D plane!)
        // =============================================================
        Item {
            id: leftWing
            anchors.left: parent.left
            anchors.leftMargin: -28 * (1.0 - widgetWin.leftEnterP)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.min(540, Math.round(parent.width * 0.39))
            opacity: widgetWin.leftEnterP
            antialiasing: true
            transform: Rotation {
                origin.x: 0
                origin.y: leftWing.height * 0.5
                axis { x: 0; y: 1; z: 0 }
                angle: 22 + 14 * (1.0 - widgetWin.leftEnterP)
            }

        // =============================================================
        // 1. TOP-LEFT: CONVERSATIONAL GREETER & LIVE DATE / CLOCK
        // =============================================================
        Column {
            id: greetingWidget
            visible: Config.widgetGreeting
            anchors.left: parent.left
            anchors.top: parent.top
            width: parent.width
            spacing: 4

            readonly property int hr: SystemInfoService.now.getHours()
            readonly property string userName: Config.profileName || SystemInfoService.username
            readonly property string kickerText: {
                if (hr >= 5 && hr < 8) return "EARLY HOURS"
                if (hr >= 8 && hr < 12) return "MORNING"
                if (hr >= 12 && hr < 17) return "AFTERNOON"
                if (hr >= 17 && hr < 22) return "EVENING"
                return "LATE NIGHT"
            }
            readonly property string heroGreeting: {
                const n = userName
                const seed = SystemInfoService.now.getDate() + hr
                let pool
                if (hr >= 22 || hr < 5) {
                    pool = [
                        "Still up, " + n + "?",
                        "Up late, " + n + "?",
                        "Night owl hours, " + n + "?",
                        "Midnight session, " + n + "?"
                    ]
                } else if (hr >= 5 && hr < 8) {
                    pool = [
                        "Up early, " + n + "?",
                        "Fresh start, " + n + ".",
                        "Morning, " + n + "."
                    ]
                } else if (hr >= 8 && hr < 12) {
                    pool = [
                        "Good morning, " + n + ".",
                        "How's the morning, " + n + "?",
                        "Ready for today, " + n + "?"
                    ]
                } else if (hr >= 12 && hr < 17) {
                    pool = [
                        "Good afternoon, " + n + ".",
                        "How's the day going, " + n + "?",
                        "Keeping busy, " + n + "?"
                    ]
                } else {
                    pool = [
                        "Good evening, " + n + ".",
                        "Winding down, " + n + "?",
                        "How was today, " + n + "?"
                    ]
                }
                return pool[seed % pool.length]
            }

            Text {
                text: greetingWidget.kickerText
                color: Theme.accentHi
                font.family: Theme.fontMono
                font.pixelSize: 13
                font.bold: true
                font.letterSpacing: 2.2
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.55)
            }

            Text {
                width: parent.width
                text: greetingWidget.heroGreeting
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 40
                font.bold: true
                wrapMode: Text.WordWrap
                lineHeight: 1.08
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.65)
            }

            Text {
                text: Qt.formatDate(SystemInfoService.now, "ddd · dd MMM yyyy").toUpperCase() + " · " + SystemInfoService.timeStr
                color: Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 13
                font.letterSpacing: 1.1
                opacity: 0.88
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.55)
            }
        }

        // =============================================================
        // 2. BOTTOM-LEFT TALL STAGE: SYNCED LYRICS WIDGET (>64% HEIGHT)
        // =============================================================
        Item {
            id: lyricsWidget
            visible: Config.widgetLyrics && MediaService.hasPlayer && MediaService.title.length > 0
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(440, Math.round(parent.height * 0.67))

            // Album art + track header pinned at top of lyrics stage
            Item {
                id: lyricHeader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 76

                ClippingRectangle {
                    id: lyrArtBox
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 76
                    height: 76
                    radius: 12
                    color: Theme.surfaceAlt
                    antialiasing: true

                    Image {
                        id: lyrArtImg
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
                        visible: lyrArtImg.status !== Image.Ready
                        text: "\udb81\udf5a"
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 26
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: "transparent"
                        border.color: MediaService.isPlaying ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1.5
                    }
                }

                Column {
                    anchors.left: lyrArtBox.right
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Row {
                        width: parent.width
                        spacing: 7
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7; height: 7; radius: 4
                            color: MediaService.isPlaying ? Theme.accentHi : Theme.fgDim
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: MediaService.isPlaying ? "NOW PLAYING" : "PAUSED"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.4
                        }
                    }

                    Text {
                        width: parent.width
                        text: MediaService.title
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 20
                        font.bold: true
                        elide: Text.ElideRight
                        style: Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                    }

                    Text {
                        width: parent.width
                        visible: MediaService.artist.length > 0
                        text: MediaService.artist
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        opacity: 0.88
                        elide: Text.ElideRight
                        style: Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, 0.55)
                    }
                }
            }

            // Smoothly scrolling synced LRC lyric column spanning the full height
            ListView {
                id: lyricList
                visible: LyricsService.hasSynced && LyricsService.lines.length > 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: lyricHeader.bottom
                anchors.topMargin: 30
                anchors.bottom: parent.bottom
                clip: true
                interactive: false
                spacing: 18
                model: LyricsService.lines
                currentIndex: LyricsService.activeIndex >= 0 ? LyricsService.activeIndex : 0
                highlightRangeMode: ListView.StrictlyEnforceRange
                preferredHighlightBegin: Math.round(height * 0.34)
                preferredHighlightEnd: Math.round(height * 0.50)
                highlightMoveDuration: 360

                delegate: Item {
                    id: lyrRow
                    required property var modelData
                    required property int index

                    readonly property int curIdx: LyricsService.activeIndex
                    readonly property bool isActive: index === curIdx
                    readonly property int dist: curIdx >= 0 ? Math.abs(index - curIdx) : index
                    readonly property real rowOpacity: isActive ? 1.0 : Math.max(0.14, 0.72 - dist * 0.14)

                    width: lyricList.width
                    height: lyrTxt.implicitHeight + 6
                    opacity: rowOpacity
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                    // Subtle dusty-rose indicator bar on active lyric
                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: lyrTxt.verticalCenter
                        width: 4
                        height: lyrRow.isActive ? Math.max(24, lyrTxt.implicitHeight - 4) : 0
                        radius: 2
                        color: Theme.accentHi
                        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    }

                    Text {
                        id: lyrTxt
                        anchors.left: parent.left
                        anchors.leftMargin: lyrRow.isActive ? 16 : 0
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: lyrRow.modelData.text || ""
                        color: lyrRow.isActive ? Theme.fg : (lyrRow.index < lyrRow.curIdx ? Theme.fgDim : Theme.fgMuted)
                        font.family: Theme.fontMono
                        font.pixelSize: lyrRow.isActive ? 31 : 19
                        font.bold: lyrRow.isActive
                        wrapMode: Text.WordWrap
                        lineHeight: 1.24
                        style: Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, lyrRow.isActive ? 0.75 : 0.50)

                        Behavior on anchors.leftMargin { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on font.pixelSize { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                }
            }

            // Fallback when loading or plain unsynced lyrics
            Column {
                visible: !LyricsService.hasSynced || LyricsService.lines.length === 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: lyricHeader.bottom
                anchors.topMargin: 34
                spacing: 14

                Text {
                    width: parent.width
                    text: LyricsService.currentLine
                    color: Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: 29
                    font.bold: true
                    wrapMode: Text.WordWrap
                    style: Text.Outline
                    styleColor: Qt.rgba(0, 0, 0, 0.70)
                }

                Repeater {
                    model: (!LyricsService.loading && LyricsService.plainLines.length > 1) ? LyricsService.plainLines.slice(1, 8) : []
                    delegate: Text {
                        required property string modelData
                        required property int index
                        width: lyricsWidget.width
                        text: modelData
                        color: Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 18
                        opacity: Math.max(0.22, 0.78 - index * 0.09)
                        wrapMode: Text.WordWrap
                        style: Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, 0.55)
                    }
                }
            }
        }
        } // end leftWing

        // =============================================================
        // RIGHT CONCAVE WING (Memory Vault + System Scopes on ONE shared 3D plane!)
        // =============================================================
        Item {
            id: rightWing
            anchors.right: parent.right
            anchors.rightMargin: -28 * (1.0 - widgetWin.rightEnterP)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 390
            opacity: widgetWin.rightEnterP
            antialiasing: true
            transform: Rotation {
                origin.x: rightWing.width
                origin.y: rightWing.height * 0.5
                axis { x: 0; y: 1; z: 0 }
                angle: -22 - 14 * (1.0 - widgetWin.rightEnterP)
            }

        // =============================================================
        // 3. TOP-RIGHT: INTERACTIVE MEMORY VAULT CONSTELLATION GRAPH
        // =============================================================
        Item {
            id: vaultWidget
            visible: Config.widgetVault
            anchors.right: parent.right
            anchors.top: parent.top
            width: 390
            height: 244

            property int hoveredNode: -1
            property int selectedNode: 0
            readonly property int activeNode: hoveredNode >= 0 ? hoveredNode : selectedNode

            readonly property var graphNodes: {
                const cl = VaultService.clusters || ["projects", "daily", "courses", "ideas"]
                const rn = VaultService.recentNotes || []
                const noteAt = idx => (idx >= 0 && idx < rn.length) ? rn[idx] : null
                return [
                    { x: 0.50, y: 0.52, cluster: "",         note: noteAt(0), hub: true  },
                    { x: 0.38, y: 0.16, cluster: cl[0] || "", note: noteAt(1), hub: false },
                    { x: 0.25, y: 0.56, cluster: cl[1] || "", note: noteAt(2), hub: false },
                    { x: 0.72, y: 0.58, cluster: cl[2] || "", note: noteAt(3), hub: false },
                    { x: 0.66, y: 0.90, cluster: cl[3] || "", note: noteAt(4), hub: false },
                    { x: 0.14, y: 0.24, cluster: "",         note: noteAt(5), hub: false },
                    { x: 0.07, y: 0.45, cluster: "",         note: noteAt(6), hub: false },
                    { x: 0.17, y: 0.78, cluster: "",         note: noteAt(7), hub: false },
                    { x: 0.44, y: 0.87, cluster: "",         note: noteAt(1), hub: false },
                    { x: 0.84, y: 0.30, cluster: "",         note: noteAt(2), hub: false },
                    { x: 0.94, y: 0.48, cluster: "",         note: noteAt(3), hub: false },
                    { x: 0.86, y: 0.80, cluster: "",         note: noteAt(4), hub: false }
                ]
            }

            readonly property var activeInfo: {
                const n = graphNodes[activeNode] || graphNodes[0]
                if (n && n.note) {
                    return {
                        title: n.note.title,
                        rel: n.note.rel,
                        age: n.note.age,
                        sub: n.cluster ? (n.cluster + " · " + n.note.title) : n.note.title
                    }
                }
                return {
                    title: VaultService.latestTitle,
                    rel: "",
                    age: VaultService.latestAge,
                    sub: n && n.cluster ? n.cluster : VaultService.latestTitle
                }
            }

            // Header
            Item {
                x: 0; y: 0
                width: parent.width; height: 18
                Text {
                    anchors.left: parent.left
                    text: "MEMORY VAULT"
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.letterSpacing: 1.3
                }
                Text {
                    anchors.right: parent.right
                    text: vaultMa.containsMouse ? "CLICK NODE · DBL-CLICK OPEN" : (VaultService.noteCount + " NOTES")
                    color: Theme.accentHi
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.9
                }
            }

            // Interactive Constellation Graph
            Canvas {
                id: vaultCanvas
                x: 0; y: 24
                width: parent.width
                height: 192

                property var clusterNames: VaultService.clusters
                property int noteCount: VaultService.noteCount
                property int focusNode: vaultWidget.activeNode
                property int hovNode: vaultWidget.hoveredNode
                property color accentCol: Theme.accentHi
                property color fgCol: Theme.fg
                property color dimCol: Theme.fgDim
                property real pulsePhase: 0.0

                onClusterNamesChanged: requestPaint()
                onNoteCountChanged: requestPaint()
                onFocusNodeChanged: requestPaint()
                onHovNodeChanged: requestPaint()
                onAccentColChanged: requestPaint()
                onPulsePhaseChanged: requestPaint()
                Component.onCompleted: requestPaint()

                SequentialAnimation on pulsePhase {
                    running: vaultWidget.visible && Config.widgetsEnabled
                    loops: Animation.Infinite
                    NumberAnimation { from: 0.0; to: 1.0; duration: 2200; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.0; to: 0.0; duration: 2200; easing.type: Easing.InOutSine }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    if (width <= 0 || height <= 0) return

                    const nodes = vaultWidget.graphNodes
                    const allEdges = [
                        [5, 1], [5, 6], [6, 2], [6, 7], [7, 2], [7, 8],
                        [8, 4], [4, 11], [11, 3], [11, 10], [10, 9], [9, 1],
                        [9, 3], [1, 2], [2, 8], [3, 4],
                        [0, 1], [0, 2], [0, 3], [0, 4]
                    ]
                    const focus = vaultWidget.activeNode

                    // Draw edges — edges touching the focused/hovered node glow in dusty rose
                    for (let i = 0; i < allEdges.length; i++) {
                        const u = allEdges[i][0]
                        const v = allEdges[i][1]
                        const a = nodes[u]
                        const b = nodes[v]
                        const touchesFocus = (u === focus || v === focus)

                        ctx.beginPath()
                        ctx.moveTo(a.x * width, a.y * height)
                        ctx.lineTo(b.x * width, b.y * height)
                        if (touchesFocus) {
                            ctx.lineWidth = 1.8
                            ctx.strokeStyle = Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.80 + 0.18 * pulsePhase)
                        } else {
                            ctx.lineWidth = 1.0
                            ctx.strokeStyle = Qt.rgba(dimCol.r, dimCol.g, dimCol.b, 0.28)
                        }
                        ctx.stroke()
                    }

                    // Draw all nodes
                    for (let i = 0; i < nodes.length; i++) {
                        const n = nodes[i]
                        const nx = n.x * width
                        const ny = n.y * height
                        const isFocus = (i === focus)
                        const isHov = (i === vaultWidget.hoveredNode)
                        const isCluster = n.cluster.length > 0

                        if (isFocus || isHov) {
                            ctx.beginPath()
                            ctx.arc(nx, ny, (isHov ? 11 : 9) + 4 * pulsePhase, 0, Math.PI * 2)
                            ctx.fillStyle = Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.26 - 0.1 * pulsePhase)
                            ctx.fill()
                        }

                        ctx.beginPath()
                        ctx.arc(nx, ny, isFocus ? 5.2 : (isCluster ? 4.2 : 2.8), 0, Math.PI * 2)
                        ctx.fillStyle = (isFocus || isHov)
                            ? accentCol
                            : (isCluster ? fgCol : Qt.rgba(dimCol.r, dimCol.g, dimCol.b, 0.72))
                        ctx.fill()

                        if (isCluster) {
                            ctx.fillStyle = isFocus ? accentCol : Qt.rgba(fgCol.r, fgCol.g, fgCol.b, 0.85)
                            ctx.font = (isFocus ? "bold " : "") + "11px 'JetBrainsMono Nerd Font'"
                            ctx.textAlign = "center"
                            ctx.fillText(n.cluster.slice(0, 14), nx, ny - 10)
                        }
                    }
                }

                // Hover tooltip pill near hovered node
                Rectangle {
                    visible: vaultWidget.hoveredNode >= 0
                    readonly property var hn: vaultWidget.hoveredNode >= 0 ? vaultWidget.graphNodes[vaultWidget.hoveredNode] : null
                    x: hn ? Math.max(4, Math.min(vaultCanvas.width - width - 4, hn.x * vaultCanvas.width - width / 2)) : 0
                    y: hn ? Math.max(4, hn.y * vaultCanvas.height - height - 14) : 0
                    width: tipTxt.implicitWidth + 14
                    height: 20
                    radius: 5
                    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.92)
                    border.color: Theme.accentHi
                    border.width: 1

                    Text {
                        id: tipTxt
                        anchors.centerIn: parent
                        text: vaultWidget.activeInfo.sub
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                    }
                }

                MouseArea {
                    id: vaultMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: vaultWidget.hoveredNode >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

                    function hitTest(mx, my) {
                        const nodes = vaultWidget.graphNodes
                        let best = -1
                        let bestD = 22
                        for (let i = 0; i < nodes.length; i++) {
                            const dx = mx - nodes[i].x * vaultCanvas.width
                            const dy = my - nodes[i].y * vaultCanvas.height
                            const d = Math.hypot(dx, dy)
                            if (d < bestD) {
                                bestD = d
                                best = i
                            }
                        }
                        return best
                    }

                    onPositionChanged: mouse => {
                        vaultWidget.hoveredNode = hitTest(mouse.x, mouse.y)
                    }
                    onExited: vaultWidget.hoveredNode = -1
                    onClicked: mouse => {
                        const hit = hitTest(mouse.x, mouse.y)
                        vaultWidget.selectedNode = hit >= 0 ? hit : 0
                    }
                    onDoubleClicked: mouse => {
                        const hit = hitTest(mouse.x, mouse.y)
                        const idx = hit >= 0 ? hit : vaultWidget.selectedNode
                        const n = vaultWidget.graphNodes[idx]
                        VaultService.openNote(n && n.note ? n.note.rel : "")
                    }
                }
            }

            // Footer: active/recalled note + click to open in Obsidian
            Item {
                x: 0; y: 222
                width: parent.width; height: 18
                Text {
                    anchors.left: parent.left
                    anchors.right: ageTxt.left
                    anchors.rightMargin: 8
                    text: (vaultWidget.activeNode === 0 ? "recalled · " : "note · ") + vaultWidget.activeInfo.title
                    color: footOpenMa.containsMouse ? Theme.accentHi : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
                Text {
                    id: ageTxt
                    anchors.right: parent.right
                    text: vaultWidget.activeInfo.age
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                }
                MouseArea {
                    id: footOpenMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: VaultService.openNote(vaultWidget.activeInfo.rel)
                }
            }
        }

        // =============================================================
        // 4. MIDDLE-RIGHT: VERTICAL STACK OF 4 COUNTDOWN TIMERS
        // =============================================================
        Column {
            id: countdownWidget
            visible: Config.widgetCountdowns
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -18
            width: 340
            spacing: 10

            readonly property date now: SystemInfoService.now

            // End of Day calculations
            readonly property real dayFrac: {
                const s = now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds()
                return s / 86400.0
            }
            readonly property int dayRemMins: Math.max(0, 1440 - (now.getHours() * 60 + now.getMinutes()))

            // End of Week calculations (week ends Sunday midnight)
            readonly property int dowMon0: (now.getDay() + 6) % 7
            readonly property real weekFrac: (dowMon0 * 1440 + now.getHours() * 60 + now.getMinutes()) / (7 * 1440)
            readonly property int weekRemHrs: Math.max(0, 7 * 24 - (dowMon0 * 24 + now.getHours()))

            // End of Month calculations
            readonly property int daysInMonth: new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()
            readonly property real monthFrac: ((now.getDate() - 1) * 24 + now.getHours()) / (daysInMonth * 24)
            readonly property int monthRemHrs: Math.max(0, daysInMonth * 24 - ((now.getDate() - 1) * 24 + now.getHours()))

            // Birthday calculations (Config.widgetBirthday as "MM-DD")
            readonly property var bdayInfo: {
                const raw = (Config.widgetBirthday || "").trim()
                const m = /^(\d{1,2})[-/](\d{1,2})$/.exec(raw)
                if (!m) return { valid: false, days: 0, frac: 0, label: "[set date]" }
                const bm = parseInt(m[1], 10)
                const bd = parseInt(m[2], 10)
                if (bm < 1 || bm > 12 || bd < 1 || bd > 31) return { valid: false, days: 0, frac: 0, label: "[set date]" }

                const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
                let nextB = new Date(now.getFullYear(), bm - 1, bd)
                if (nextB < today) nextB = new Date(now.getFullYear() + 1, bm - 1, bd)
                const diffDays = Math.round((nextB - today) / 86400000)
                const frac = Math.max(0, Math.min(1, (365 - diffDays) / 365.0))
                return {
                    valid: true,
                    days: diffDays,
                    frac: frac,
                    label: Qt.formatDate(nextB, "dd MMM")
                }
            }

            RingMeter {
                frac: countdownWidget.dayFrac
                centerText: Math.round(countdownWidget.dayFrac * 100) + "%"
                titleText: "END OF DAY"
                valueText: Math.floor(countdownWidget.dayRemMins / 60) + "h " + String(countdownWidget.dayRemMins % 60).padStart(2, "0") + "m"
                subText: "until midnight"
            }

            RingMeter {
                frac: countdownWidget.weekFrac
                centerText: Math.round(countdownWidget.weekFrac * 100) + "%"
                titleText: "END OF WEEK"
                valueText: Math.floor(countdownWidget.weekRemHrs / 24) + "d " + String(countdownWidget.weekRemHrs % 24).padStart(2, "0") + "h"
                subText: "until Sunday"
            }

            RingMeter {
                frac: countdownWidget.monthFrac
                centerText: Math.round(countdownWidget.monthFrac * 100) + "%"
                titleText: "END OF MONTH"
                valueText: Math.floor(countdownWidget.monthRemHrs / 24) + "d " + String(countdownWidget.monthRemHrs % 24).padStart(2, "0") + "h"
                subText: "until " + countdownWidget.daysInMonth + " " + Qt.formatDate(countdownWidget.now, "MMM")
            }

            RingMeter {
                frac: countdownWidget.bdayInfo.valid ? countdownWidget.bdayInfo.frac : 0.0
                centerText: countdownWidget.bdayInfo.valid ? (Math.round(countdownWidget.bdayInfo.frac * 100) + "%") : "--"
                titleText: "BIRTHDAY"
                valueText: !countdownWidget.bdayInfo.valid
                    ? "[N] days"
                    : (countdownWidget.bdayInfo.days === 0 ? "TODAY!" : (countdownWidget.bdayInfo.days + " days"))
                subText: countdownWidget.bdayInfo.label
            }
        }

        // Reusable single-metric tactical telemetry scope for the vertical stack

        // Reusable single-metric tactical telemetry scope for the vertical stack
        component MiniScope: Item {
            id: ms
            property string label: ""
            property string valueText: "--"
            property var    samples: []
            property real   maxVal: 100
            property color  lineColor: Theme.accentHi
            property bool   dashed: false

            width: 340
            height: 88

            // Top row: label + live value
            Item {
                x: 0; y: 0
                width: parent.width; height: 15

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 2; radius: 1
                        color: ms.lineColor
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ms.label
                        color: Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.letterSpacing: 1.1
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: ms.valueText
                    color: ms.lineColor
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: true
                }
            }

            Canvas {
                id: msCanvas
                x: 0; y: 19
                width: parent.width
                height: 69

                property var hist: ms.samples
                property color col: ms.lineColor
                property color dimCol: Theme.fgDim

                onHistChanged: requestPaint()
                onColChanged: requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    if (width <= 0 || height <= 0) return

                    const padX = 4
                    const padY = 6
                    const w = width - padX * 2
                    const h = height - padY * 2

                    // Subtle translucent obsidian backing
                    ctx.fillStyle = Qt.rgba(0.03, 0.03, 0.04, 0.34)
                    ctx.fillRect(0, 0, width, height)

                    // Micro-grid
                    ctx.lineWidth = 1
                    ctx.strokeStyle = Qt.rgba(dimCol.r, dimCol.g, dimCol.b, 0.12)
                    for (let g = 0; g <= 2; g++) {
                        const gy = padY + (h * g) / 2
                        ctx.beginPath(); ctx.moveTo(padX, gy); ctx.lineTo(width - padX, gy); ctx.stroke()
                    }
                    for (let v = 1; v < 6; v++) {
                        const gx = padX + (w * v) / 6
                        ctx.beginPath(); ctx.moveTo(gx, padY); ctx.lineTo(gx, height - padY); ctx.stroke()
                    }

                    // 7px corner reticle brackets
                    ctx.strokeStyle = Qt.rgba(col.r, col.g, col.b, 0.42)
                    ctx.lineWidth = 1.1
                    const bk = 7
                    ctx.beginPath(); ctx.moveTo(0, bk); ctx.lineTo(0, 0); ctx.lineTo(bk, 0); ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(width - bk, 0); ctx.lineTo(width, 0); ctx.lineTo(width, bk); ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(0, height - bk); ctx.lineTo(0, height); ctx.lineTo(bk, height); ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(width - bk, height); ctx.lineTo(width, height); ctx.lineTo(width, height - bk); ctx.stroke()

                    if (!hist || hist.length === 0) return
                    const pts = hist.length === 1 ? [hist[0], hist[0]] : hist
                    const count = pts.length
                    const stepX = w / Math.max(1, count - 1)

                    const coords = []
                    for (let i = 0; i < count; i++) {
                        const norm = Math.max(0, Math.min(1, (pts[i] || 0) / ms.maxVal))
                        coords.push({ x: padX + i * stepX, y: padY + h * (1.0 - norm) })
                    }

                    ctx.save()
                    if (ms.dashed) ctx.setLineDash([4, 4])
                    ctx.lineWidth = 2.0
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.strokeStyle = col

                    ctx.beginPath()
                    ctx.moveTo(coords[0].x, coords[0].y)
                    for (let i = 0; i < coords.length - 1; i++) {
                        const midX = (coords[i].x + coords[i + 1].x) / 2
                        const midY = (coords[i].y + coords[i + 1].y) / 2
                        ctx.quadraticCurveTo(coords[i].x, coords[i].y, midX, midY)
                    }
                    const last = coords[coords.length - 1]
                    ctx.lineTo(last.x, last.y)
                    ctx.stroke()

                    ctx.setLineDash([])
                    ctx.lineTo(last.x, height - padY)
                    ctx.lineTo(coords[0].x, height - padY)
                    ctx.closePath()
                    const grad = ctx.createLinearGradient(0, padY, 0, height - padY)
                    grad.addColorStop(0.0, Qt.rgba(col.r, col.g, col.b, 0.24))
                    grad.addColorStop(1.0, "transparent")
                    ctx.fillStyle = grad
                    ctx.fill()

                    // Live endpoint halo + dot
                    ctx.beginPath()
                    ctx.arc(last.x, last.y, 4.5, 0, Math.PI * 2)
                    ctx.fillStyle = Qt.rgba(col.r, col.g, col.b, 0.28)
                    ctx.fill()

                    ctx.beginPath()
                    ctx.arc(last.x, last.y, 2.2, 0, Math.PI * 2)
                    ctx.fillStyle = col
                    ctx.fill()
                    ctx.restore()
                }
            }
        }

        // =============================================================
        // 4. BOTTOM-RIGHT: 3 SEPARATE VERTICAL TELEMETRY GRAPHS
        // =============================================================
        Column {
            id: systemWidget
            visible: Config.widgetSystem
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 340
            spacing: 10

            // Top Header
            Item {
                width: parent.width; height: 16
                Text {
                    anchors.left: parent.left
                    text: "SYSTEM"
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.letterSpacing: 1.3
                }
                Text {
                    anchors.right: parent.right
                    text: "LAST 60S"
                    color: Theme.accentHi
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.0
                }
            }

            MiniScope {
                label: "CPU"
                valueText: SystemStatsService.cpuPercent + "%"
                samples: SystemStatsService.cpuHistory
                maxVal: 100
                lineColor: Theme.accentHi
            }

            MiniScope {
                label: "RAM"
                valueText: SystemStatsService.ramPercent + "% · " + SystemStatsService.ramUsedGiB.toFixed(1) + "G"
                samples: SystemStatsService.ramHistory
                maxVal: 100
                lineColor: Theme.fg
            }

            MiniScope {
                readonly property int tVal: SystemStatsService.cpuTemp > 0 ? SystemStatsService.cpuTemp : SystemStatsService.gpuTemp
                label: "TEMP"
                valueText: tVal > 0 ? (tVal + "°C") : "--°C"
                samples: SystemStatsService.tempHistory
                maxVal: 100
                lineColor: Theme.accentSoft
                dashed: true
            }
        }
        } // end rightWing
    }
}
