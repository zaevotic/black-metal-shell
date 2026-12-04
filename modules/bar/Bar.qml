import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import qs.services
import qs.components

PanelWindow {
    id: barWin

    required property var modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
    }

    // Extra right overhang holds animated hover tooltips, status popups, and collapsible tray drawer; mask keeps unused space click-through
    implicitWidth: Config.barWidth + Config.barMargin + 280
    color: "transparent"

    WlrLayershell.namespace: "black-metal-bar"
    // Overlay layer ensures smooth slide-out/in animation stays visible over fullscreening windows
    WlrLayershell.layer: WlrLayer.Overlay
    // Reserve exactly barMargin + barWidth so Niri's own `gaps 8` creates a uniform 8px gap on the right
    exclusiveZone: Config.barWidth + Config.barMargin

    readonly property string outputName: modelData ? (modelData.name || "") : ""
    readonly property var screenWorkspaces: NiriService.workspacesForOutput(outputName)
    property bool railReady: false
    readonly property bool hiddenByFullscreen: !railReady || NiriService.isFullscreenOnOutput(outputName)

    Timer {
        id: railEnterTimer
        interval: 90
        running: true
        repeat: false
        onTriggered: barWin.railReady = true
    }

    onHiddenByFullscreenChanged: {
        if (hiddenByFullscreen) {
            trayOpen = false
            trayMenu.closeMenu()
            hoveredStatusKind = ""
            hideTip()
        }
    }

    Connections {
        target: ShellState
        function onAnyPopupOpenChanged() {
            if (ShellState.anyPopupOpen) {
                trayMenu.closeMenu()
                barWin.hoveredStatusKind = ""
                barWin.hideTip()
            }
        }
    }

    property bool trayOpen: false
    property real trayY: 400

    // Interactive per-icon status hover popup state ("wifi" | "bt" | "vol" | "bat" | "bell" | "")
    property string hoveredStatusKind: ""
    property real   hoveredStatusY: 700
    property bool   statusIconHovered: false
    property bool   statusPopupHovered: false

    readonly property var connectedBtDevice: {
        const list = SystemInfoService.btDevices || []
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].connected) return list[i]
        }
        return null
    }

    Timer {
        id: statusHoverCloseTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (!barWin.statusIconHovered && !barWin.statusPopupHovered) {
                barWin.hoveredStatusKind = ""
            }
        }
    }

    function enterStatusIcon(item, kind) {
        if (!item || ShellState.anyPopupOpen) return
        statusHoverCloseTimer.stop()
        barWin.hideTip()
        const pt = item.mapToItem(railFrame, 0, item.height / 2)
        barWin.hoveredStatusY = railFrame.y + pt.y
        barWin.statusIconHovered = true
        if (barWin.hoveredStatusKind !== kind) {
            const wasShown = barWin.hoveredStatusKind !== ""
            barWin.hoveredStatusKind = kind
            if (wasShown) statusPaneSwapAnim.restart()
        }
    }

    function leaveStatusIcon() {
        barWin.statusIconHovered = false
        statusHoverCloseTimer.restart()
    }

    Region {
        id: railMaskRegion
        x: railFrame.x
        y: railFrame.y
        width: railFrame.width
        height: railFrame.height
    }

    Region {
        id: trayMaskRegion
        x: trayPopup.x
        y: trayPopup.y
        width: trayPopup.width
        height: trayPopup.height
    }

    Region {
        id: statusHoverMaskRegion
        x: statusHoverPopup.x
        y: statusHoverPopup.y
        width: statusHoverPopup.width
        height: statusHoverPopup.height
    }

    mask: Region {
        regions: {
            if (barWin.hiddenByFullscreen) return []
            const regs = [railMaskRegion]
            if (barWin.trayOpen && SystemTray.items.values.length > 0) regs.push(trayMaskRegion)
            if (statusHoverPopup.shown) regs.push(statusHoverMaskRegion)
            return regs
        }
    }

    // Hover tooltip state
    property string tipText: ""
    property real   tipY: 40
    property bool   tipVisible: false

    function showTip(item, label) {
        if (!item || !label) return
        const pt = item.mapToItem(railFrame, 0, item.height / 2)
        barWin.tipY = railFrame.y + pt.y
        barWin.tipText = label
        barWin.tipVisible = true
    }

    function hideTip() {
        barWin.tipVisible = false
    }

    function wifiIcon() {
        if (!SystemInfoService.netConnected) return "\udb82\udd2d"
        if (SystemInfoService.netType === "ethernet") return "\udb80\ude00"
        const s = SystemInfoService.wifiSignal
        if (s >= 70) return "\udb82\udd28"
        if (s >= 40) return "\udb82\udd25"
        return "\udb82\udd22"
    }

    function volIcon() {
        if (AudioService.muted || AudioService.volumePercent === 0) return "\udb81\udd81"
        if (AudioService.volumePercent >= 65) return "\udb81\udd7e"
        if (AudioService.volumePercent >= 25) return "\udb81\udd80"
        return "\udb81\udd7f"
    }

    function batIcon() {
        if (SystemInfoService.batteryCharging) return "\udb80\udc84"
        const p = SystemInfoService.batteryPercent
        if (p >= 90) return "\udb80\udc79"
        if (p >= 70) return "\udb80\udc81"
        if (p >= 50) return "\udb80\udc7f"
        if (p >= 30) return "\udb80\udc7d"
        return "\udb80\udc7b"
    }

    function resolveAppIcon(appId) {
        if (!appId) return ""
        const low = appId.toLowerCase()
        const entries = DesktopEntries.applications ? DesktopEntries.applications.values : []
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i]
            if (!e || !e.icon) continue
            const idLow = (e.id || "").toLowerCase()
            const clsLow = (e.startupClass || "").toLowerCase()
            const nameLow = (e.name || "").toLowerCase()
            if (idLow === low || idLow === (low + ".desktop") || clsLow === low || nameLow === low || idLow.endsWith("." + low)) {
                return Quickshell.iconPath(e.icon, true)
            }
        }
        return Quickshell.iconPath(appId, true)
    }

    // Reusable sleek vertical-rail icon button
    component RailBtn: Item {
        id: btn
        property string icon: ""
        property string subText: ""
        property int    iconSize: 16
        property real   iconRotation: 0
        property bool   active: false
        property bool   accent: false
        property bool   urgent: false
        property bool   showDot: false
        property bool   dotPulse: false
        property real   meterValue: -1
        property string tooltip: ""

        signal clicked(var mouse)
        signal wheelDelta(int dy)

        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: 32
        Layout.preferredHeight: subText.length > 0 ? 34 : 30

        Rectangle {
            id: bg
            anchors.fill: parent
            radius: 9
            color: {
                if (btn.urgent) return Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.22)
                if (btn.active || btn.accent) return btnMa.containsMouse ? Theme.accentSoft : Theme.accentBg
                return btnMa.containsMouse ? Theme.surfaceHover : "transparent"
            }
            border.color: {
                if (btn.urgent) return Theme.urgent
                if (btn.active || btn.accent) return Theme.accentHi
                return btnMa.containsMouse ? Theme.borderSubtle : "transparent"
            }
            border.width: 1
            scale: btnMa.pressed ? 0.88 : (btnMa.containsMouse ? 1.08 : 1.0)

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

            Column {
                anchors.centerIn: parent
                spacing: 1

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: btn.icon
                    rotation: btn.iconRotation
                    color: {
                        if (btn.urgent) return Theme.urgent
                        if (btn.active || btn.accent || btnMa.containsMouse) return Theme.accentHi
                        return Theme.fgMuted
                    }
                    font.family: Theme.fontMono
                    font.pixelSize: btn.iconSize
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                }

                Text {
                    visible: btn.subText.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: btn.subText
                    color: btn.urgent ? Theme.urgent : (btnMa.containsMouse ? Theme.fg : Theme.fgDim)
                    font.family: Theme.fontMono
                    font.pixelSize: 8
                    font.bold: true
                }
            }

            // Razor-thin micro level meter (used by Volume)
            Rectangle {
                visible: btn.meterValue >= 0
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                anchors.horizontalCenter: parent.horizontalCenter
                width: 18
                height: 2
                radius: 1
                color: Theme.borderSubtle

                Rectangle {
                    width: Math.max(0, Math.min(1, btn.meterValue)) * parent.width
                    height: parent.height
                    radius: 1
                    color: btn.urgent ? Theme.urgent : Theme.accentHi
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }

            // Pulsing unread / live status dot
            Rectangle {
                id: statusDot
                visible: btn.showDot
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 4
                anchors.rightMargin: 4
                width: 6
                height: 6
                radius: 3
                color: btn.urgent ? Theme.urgent : Theme.accentHi

                SequentialAnimation on opacity {
                    running: btn.showDot && btn.dotPulse
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.25; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                }
            }
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onEntered: barWin.showTip(btn, btn.tooltip)
            onExited: barWin.hideTip()
            onClicked: mouse => btn.clicked(mouse)
            onWheel: wheel => btn.wheelDelta(wheel.angleDelta.y)
        }
    }

    // ==================== MAIN VERTICAL OBSIDIAN RAIL ====================
    Rectangle {
        id: railFrame
        x: barWin.hiddenByFullscreen ? -(Config.barWidth + Config.barMargin + 12) : Config.barMargin
        y: Config.barMargin
        width: Config.barWidth
        height: parent.height - Config.barMargin * 2
        opacity: barWin.hiddenByFullscreen ? 0.0 : 1.0
        radius: 10
        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.93)
        border.color: Theme.borderSubtle
        border.width: 1

        Behavior on x       { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

        // Subtle vertical matte gradient sheen
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 9
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.06) }
                GradientStop { position: 0.22; color: "transparent" }
                GradientStop { position: 0.80; color: "transparent" }
                GradientStop { position: 1.0; color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.04) }
            }
        }

        // Top dusty-rose hairline crest (gentle breathing pulse)
        Rectangle {
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: 16
            height: 2
            radius: 1
            color: Theme.accentHi
            opacity: 0.85

            SequentialAnimation on opacity {
                running: !barWin.hiddenByFullscreen
                loops: Animation.Infinite
                NumberAnimation { from: 0.95; to: 0.35; duration: 1800; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.35; to: 0.95; duration: 1800; easing.type: Easing.InOutSine }
            }
        }

        // Bottom dusty-rose hairline crest
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: 16
            height: 2
            radius: 1
            color: Theme.accentSoft
            opacity: 0.7
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 6

            // ==================== TOP: LAUNCHER + WALLPAPERS + OVERVIEW ====================
            RailBtn {
                icon: "\uf303"
                iconSize: 17
                active: ShellState.launcherOpen
                accent: true
                tooltip: "LAUNCHER  [MOD+SPACE]"
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) ShellState.settingsOpen = !ShellState.settingsOpen
                    else ShellState.toggleExclusive("launcherOpen")
                }
            }

            RailBtn {
                icon: "\udb83\ude09"
                iconSize: 16
                active: ShellState.wallpaperOpen
                tooltip: "WALLPAPERS  [MOD+/]"
                onClicked: ShellState.toggleExclusive("wallpaperOpen")
            }

            RailBtn {
                icon: "\udb81\udd70"
                iconSize: 15
                active: NiriService.inOverview
                tooltip: "OVERVIEW  [MOD+TAB]"
                onClicked: NiriService.toggleOverview()
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 18
                Layout.preferredHeight: 1
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                color: Theme.borderSubtle
            }

            // ==================== DIRECTLY BELOW OVERVIEW: WORKSPACES + VISUALIZER ====================
            Item {
                id: wsTrack
                readonly property bool isDots: Config.workspaceStyle === "dots"
                readonly property int  slotH: isDots ? 20 : 32
                readonly property int  slotGap: 6
                readonly property int  wsCount: barWin.screenWorkspaces.length
                readonly property int  focusedIdx: {
                    const list = barWin.screenWorkspaces
                    for (let i = 0; i < list.length; i++) {
                        if (list[i] && list[i].is_focused) return i
                    }
                    return 0
                }

                property int  prevIdx: 0
                property int  jumpDist: 1
                property real stretchPx: 0

                onFocusedIdxChanged: {
                    const dist = Math.abs(focusedIdx - prevIdx)
                    if (dist > 0) {
                        jumpDist = dist
                        stretchPeakAnim.to = Math.min(20, 4 + dist * 4)
                        stretchAnim.restart()
                    }
                    prevIdx = focusedIdx
                }

                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 34
                Layout.preferredHeight: wsCount > 0 ? (wsCount * slotH + (wsCount - 1) * slotGap) : 0

                Behavior on Layout.preferredHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.fill: parent
                    onWheel: wheel => {
                        if (wheel.angleDelta.y > 0) NiriService.focusWorkspaceUp()
                        else if (wheel.angleDelta.y < 0) NiriService.focusWorkspaceDown()
                    }
                }

                // Liquid vertical stretch pulse proportional to jump distance (1->2 subtle, 1->last dramatic)
                SequentialAnimation {
                    id: stretchAnim
                    NumberAnimation {
                        id: stretchPeakAnim
                        target: wsTrack
                        property: "stretchPx"
                        to: 10
                        duration: 95
                        easing.type: Easing.OutQuad
                    }
                    NumberAnimation {
                        target: wsTrack
                        property: "stretchPx"
                        to: 0
                        duration: 185
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.2
                    }
                }

                // Sliding active dusty-rose highlight pill traveling smoothly between ANY two workspaces
                Rectangle {
                    id: activeSlider
                    visible: wsTrack.wsCount > 0
                    readonly property real baseH: wsTrack.isDots ? 22 : wsTrack.slotH
                    readonly property real targetY: wsTrack.focusedIdx * (wsTrack.slotH + wsTrack.slotGap) + (wsTrack.slotH - baseH) / 2

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: wsTrack.isDots ? 10 : 34
                    height: baseH + wsTrack.stretchPx
                    y: targetY
                    transform: Translate { y: -wsTrack.stretchPx / 2 }
                    radius: wsTrack.isDots ? 5 : 9
                    color: wsTrack.isDots ? Theme.accentHi : Theme.accentBg
                    border.color: Theme.accentHi
                    border.width: wsTrack.isDots ? 0 : 1

                    Behavior on y {
                        NumberAnimation {
                            duration: Math.min(340, 190 + wsTrack.jumpDist * 38)
                            easing.type: Easing.OutBack
                            easing.overshoot: 0.65
                        }
                    }
                    Behavior on width  { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color  { ColorAnimation  { duration: 150 } }

                    // Glowing dusty-rose left edge accent tick on the sliding pill
                    Rectangle {
                        visible: !wsTrack.isDots
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: Math.max(10, parent.height - 14)
                        radius: 1
                        color: Theme.accentHi
                    }
                }

                // Soft aura behind active slider in dots mode
                Rectangle {
                    visible: wsTrack.wsCount > 0 && wsTrack.isDots
                    anchors.centerIn: activeSlider
                    width: activeSlider.width + 8
                    height: activeSlider.height + 8
                    radius: width / 2
                    color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.22)
                }

                // Workspace buttons (bigger, containerless, sitting directly in the rail)
                Column {
                    id: wsCol
                    anchors.fill: parent
                    spacing: wsTrack.slotGap

                    Repeater {
                        model: barWin.screenWorkspaces
                        delegate: Item {
                            id: wsItem
                            required property var modelData
                            readonly property bool isFocused: !!modelData.is_focused
                            readonly property bool isUrgent: !!modelData.is_urgent
                            readonly property bool hasWin: NiriService.workspaceHasWindows(modelData.id)
                            readonly property bool isDots: wsTrack.isDots

                            width: 34
                            height: wsTrack.slotH

                            // Subtle surface tile for inactive workspaces (focused uses activeSlider underneath)
                            Rectangle {
                                id: pillBody
                                anchors.centerIn: parent
                                width: wsItem.isDots
                                    ? (wsItem.isFocused ? 8 : (wsItem.hasWin ? 8 : 5))
                                    : 34
                                height: wsItem.isDots
                                    ? (wsItem.isFocused ? 20 : (wsItem.hasWin ? 8 : 5))
                                    : wsTrack.slotH
                                radius: wsItem.isDots ? width / 2 : 9

                                color: {
                                    if (wsItem.isFocused) return "transparent"
                                    if (wsItem.isUrgent) return Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.25)
                                    if (wsMa.containsMouse) return wsItem.isDots ? Theme.fgMuted : Theme.surfaceHover
                                    return wsItem.hasWin
                                        ? (wsItem.isDots ? Theme.fgDim : Theme.surfaceAlt)
                                        : (wsItem.isDots ? Theme.border : "transparent")
                                }
                                border.color: {
                                    if (wsItem.isFocused || wsItem.isDots) return "transparent"
                                    if (wsItem.isUrgent) return Theme.urgent
                                    if (wsMa.containsMouse) return Theme.border
                                    return wsItem.hasWin ? Theme.borderSubtle : "transparent"
                                }
                                border.width: !wsItem.isDots && !wsItem.isFocused && (wsItem.hasWin || wsItem.isUrgent || wsMa.containsMouse) ? 1 : 0
                                scale: wsMa.pressed ? 0.88 : (wsMa.containsMouse && !wsItem.isFocused ? 1.06 : 1.0)

                                Behavior on width  { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Behavior on color  { ColorAnimation  { duration: 140 } }
                                Behavior on border.color { ColorAnimation { duration: 140 } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                                Text {
                                    visible: !wsItem.isDots
                                    anchors.centerIn: parent
                                    text: NiriService.workspaceLabel(wsItem.modelData)
                                    color: wsItem.isUrgent
                                        ? Theme.urgent
                                        : (wsItem.isFocused ? Theme.accentHi : (wsItem.hasWin ? Theme.fg : Theme.fgDim))
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                    font.bold: wsItem.isFocused
                                    scale: wsItem.isFocused ? 1.06 : 1.0

                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                                }
                            }

                            MouseArea {
                                id: wsMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    const idx = wsItem.modelData.idx || 1
                                    const nm = wsItem.modelData.name ? (" · " + wsItem.modelData.name) : ""
                                    barWin.showTip(wsItem, "WS " + idx + nm)
                                }
                                onExited: barWin.hideTip()
                                onClicked: NiriService.focusWorkspace(wsItem.modelData.id)
                            }
                        }
                    }
                }
            }

            // ==================== VERTICAL REAL-TIME AUDIO VISUALIZER ====================
            Rectangle {
                id: vizCard
                visible: Config.showVisualizer
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 34
                Layout.preferredHeight: 96
                Layout.topMargin: 4
                radius: 10
                color: vizMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                border.color: VisualizerService.active
                    ? Theme.accentSoft
                    : (vizMa.containsMouse ? Theme.border : Theme.borderSubtle)
                border.width: 1
                scale: vizMa.pressed ? 0.95 : (vizMa.containsMouse ? 1.04 : 1.0)

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 220 } }
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: VisualizerService.bandCount
                        delegate: Rectangle {
                            id: vBar
                            required property int index
                            readonly property real level: (VisualizerService.bars && VisualizerService.bars[index] !== undefined)
                                ? VisualizerService.bars[index]
                                : 0.0

                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.round(4 + level * 20)
                            height: 2
                            radius: 1
                            color: {
                                if (level < 0.03) return Theme.border
                                if (level > 0.84) return Theme.fg
                                if (level > 0.35) return Theme.accentHi
                                return Theme.accent
                            }
                            opacity: level < 0.03 ? 0.55 : 1.0

                            Behavior on width { NumberAnimation { duration: 55; easing.type: Easing.OutQuad } }
                            Behavior on color { ColorAnimation { duration: 90 } }
                        }
                    }
                }

                MouseArea {
                    id: vizMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: barWin.showTip(vizCard, VisualizerService.active ? "AUDIO · LIVE" : "AUDIO · IDLE")
                    onExited: barWin.hideTip()
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) ShellState.toggleExclusive("dashboardOpen")
                        else if (MediaService.hasPlayer) MediaService.togglePlaying()
                        else AudioService.toggleMute()
                    }
                    onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                }
            }

            // ==================== CENTER: ACTIVE WINDOW INDICATOR ====================
            Item { Layout.fillHeight: true }

            Rectangle {
                id: activeWinPill
                readonly property var win: NiriService.activeWindow
                readonly property bool hasWin: win !== null
                readonly property string appId: win ? (win.app_id || "") : ""
                readonly property string shortLabel: {
                    if (!win) return ""
                    const raw = (win.app_id || win.title || "").trim()
                    if (!raw) return ""
                    // Strip reverse-DNS prefix like org.gnome.Nautilus -> Nautilus
                    const segs = raw.split(".")
                    const clean = segs.length > 1 ? segs[segs.length - 1] : raw
                    return clean.toUpperCase()
                }
                readonly property string fullTitle: {
                    if (!win) return ""
                    const t = (win.title || win.app_id || "").trim()
                    return t.length > 36 ? (t.slice(0, 35) + "…") : t
                }
                readonly property string iconSrc: barWin.resolveAppIcon(appId)

                onWinChanged: {
                    if (hasWin) winSwapAnim.restart()
                }

                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 34
                Layout.preferredHeight: hasWin
                    ? Math.min(148, Math.max(58, vTitleMetric.implicitWidth + 42))
                    : 0
                radius: 10
                color: awMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                border.color: awMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                border.width: hasWin ? 1 : 0
                opacity: hasWin ? 1.0 : 0.0
                visible: opacity > 0.01
                clip: true
                scale: awMa.pressed ? 0.94 : (awMa.containsMouse ? 1.04 : 1.0)

                Behavior on Layout.preferredHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 130 } }
                Behavior on border.color { ColorAnimation { duration: 130 } }
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                SequentialAnimation {
                    id: winSwapAnim
                    NumberAnimation { target: winContent; property: "opacity"; to: 0.45; duration: 70; easing.type: Easing.OutQuad }
                    NumberAnimation { target: winContent; property: "opacity"; to: 1.0;  duration: 150; easing.type: Easing.OutCubic }
                }

                // Hidden metric helper for exact vertical rotated text height
                Text {
                    id: vTitleMetric
                    visible: false
                    text: activeWinPill.shortLabel
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                // Top dusty-rose live focus indicator dot
                Rectangle {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 5
                    width: 4
                    height: 4
                    radius: 2
                    color: Theme.accentHi
                }

                Column {
                    id: winContent
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 2
                    spacing: 6

                    // App icon (real icon or crisp fallback glyph)
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 18
                        height: 18

                        Image {
                            id: awIconImg
                            anchors.fill: parent
                            source: activeWinPill.iconSrc
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: awIconImg.status !== Image.Ready
                            text: activeWinPill.shortLabel.slice(0, 1) || "◈"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }

                    // Crisp vertically rotated app name
                    Item {
                        id: vTextSlot
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 18
                        height: Math.min(104, Math.max(18, vTitleMetric.implicitWidth + 4))

                        Text {
                            anchors.centerIn: parent
                            width: vTextSlot.height
                            rotation: -90
                            horizontalAlignment: Text.AlignHCenter
                            text: activeWinPill.shortLabel
                            color: awMa.containsMouse ? Theme.fg : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.8
                            elide: Text.ElideRight
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                    }
                }

                MouseArea {
                    id: awMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: barWin.showTip(activeWinPill, activeWinPill.fullTitle)
                    onExited: barWin.hideTip()
                    onClicked: NiriService.toggleOverview()
                }
            }

            Item { Layout.fillHeight: true }

            // ==================== SYSTEM TRAY ARROW TOGGLE (OPENS DRAWER TO RIGHT) ====================
            RailBtn {
                id: trayToggleBtn
                visible: SystemTray.items.values.length > 0
                icon: "\udb80\udd42"
                iconRotation: barWin.trayOpen ? 180 : 0
                iconSize: 16
                active: barWin.trayOpen
                tooltip: barWin.trayOpen ? "" : ("TRAY · " + SystemTray.items.values.length + " APPS")
                onClicked: {
                    const pt = trayToggleBtn.mapToItem(railFrame, 0, trayToggleBtn.height / 2)
                    barWin.trayY = railFrame.y + pt.y
                    barWin.trayOpen = !barWin.trayOpen
                    if (barWin.trayOpen) barWin.hideTip()
                }
            }

            // ==================== STACKED VERTICAL CLOCK (OPENS DASHBOARD) ====================
            Rectangle {
                id: clockCard
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 34
                Layout.preferredHeight: 58
                radius: 10
                color: ShellState.dashboardOpen ? Theme.accentBg : (clkMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                border.color: ShellState.dashboardOpen ? Theme.accentHi : (clkMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle)
                border.width: 1
                scale: clkMa.pressed ? 0.94 : (clkMa.containsMouse ? 1.05 : 1.0)

                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                Column {
                    anchors.centerIn: parent
                    spacing: 1

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: SystemInfoService.hourStr
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        font.bold: true
                    }

                    // Live 1Hz dusty-rose heartbeat divider between HH and MM
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 12
                        height: 1
                        color: Theme.accentHi
                        SequentialAnimation on opacity {
                            running: !barWin.hiddenByFullscreen
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.9; to: 0.15; duration: 500; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.15; to: 0.9; duration: 500; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        id: minText
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: SystemInfoService.minStr
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        font.bold: true

                        onTextChanged: minTickAnim.restart()
                        SequentialAnimation {
                            id: minTickAnim
                            NumberAnimation { target: minText; property: "scale"; to: 1.18; duration: 100; easing.type: Easing.OutCubic }
                            NumberAnimation { target: minText; property: "scale"; to: 1.0;  duration: 160; easing.type: Easing.OutBack }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: SystemInfoService.ampmStr
                        color: Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 8
                        font.bold: true
                    }
                }

                MouseArea {
                    id: clkMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: barWin.showTip(clockCard, SystemInfoService.dateStr + " · OVERVIEW")
                    onExited: barWin.hideTip()
                    onClicked: ShellState.toggleExclusive("dashboardOpen")
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 18
                Layout.preferredHeight: 1
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                color: Theme.borderSubtle
            }

            // ==================== BOTTOM: UNIFIED STATUS CLUSTER (PER-ICON HOVER POPUPS) ====================
            Rectangle {
                id: statusCluster
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 34
                Layout.preferredHeight: scCol.implicitHeight + 12
                radius: 10
                color: ShellState.controlCenterOpen ? Theme.accentBg : Theme.surfaceAlt
                border.color: ShellState.controlCenterOpen ? Theme.accentHi : Theme.borderSubtle
                border.width: 1

                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                // Right-edge glowing dusty-rose bridge indicator grows smoothly when ControlCenter is open
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2
                    height: ShellState.controlCenterOpen ? (parent.height - 22) : 0
                    radius: 1
                    color: Theme.accentHi
                    opacity: ShellState.controlCenterOpen ? 1.0 : 0.0
                    Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }

                Column {
                    id: scCol
                    anchors.centerIn: parent
                    spacing: 4

                    // 1. Wi-Fi / Ethernet slot
                    Item {
                        id: wifiSlot
                        readonly property bool hov: barWin.hoveredStatusKind === "wifi"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 28
                        height: 24
                        scale: wifiSlotMa.pressed ? 0.88 : (hov ? 1.15 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

                        Text {
                            anchors.centerIn: parent
                            text: barWin.wifiIcon()
                            color: SystemInfoService.netConnected ? Theme.accentHi : Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 15
                            Behavior on color { ColorAnimation { duration: 160 } }
                        }

                        MouseArea {
                            id: wifiSlotMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: barWin.enterStatusIcon(wifiSlot, "wifi")
                            onExited: barWin.leaveStatusIcon()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) SystemInfoService.toggleWifi()
                                else ShellState.openControlCenter("wifi")
                            }
                            onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                        }
                    }

                    // 2. Bluetooth slot
                    Item {
                        id: btSlot
                        readonly property bool hov: barWin.hoveredStatusKind === "bt"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 28
                        height: 24
                        scale: btSlotMa.pressed ? 0.88 : (hov ? 1.15 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

                        Text {
                            anchors.centerIn: parent
                            text: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
                            color: SystemInfoService.btEnabled ? Theme.accentHi : Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 15
                            Behavior on color { ColorAnimation { duration: 160 } }
                        }

                        MouseArea {
                            id: btSlotMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: barWin.enterStatusIcon(btSlot, "bt")
                            onExited: barWin.leaveStatusIcon()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) SystemInfoService.toggleBluetooth()
                                else ShellState.openControlCenter("bluetooth")
                            }
                            onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                        }
                    }

                    // 3. Volume + razor-thin rose level bar slot
                    Item {
                        id: volSlot
                        readonly property bool hov: barWin.hoveredStatusKind === "vol"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 28
                        height: 28
                        scale: volSlotMa.pressed ? 0.88 : (hov ? 1.15 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: barWin.volIcon()
                                color: AudioService.muted ? Theme.urgent : Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                                Behavior on color { ColorAnimation { duration: 160 } }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 18
                                height: 2
                                radius: 1
                                color: Theme.borderSubtle

                                Rectangle {
                                    width: Math.max(0, Math.min(1, AudioService.muted ? 0 : AudioService.volume)) * parent.width
                                    height: parent.height
                                    radius: 1
                                    color: AudioService.muted ? Theme.urgent : Theme.accentHi
                                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                }
                            }
                        }

                        MouseArea {
                            id: volSlotMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: barWin.enterStatusIcon(volSlot, "vol")
                            onExited: barWin.leaveStatusIcon()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) AudioService.toggleMute()
                                else ShellState.openControlCenter("main")
                            }
                            onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                        }
                    }

                    // 4. Battery + micro percent slot
                    Item {
                        id: batSlot
                        visible: SystemInfoService.hasBattery
                        readonly property bool hov: barWin.hoveredStatusKind === "bat"
                        readonly property bool lowBat: !SystemInfoService.batteryCharging && SystemInfoService.batteryPercent <= 20
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 28
                        height: 30
                        scale: batSlotMa.pressed ? 0.88 : (hov ? 1.15 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: barWin.batIcon()
                                color: batSlot.lowBat
                                    ? Theme.urgent
                                    : (SystemInfoService.batteryCharging ? Theme.accentHi : Theme.fgMuted)
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: String(SystemInfoService.batteryPercent)
                                color: batSlot.lowBat ? Theme.urgent : Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: batSlotMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: barWin.enterStatusIcon(batSlot, "bat")
                            onExited: barWin.leaveStatusIcon()
                            onClicked: ShellState.openControlCenter("main")
                            onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                        }
                    }

                    // 5. Notification Bell + pulsing unread dot slot
                    Item {
                        id: bellSlot
                        readonly property bool hov: barWin.hoveredStatusKind === "bell"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 28
                        height: 24
                        scale: bellSlotMa.pressed ? 0.88 : (hov ? 1.15 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

                        Item {
                            anchors.centerIn: parent
                            width: 22
                            height: 18

                            Text {
                                anchors.centerIn: parent
                                text: Config.dndEnabled ? "\udb80\udc9b" : "\udb80\udc9a"
                                color: ShellState.controlCenterOpen
                                    ? Theme.accentHi
                                    : (NotificationService.count > 0 ? Theme.fg : Theme.fgMuted)
                                font.family: Theme.fontMono
                                font.pixelSize: 15
                            }

                            Rectangle {
                                visible: NotificationService.count > 0 && !Config.dndEnabled
                                anchors.top: parent.top
                                anchors.right: parent.right
                                width: 6
                                height: 6
                                radius: 3
                                color: Theme.accentHi

                                SequentialAnimation on opacity {
                                    running: NotificationService.count > 0 && !Config.dndEnabled
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 0.25; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.25; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                                }
                            }
                        }

                        MouseArea {
                            id: bellSlotMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: barWin.enterStatusIcon(bellSlot, "bell")
                            onExited: barWin.leaveStatusIcon()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    Config.dndEnabled = !Config.dndEnabled
                                    Config.save()
                                } else {
                                    ShellState.openControlCenter("main")
                                }
                            }
                            onWheel: wheel => AudioService.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                        }
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 18
                Layout.preferredHeight: 1
                Layout.topMargin: 1
                Layout.bottomMargin: 1
                color: Theme.borderSubtle
            }

            RailBtn {
                icon: "\udb81\udc25"
                iconSize: 15
                active: ShellState.powerMenuOpen
                tooltip: "POWER  [MOD+SHIFT+Q]"
                onClicked: ShellState.toggleExclusive("powerMenuOpen")
            }
        }
    }

    // ==================== SLIDE-OUT SYSTEM TRAY DRAWER (TO RIGHT OF ARROW) ====================
    HudCard {
        id: trayPopup
        readonly property bool shown: barWin.trayOpen && SystemTray.items.values.length > 0
        x: railFrame.x + railFrame.width + (shown ? 8 : 0)
        y: Math.max(12, Math.min(barWin.height - height - 12, barWin.trayY - height / 2))
        width: trayPopRow.implicitWidth + 16
        height: 40
        radius: 10
        showCorners: false
        surfaceOpacity: 0.96
        opacity: shown ? 1.0 : 0.0
        scale: shown ? 1.0 : 0.92
        visible: opacity > 0.01

        Behavior on x       { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on scale   { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }

        // Left dusty-rose micro-accent edge linking visually to the rail arrow
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 16
            radius: 1
            color: Theme.accentHi
        }

        Row {
            id: trayPopRow
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: SystemTray.items
                delegate: Rectangle {
                    id: trayTile
                    required property var modelData
                    width: 28
                    height: 28
                    radius: 7
                    color: tMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                    border.color: tMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                    border.width: 1
                    scale: tMa.pressed ? 0.88 : (tMa.containsMouse ? 1.08 : 1.0)

                    Behavior on color { ColorAnimation { duration: 110 } }
                    Behavior on border.color { ColorAnimation { duration: 110 } }
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: trayTile.modelData.icon || ""
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    MouseArea {
                        id: tMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton || (trayTile.modelData.onlyMenu && trayTile.modelData.hasMenu)) {
                                if (trayTile.modelData.hasMenu) {
                                    if (trayMenu.open && trayMenu.menuHandle === trayTile.modelData.menu) {
                                        trayMenu.closeMenu()
                                    } else {
                                        trayMenu.openMenu(trayTile.modelData.menu, trayPopup.x, trayPopup.y, trayPopup.height)
                                    }
                                } else {
                                    trayTile.modelData.secondaryActivate()
                                }
                            } else {
                                trayMenu.closeMenu()
                                trayTile.modelData.activate()
                            }
                        }
                    }
                }
            }
        }
    }

    TrayMenu {
        id: trayMenu
        screen: barWin.screen
    }

    // ==================== INTERACTIVE PER-ICON STATUS MINI HOVER POPUP ====================
    HudCard {
        id: statusHoverPopup
        readonly property bool shown: barWin.hoveredStatusKind !== "" && !ShellState.anyPopupOpen && !barWin.hiddenByFullscreen
        readonly property string kind: barWin.hoveredStatusKind
        readonly property int targetH: {
            if (kind === "wifi") return 98
            if (kind === "bt")   return 98
            if (kind === "vol")  return 98
            if (kind === "bat")  return 92
            if (kind === "bell") return NotificationService.count > 0 ? 128 : 94
            return 96
        }

        x: railFrame.x + railFrame.width + (shown ? 8 : 0)
        y: Math.max(12, Math.min(barWin.height - height - (Config.barMargin + 4), barWin.hoveredStatusY - height / 2))
        width: 236
        height: targetH
        radius: 10
        showCorners: false
        surfaceOpacity: 0.96
        opacity: shown ? 1.0 : 0.0
        scale: shown ? 1.0 : 0.93
        transformOrigin: Item.Left
        visible: opacity > 0.01
        clip: true

        Behavior on x       { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on y       { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on height  { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }

        // Left-edge dusty-rose pointer tracking the exact hovered icon Y
        Rectangle {
            anchors.left: parent.left
            y: Math.max(10, Math.min(parent.height - height - 10, barWin.hoveredStatusY - statusHoverPopup.y - height / 2))
            width: 2
            height: 18
            radius: 1
            color: Theme.accentHi
            Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }

        // Hover catcher keeps popup alive while interacting with sliders/toggles inside it
        HoverHandler {
            id: popupHover
            onHoveredChanged: {
                barWin.statusPopupHovered = popupHover.hovered
                if (popupHover.hovered) statusHoverCloseTimer.stop()
                else statusHoverCloseTimer.restart()
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (statusHoverPopup.kind === "vol") {
                    AudioService.stepVolume(event.angleDelta.y > 0 ? 0.05 : -0.05)
                }
            }
        }

        Item {
            id: statusPaneStage
            anchors.fill: parent
            anchors.margins: 12

            property real slideY: 0
            transform: Translate { y: statusPaneStage.slideY }

            ParallelAnimation {
                id: statusPaneSwapAnim
                NumberAnimation { target: statusPaneStage; property: "slideY";  from: 6;    to: 0;   duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { target: statusPaneStage; property: "opacity"; from: 0.35; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
            }

            // -------------------- 1. WI-FI MINI POPUP --------------------
            ColumnLayout {
                visible: statusHoverPopup.kind === "wifi"
                anchors.fill: parent
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: barWin.wifiIcon()
                        color: SystemInfoService.netConnected ? Theme.accentHi : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        text: SystemInfoService.netType === "ethernet" ? "ETHERNET" : "WI-FI"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.9
                    }
                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: wfTogTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: SystemInfoService.wifiEnabled
                            ? (wfTogMa.containsMouse ? Theme.accent : Theme.accentBg)
                            : (wfTogMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                        border.color: SystemInfoService.wifiEnabled ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: wfTogTxt
                            anchors.centerIn: parent
                            text: SystemInfoService.wifiEnabled ? "ON" : "OFF"
                            color: SystemInfoService.wifiEnabled ? (wfTogMa.containsMouse ? Theme.bg : Theme.accentHi) : Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: wfTogMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: SystemInfoService.toggleWifi()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: SystemInfoService.netConnected
                            ? SystemInfoService.netName
                            : (SystemInfoService.wifiEnabled ? "Not connected" : "Radio disabled")
                        color: SystemInfoService.netConnected ? Theme.fg : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.bold: SystemInfoService.netConnected
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: SystemInfoService.netConnected && SystemInfoService.netType === "wifi"
                        text: SystemInfoService.wifiSignal + "%"
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    Rectangle {
                        visible: SystemInfoService.netConnected && SystemInfoService.netType === "wifi"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: Theme.borderSubtle
                        Rectangle {
                            width: Math.max(0, Math.min(1, SystemInfoService.wifiSignal / 100.0)) * parent.width
                            height: parent.height
                            radius: 2
                            color: Theme.accentHi
                        }
                    }
                    Item { visible: !(SystemInfoService.netConnected && SystemInfoService.netType === "wifi"); Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: wfOpenTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: wfOpenMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                        border.color: wfOpenMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: wfOpenTxt
                            anchors.centerIn: parent
                            text: "NETWORKS ›"
                            color: wfOpenMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: wfOpenMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                barWin.hoveredStatusKind = ""
                                ShellState.openControlCenter("wifi")
                            }
                        }
                    }
                }
            }

            // -------------------- 2. BLUETOOTH MINI POPUP --------------------
            ColumnLayout {
                visible: statusHoverPopup.kind === "bt"
                anchors.fill: parent
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
                        color: SystemInfoService.btEnabled ? Theme.accentHi : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        text: "BLUETOOTH"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.9
                    }
                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: btTogTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: SystemInfoService.btEnabled
                            ? (btTogMa.containsMouse ? Theme.accent : Theme.accentBg)
                            : (btTogMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                        border.color: SystemInfoService.btEnabled ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: btTogTxt
                            anchors.centerIn: parent
                            text: SystemInfoService.btEnabled ? "ON" : "OFF"
                            color: SystemInfoService.btEnabled ? (btTogMa.containsMouse ? Theme.bg : Theme.accentHi) : Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: btTogMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: SystemInfoService.toggleBluetooth()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        visible: barWin.connectedBtDevice !== null
                        text: barWin.connectedBtDevice ? SystemInfoService.btDeviceIcon(barWin.connectedBtDevice) : ""
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                    }
                    Text {
                        Layout.fillWidth: true
                        text: !SystemInfoService.btEnabled
                            ? "Adapter disabled"
                            : (barWin.connectedBtDevice ? (barWin.connectedBtDevice.name || barWin.connectedBtDevice.address) : "No device connected")
                        color: barWin.connectedBtDevice ? Theme.fg : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.bold: barWin.connectedBtDevice !== null
                        elide: Text.ElideRight
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: SystemInfoService.btDevices.length + " PAIRED"
                        color: Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredWidth: btOpenTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: btOpenMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                        border.color: btOpenMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: btOpenTxt
                            anchors.centerIn: parent
                            text: "DEVICES ›"
                            color: btOpenMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: btOpenMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                barWin.hoveredStatusKind = ""
                                ShellState.openControlCenter("bluetooth")
                            }
                        }
                    }
                }
            }

            // -------------------- 3. VOLUME MINI POPUP --------------------
            ColumnLayout {
                visible: statusHoverPopup.kind === "vol"
                anchors.fill: parent
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: barWin.volIcon()
                        color: AudioService.muted ? Theme.urgent : Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        text: "VOLUME"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.9
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: AudioService.muted ? "MUTED" : (AudioService.volumePercent + "%")
                        color: AudioService.muted ? Theme.urgent : Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                HudSlider {
                    Layout.fillWidth: true
                    value: AudioService.muted ? 0 : Math.min(1.0, AudioService.volume)
                    muted: AudioService.muted
                    onMoved: v => AudioService.setVolume(v)
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.preferredWidth: volMuteTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: AudioService.muted
                            ? Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.2)
                            : (volMuteMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                        border.color: AudioService.muted ? Theme.urgent : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: volMuteTxt
                            anchors.centerIn: parent
                            text: AudioService.muted ? "UNMUTE" : "MUTE"
                            color: AudioService.muted ? Theme.urgent : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: volMuteMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AudioService.toggleMute()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: volMixTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: volMixMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                        border.color: volMixMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: volMixTxt
                            anchors.centerIn: parent
                            text: "MIXER ›"
                            color: volMixMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: volMixMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                barWin.hoveredStatusKind = ""
                                ShellState.openControlCenter("main")
                            }
                        }
                    }
                }
            }

            // -------------------- 4. BATTERY MINI POPUP --------------------
            ColumnLayout {
                id: batPane
                visible: statusHoverPopup.kind === "bat"
                anchors.fill: parent
                spacing: 7

                readonly property bool lowBat: !SystemInfoService.batteryCharging && SystemInfoService.batteryPercent <= 20

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: barWin.batIcon()
                        color: batPane.lowBat ? Theme.urgent : (SystemInfoService.batteryCharging ? Theme.accentHi : Theme.fgMuted)
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        text: "BATTERY"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.9
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: SystemInfoService.batteryPercent + "%"
                        color: batPane.lowBat ? Theme.urgent : Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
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
                        width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(1, SystemInfoService.batteryPercent / 100.0)))
                        color: batPane.lowBat ? Theme.urgent : Theme.accentHi
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: SystemInfoService.batteryCharging
                            ? (SystemInfoService.batteryPercent >= 99 ? "FULL · AC POWER" : "CHARGING · AC POWER")
                            : (batPane.lowBat ? "LOW BATTERY" : "DISCHARGING")
                        color: batPane.lowBat ? Theme.urgent : (SystemInfoService.batteryCharging ? Theme.accentHi : Theme.fgDim)
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                    }
                    Item { Layout.fillWidth: true }
                }
            }

            // -------------------- 5. NOTIFICATIONS / BELL MINI POPUP --------------------
            ColumnLayout {
                id: bellPane
                visible: statusHoverPopup.kind === "bell"
                anchors.fill: parent
                spacing: 6

                readonly property var latestNotif: NotificationService.notifications.length > 0
                    ? NotificationService.notifications[0]
                    : null

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: Config.dndEnabled ? "\udb80\udc9b" : "\udb80\udc9a"
                        color: Config.dndEnabled || NotificationService.count > 0 ? Theme.accentHi : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                    }
                    Text {
                        text: "ALERTS"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.9
                    }
                    Rectangle {
                        visible: NotificationService.count > 0
                        Layout.preferredWidth: Math.max(18, bellCntTxt.implicitWidth + 8)
                        Layout.preferredHeight: 16
                        radius: 8
                        color: Theme.accentBg
                        border.color: Theme.accentSoft
                        border.width: 1
                        Text {
                            id: bellCntTxt
                            anchors.centerIn: parent
                            text: String(NotificationService.count)
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: dndMiniTxt.implicitWidth + 12
                        Layout.preferredHeight: 20
                        radius: 6
                        color: Config.dndEnabled
                            ? (dndMiniMa.containsMouse ? Theme.accent : Theme.accentBg)
                            : (dndMiniMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                        border.color: Config.dndEnabled ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: dndMiniTxt
                            anchors.centerIn: parent
                            text: Config.dndEnabled ? "DND ON" : "DND"
                            color: Config.dndEnabled ? (dndMiniMa.containsMouse ? Theme.bg : Theme.accentHi) : Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: dndMiniMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.dndEnabled = !Config.dndEnabled
                                Config.save()
                            }
                        }
                    }
                }

                // Latest notification preview OR clean empty message
                Rectangle {
                    visible: bellPane.latestNotif !== null
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 7
                    color: Theme.surfaceAlt
                    border.color: Theme.borderSubtle
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 5
                        anchors.bottomMargin: 5
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: bellPane.latestNotif
                                    ? (bellPane.latestNotif.appName || "SYSTEM").toUpperCase()
                                    : ""
                                color: Theme.accentHi
                                font.family: Theme.fontMono
                                font.pixelSize: 8
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: bellPane.latestNotif
                                    ? (bellPane.latestNotif.timeStr || "")
                                    : ""
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 8
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                const n = bellPane.latestNotif
                                if (!n) return ""
                                return n.summary || n.body || "Notification"
                            }
                            color: Theme.fg
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    visible: bellPane.latestNotif === null
                    Layout.fillWidth: true
                    text: Config.dndEnabled ? "Do Not Disturb active" : "No unread notifications"
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        visible: NotificationService.count > 0
                        Layout.preferredWidth: clrMiniTxt.implicitWidth + 12
                        Layout.preferredHeight: 20
                        radius: 6
                        color: clrMiniMa.containsMouse ? Theme.accentBg : Theme.surfaceAlt
                        border.color: clrMiniMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: clrMiniTxt
                            anchors.centerIn: parent
                            text: "CLEAR"
                            color: clrMiniMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: clrMiniMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NotificationService.flushAll()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: openAllTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 6
                        color: openAllMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                        border.color: openAllMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                        border.width: 1
                        Text {
                            id: openAllTxt
                            anchors.centerIn: parent
                            text: "OPEN ALL ›"
                            color: openAllMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: openAllMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                barWin.hoveredStatusKind = ""
                                ShellState.openControlCenter("main")
                            }
                        }
                    }
                }
            }
        }
    }

    // ==================== ANIMATED SLIDE-OUT HUD TOOLTIP ====================
    HudCard {
        id: tipCard
        x: railFrame.x + railFrame.width + (barWin.tipVisible ? 10 : 2)
        y: Math.max(12, Math.min(barWin.height - height - 12, barWin.tipY - height / 2))
        width: tipRow.implicitWidth + 20
        height: 26
        radius: 7
        showCorners: false
        surfaceOpacity: 0.96
        opacity: (barWin.tipVisible && barWin.tipText.length > 0 && !statusHoverPopup.shown && !(trayPopup.shown && Math.abs(barWin.tipY - barWin.trayY) < 34)) ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on x       { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on y       { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on width   { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 120 } }

        Row {
            id: tipRow
            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 5
                height: 5
                radius: 3
                color: Theme.accentHi
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: barWin.tipText
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.6
            }
        }
    }
}
