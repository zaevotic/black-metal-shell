import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.components

Scope {
    id: ccScope

    PanelWindow {
        id: ccWin

        readonly property bool open: ShellState.controlCenterOpen
        property string activePane: "main"   // "main" | "wifi" | "bluetooth"

        onActivePaneChanged: {
            if (open) {
                paneSlideAnim.fromX = activePane === "main" ? -18 : 18
                paneSlideAnim.restart()
            }
        }

        onOpenChanged: {
            if (open) {
                activePane = ShellState.controlCenterPane || "main"
                if (activePane === "wifi") SystemInfoService.scanWifi(false)
            } else {
                activePane = "main"
                ShellState.controlCenterPane = "main"
                SystemInfoService.stopBtScan()
                SystemInfoService.wifiNeedPasswordSsid = ""
                SystemInfoService.wifiStatusMsg = ""
            }
        }

        Connections {
            target: ShellState
            function onControlCenterPaneChanged() {
                if (ccWin.open) {
                    ccWin.activePane = ShellState.controlCenterPane || "main"
                    if (ccWin.activePane === "wifi") SystemInfoService.scanWifi(false)
                }
            }
        }

        // Smooth morph progress (0 = retracted into bottom-left status cluster, 1 = expanded panel)
        property real animProgress: open ? 1.0 : 0.0
        Behavior on animProgress {
            NumberAnimation {
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "transparent"
        visible: open || animProgress > 0.01

        WlrLayershell.namespace: "black-metal-controlcenter"
        WlrLayershell.layer: WlrLayer.Overlay
        // Exclusive focus while typing a Wi-Fi password so keystrokes stay inside the input box
        WlrLayershell.keyboardFocus: !open
            ? WlrKeyboardFocus.None
            : ((activePane === "wifi" && SystemInfoService.wifiNeedPasswordSsid.length > 0)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.OnDemand)
        exclusionMode: ExclusionMode.Ignore

        Shortcut {
            enabled: ccWin.open
            sequence: "Escape"
            onActivated: {
                if (ccWin.activePane !== "main") {
                    ccWin.activePane = "main"
                    SystemInfoService.stopBtScan()
                    SystemInfoService.wifiNeedPasswordSsid = ""
                } else {
                    ShellState.controlCenterOpen = false
                }
            }
        }

        // Transparent click-outside catcher (no screen dim / blur isolation)
        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.controlCenterOpen = false
        }

        // Reusable modern Nerd Font quick-toggle tile (supports split icon-toggle + detail arrow)
        component ToggleTile: Rectangle {
            id: tile
            property string icon: ""
            property string label: ""
            property string sub: ""
            property bool   active: false
            property bool   urgent: false
            property bool   hasDetail: false
            signal clicked()
            signal detailClicked()

            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 8
            color: {
                if (urgent) return Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.18)
                if (active) return tMa.containsMouse ? Theme.accentSoft : Theme.accentBg
                return tMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
            }
            border.color: {
                if (urgent) return Theme.urgent
                if (active) return Theme.accentHi
                return tMa.containsMouse ? Theme.border : Theme.borderSubtle
            }
            border.width: 1
            scale: tMa.pressed ? 0.96 : 1.0

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }
            Behavior on scale { NumberAnimation { duration: 90 } }

            MouseArea {
                id: tMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (tile.hasDetail && mouse.button === Qt.LeftButton) tile.detailClicked()
                    else tile.clicked()
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 7
                    color: Theme.bg
                    border.color: tile.urgent ? Theme.urgent : (tile.active ? Theme.accentSoft : Theme.borderSubtle)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: tile.icon
                        color: tile.urgent ? Theme.urgent : (tile.active ? Theme.accentHi : Theme.fgDim)
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: tile.label
                        color: tile.active ? Theme.fg : Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: tile.sub
                        color: tile.urgent ? Theme.urgent : (tile.active ? Theme.accentHi : Theme.fgDim)
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }

                Text {
                    visible: tile.hasDetail
                    text: "\udb80\udd42"
                    color: tMa.containsMouse ? Theme.accentHi : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 13
                }
            }
        }

        // Morphs smoothly outward to the right directly from the bottom-left status cluster
        HudCard {
            id: ccCard
            readonly property real targetW: 396
            readonly property real targetH: Math.min(640, ccWin.height - (Config.showMediaInBar ? 48 : 24))
            readonly property real startW: 38
            readonly property real startH: 186
            readonly property real p: ccWin.animProgress

            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: Config.barWidth + Config.barMargin + (Config.barMargin * p)
            anchors.bottomMargin: Config.barMargin + (44 * (1.0 - p))

            width: startW + (targetW - startW) * p
            height: startH + (targetH - startH) * p
            opacity: Math.min(1.0, p * 2.4)
            clip: true

            showCorners: true
            cornerLen: 14
            surfaceOpacity: 0.96

            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 58
                width: 2
                height: 84
                radius: 1
                color: Theme.accentHi
                opacity: ccCard.p
            }

            MouseArea { anchors.fill: parent }

            Item {
                id: paneStage
                width: ccCard.targetW
                height: ccCard.targetH
                opacity: Math.max(0.0, Math.min(1.0, (ccCard.p - 0.25) / 0.75)) * paneStage.paneOpacity

                property real slideX: 0
                property real paneOpacity: 1.0
                transform: Translate { x: paneStage.slideX }

                ParallelAnimation {
                    id: paneSlideAnim
                    property real fromX: 18
                    NumberAnimation { target: paneStage; property: "slideX";      from: paneSlideAnim.fromX; to: 0;   duration: 190; easing.type: Easing.OutCubic }
                    NumberAnimation { target: paneStage; property: "paneOpacity"; from: 0.25;                to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                }

                // =============================================================
                // PANE 1: MAIN CONTROL CENTER + NOTIFICATIONS
                // =============================================================
                ColumnLayout {
                    visible: ccWin.activePane === "main"
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: Theme.accentHi
                        }

                        Text {
                            text: "CONTROL // LOGS"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1.2
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 7
                            color: setMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                            border.color: setMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: "\udb81\udc93"
                                color: setMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 14
                            }
                            MouseArea {
                                id: setMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ShellState.controlCenterOpen = false
                                    ShellState.settingsOpen = true
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 7
                            color: pwrMa.containsMouse ? Theme.accentBg : Theme.surfaceAlt
                            border.color: pwrMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: "\udb81\udc25"
                                color: pwrMa.containsMouse ? Theme.accentHi : Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 14
                            }
                            MouseArea {
                                id: pwrMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ShellState.toggleExclusive("powerMenuOpen")
                            }
                        }
                    }

                    // 2x3 Quick Toggle Tiles (Wi-Fi & BT open inline pickers; left icon toggles radio)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        rowSpacing: 8
                        columnSpacing: 8

                        ToggleTile {
                            icon: SystemInfoService.netConnected ? "\udb82\udd28" : "\udb82\udd2d"
                            label: "Wi-Fi"
                            sub: SystemInfoService.netConnected ? SystemInfoService.netName : (SystemInfoService.wifiEnabled ? "Select network" : "Off")
                            active: SystemInfoService.wifiEnabled
                            hasDetail: true
                            onClicked: SystemInfoService.toggleWifi()
                            onDetailClicked: {
                                ccWin.activePane = "wifi"
                                SystemInfoService.scanWifi(false)
                            }
                        }

                        ToggleTile {
                            icon: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
                            label: "Bluetooth"
                            sub: SystemInfoService.btEnabled ? "Devices" : "Disabled"
                            active: SystemInfoService.btEnabled
                            hasDetail: true
                            onClicked: SystemInfoService.toggleBluetooth()
                            onDetailClicked: ccWin.activePane = "bluetooth"
                        }

                        ToggleTile {
                            icon: AudioService.muted ? "\udb81\udd81" : "\udb81\udd7e"
                            label: "Audio"
                            sub: AudioService.muted ? "Muted" : (AudioService.volumePercent + "%")
                            active: !AudioService.muted
                            urgent: AudioService.muted
                            onClicked: AudioService.toggleMute()
                        }

                        ToggleTile {
                            icon: AudioService.micMuted ? "\udb80\udf6d" : "\udb80\udf6c"
                            label: "Microphone"
                            sub: AudioService.micMuted ? "Muted" : "Live"
                            active: !AudioService.micMuted
                            urgent: AudioService.micMuted
                            onClicked: AudioService.toggleMicMute()
                        }

                        ToggleTile {
                            icon: Config.dndEnabled ? "\udb80\udc9b" : "\udb80\udc9a"
                            label: "Silent"
                            sub: Config.dndEnabled ? "DND On" : "Alerts On"
                            active: Config.dndEnabled
                            onClicked: {
                                Config.dndEnabled = !Config.dndEnabled
                                Config.save()
                            }
                        }

                        ToggleTile {
                            icon: "\udb83\ude09"
                            label: "Wallpapers"
                            sub: "awww Picker"
                            active: ShellState.wallpaperOpen
                            onClicked: ShellState.toggleExclusive("wallpaperOpen")
                        }
                    }

                    // Audio & Brightness sliders
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: slidersCol.implicitHeight + 20
                        radius: Theme.radiusMd
                        color: Theme.surfaceAlt
                        border.color: Theme.borderSubtle
                        border.width: 1

                        ColumnLayout {
                            id: slidersCol
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Text {
                                    text: AudioService.muted ? "\udb81\udd81" : "\udb81\udd7e"
                                    color: AudioService.muted ? Theme.urgent : Theme.accentHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                    Layout.preferredWidth: 20
                                    horizontalAlignment: Text.AlignHCenter
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: AudioService.toggleMute()
                                    }
                                }
                                HudSlider {
                                    Layout.fillWidth: true
                                    value: Math.min(1.0, AudioService.volume)
                                    muted: AudioService.muted
                                    onMoved: v => AudioService.setVolume(v)
                                }
                                Text {
                                    text: AudioService.muted ? "--" : (AudioService.volumePercent + "%")
                                    color: Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    horizontalAlignment: Text.AlignRight
                                    Layout.preferredWidth: 34
                                }
                            }

                            RowLayout {
                                visible: BrightnessService.available
                                Layout.fillWidth: true
                                spacing: 10
                                Text {
                                    text: "\udb80\udcdf"
                                    color: Theme.accentHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 15
                                    Layout.preferredWidth: 20
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                HudSlider {
                                    Layout.fillWidth: true
                                    value: BrightnessService.level
                                    onMoved: v => BrightnessService.setPercent(v * 100)
                                }
                                Text {
                                    text: BrightnessService.percent + "%"
                                    color: Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    horizontalAlignment: Text.AlignRight
                                    Layout.preferredWidth: 34
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.borderSubtle
                    }

                    // Notifications feed header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "NOTIFICATIONS"
                            color: Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1.1
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.max(20, cntTxt.implicitWidth + 10)
                            Layout.preferredHeight: 18
                            radius: 9
                            color: NotificationService.count > 0 ? Theme.accentBg : Theme.surfaceAlt
                            border.color: NotificationService.count > 0 ? Theme.accentSoft : Theme.borderSubtle
                            border.width: 1
                            Text {
                                id: cntTxt
                                anchors.centerIn: parent
                                text: String(NotificationService.count)
                                color: NotificationService.count > 0 ? Theme.accentHi : Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            visible: NotificationService.count > 0
                            Layout.preferredWidth: clrRow.implicitWidth + 14
                            Layout.preferredHeight: 24
                            radius: 6
                            color: clrMa.containsMouse ? Theme.accentBg : Theme.surfaceAlt
                            border.color: clrMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                            border.width: 1
                            scale: clrMa.pressed ? 0.92 : (clrMa.containsMouse ? 1.05 : 1.0)

                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                            Row {
                                id: clrRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text { text: "\udb80\uddb4"; color: clrMa.containsMouse ? Theme.accentHi : Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 12; Behavior on color { ColorAnimation { duration: 110 } } }
                                Text { text: "CLEAR"; color: clrMa.containsMouse ? Theme.fg : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 9; font.bold: true; Behavior on color { ColorAnimation { duration: 110 } } }
                            }

                            MouseArea {
                                id: clrMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NotificationService.flushAll()
                            }
                        }
                    }

                    // Notification list / empty state
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Column {
                            visible: NotificationService.count === 0
                            anchors.centerIn: parent
                            spacing: 8

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 48; height: 48; radius: 14
                                color: Theme.surfaceAlt
                                border.color: Theme.borderSubtle; border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: Config.dndEnabled ? "\udb80\udc9b" : "\udb80\udc9a"
                                    color: Theme.border
                                    font.family: Theme.fontMono
                                    font.pixelSize: 22
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Config.dndEnabled ? "DO NOT DISTURB" : "ALL CLEAR"
                                color: Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                font.bold: true
                                font.letterSpacing: 1.2
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "No unread notifications"
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                            }
                        }

                        ListView {
                            visible: NotificationService.count > 0
                            anchors.fill: parent
                            spacing: 8
                            clip: true
                            model: NotificationService.groupedNotifications

                            delegate: Item {
                                id: grpWrap
                                required property var modelData
                                readonly property bool isMulti: modelData.count > 1
                                // Clumps stay bound/collapsed by default with latest on top; reactive on _expandRev + expandedGroups
                                readonly property bool isExpanded: {
                                    void NotificationService._expandRev
                                    return isMulti && !!(NotificationService.expandedGroups && NotificationService.expandedGroups[modelData.key])
                                }
                                readonly property bool isCollapsed: isMulti && !isExpanded
                                readonly property bool isCritical: modelData.maxUrgency === 2
                                readonly property var latest: modelData.items[0]

                                property real dismissX: 0
                                property real dismissOpacity: 1.0

                                width: ListView.view.width
                                height: grpCard.height + (isCollapsed ? 6 : 0)
                                opacity: dismissOpacity
                                transform: Translate { x: grpWrap.dismissX }

                                // Smooth slide-right dismiss animation before removing the card/group
                                SequentialAnimation {
                                    id: grpDismissAnim
                                    ParallelAnimation {
                                        NumberAnimation { target: grpWrap; property: "dismissX";       to: 42;  duration: 150; easing.type: Easing.OutCubic }
                                        NumberAnimation { target: grpWrap; property: "dismissOpacity"; to: 0.0; duration: 140; easing.type: Easing.OutCubic }
                                    }
                                    ScriptAction {
                                        script: {
                                            if (grpWrap.isMulti) NotificationService.removeGroup(grpWrap.modelData.key)
                                            else NotificationService.removeNotification(grpWrap.latest.id)
                                        }
                                    }
                                }

                                // Subtle stacked-card depth lip peeking out below bound/collapsed clumps
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    height: 10
                                    radius: 6
                                    color: Theme.bg
                                    border.color: grpWrap.isCritical ? Theme.urgent : (grpMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle)
                                    border.width: 1
                                    opacity: grpWrap.isCollapsed ? 1.0 : 0.0
                                    visible: opacity > 0.01
                                    Behavior on opacity { NumberAnimation { duration: 160 } }
                                    Behavior on border.color { ColorAnimation { duration: 120 } }
                                }

                                Rectangle {
                                    id: grpCard
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: grpCol.implicitHeight + 20
                                    radius: 8
                                    color: grpMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                    border.color: grpWrap.isCritical ? Theme.urgent : (grpWrap.isExpanded ? Theme.accentHi : (grpWrap.isMulti ? Theme.accentSoft : (grpMa.containsMouse ? Theme.border : Theme.borderSubtle)))
                                    border.width: 1
                                    clip: true
                                    scale: grpMa.pressed && grpWrap.isMulti ? 0.985 : 1.0

                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Behavior on border.color { ColorAnimation { duration: 140 } }
                                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                    // Left urgency accent bar
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: 3
                                        color: grpWrap.isCritical ? Theme.urgent : (grpWrap.modelData.maxUrgency === 0 ? Theme.border : Theme.accentHi)
                                    }

                                    MouseArea {
                                        id: grpMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: grpWrap.isMulti ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (grpWrap.isMulti) NotificationService.toggleGroup(grpWrap.modelData.key)
                                        }
                                    }

                                    ColumnLayout {
                                        id: grpCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        anchors.topMargin: 10
                                        spacing: 8

                                        // ---------- HEADER + LATEST NOTIFICATION ON TOP ----------
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Rectangle {
                                                Layout.alignment: Qt.AlignTop
                                                Layout.preferredWidth: 32
                                                Layout.preferredHeight: 32
                                                radius: 7
                                                color: Theme.bg
                                                border.color: grpWrap.isCritical ? Theme.urgent : (grpWrap.isExpanded ? Theme.accentSoft : Theme.borderSubtle)
                                                border.width: 1
                                                clip: true
                                                Behavior on border.color { ColorAnimation { duration: 130 } }

                                                Image {
                                                    id: nIconImg
                                                    anchors.centerIn: parent
                                                    width: grpWrap.modelData.image ? 32 : 20
                                                    height: grpWrap.modelData.image ? 32 : 20
                                                    source: grpWrap.modelData.image
                                                        ? grpWrap.modelData.image
                                                        : (grpWrap.modelData.appIcon ? Quickshell.iconPath(grpWrap.modelData.appIcon, true) : "")
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    smooth: true
                                                    visible: status === Image.Ready
                                                }
                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: nIconImg.status !== Image.Ready
                                                    text: "\udb80\udc9a"
                                                    color: grpWrap.isCritical ? Theme.urgent : Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 14
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 3

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    Text {
                                                        text: (grpWrap.modelData.label || "SYSTEM").toUpperCase()
                                                        color: grpWrap.isCritical ? Theme.urgent : Theme.accentHi
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: !grpWrap.isMulti
                                                    }

                                                    // Count badge for bound clumps
                                                    Rectangle {
                                                        visible: grpWrap.isMulti
                                                        Layout.preferredWidth: Math.max(18, gCntTxt.implicitWidth + 8)
                                                        Layout.preferredHeight: 16
                                                        radius: 8
                                                        color: grpWrap.isExpanded ? Theme.accent : Theme.accentBg
                                                        border.color: Theme.accentHi
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 140 } }
                                                        Text {
                                                            id: gCntTxt
                                                            anchors.centerIn: parent
                                                            text: String(grpWrap.modelData.count)
                                                            color: grpWrap.isExpanded ? Theme.bg : Theme.accentHi
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: 9
                                                            font.bold: true
                                                            Behavior on color { ColorAnimation { duration: 140 } }
                                                        }
                                                    }

                                                    Item { visible: grpWrap.isMulti; Layout.fillWidth: true }

                                                    Text {
                                                        text: grpWrap.modelData.latestTime
                                                        color: Theme.fgDim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 9
                                                    }

                                                    // Smooth rotating chevron cue
                                                    Text {
                                                        visible: grpWrap.isMulti
                                                        text: "\udb80\udd40"
                                                        color: grpWrap.isExpanded ? Theme.accentHi : (grpMa.containsMouse ? Theme.fg : Theme.fgDim)
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 12
                                                        rotation: grpWrap.isExpanded ? 180 : 0
                                                        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                                                        Behavior on color { ColorAnimation { duration: 120 } }
                                                    }

                                                    // Animated dismiss button (single item OR entire clump)
                                                    Rectangle {
                                                        Layout.preferredWidth: 18
                                                        Layout.preferredHeight: 18
                                                        radius: 4
                                                        color: xMa.containsMouse ? Theme.accentBg : "transparent"
                                                        scale: xMa.pressed ? 0.85 : (xMa.containsMouse ? 1.12 : 1.0)
                                                        Behavior on color { ColorAnimation { duration: 110 } }
                                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: "\udb80\udd56"
                                                            color: xMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: 11
                                                            Behavior on color { ColorAnimation { duration: 110 } }
                                                        }
                                                        MouseArea {
                                                            id: xMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: grpDismissAnim.start()
                                                        }
                                                    }
                                                }

                                                // Latest notification always stays cleanly on top
                                                Text {
                                                    visible: (grpWrap.latest.summary || "").length > 0
                                                    Layout.fillWidth: true
                                                    text: grpWrap.latest.summary
                                                    color: Theme.fg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                    wrapMode: Text.WordWrap
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    visible: (grpWrap.latest.body || "").length > 0
                                                    Layout.fillWidth: true
                                                    text: grpWrap.latest.body
                                                    color: Theme.fgMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    wrapMode: Text.WordWrap
                                                    maximumLineCount: 3
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    visible: grpWrap.isMulti
                                                    Layout.fillWidth: true
                                                    text: grpWrap.isExpanded
                                                        ? ("Showing all " + grpWrap.modelData.count + " · click to stack")
                                                        : ("+" + (grpWrap.modelData.count - 1) + " more · click to unfold")
                                                    color: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 9
                                                    opacity: grpMa.containsMouse ? 1.0 : 0.8
                                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                                }
                                            }
                                        }

                                        // ---------- SMOOTH ANIMATED UNFOLDING DRAWER FOR OLDER CLUMP ITEMS ----------
                                        Item {
                                            id: expandDrawer
                                            visible: grpWrap.isMulti && (grpWrap.isExpanded || height > 1)
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: grpWrap.isExpanded ? (subItemsCol.implicitHeight + 2) : 0
                                            opacity: grpWrap.isExpanded ? 1.0 : 0.0
                                            clip: true

                                            Behavior on Layout.preferredHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                            ColumnLayout {
                                                id: subItemsCol
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                spacing: 6

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Theme.borderSubtle
                                                }

                                                // Older items below the latest one on top (index 1..N-1)
                                                Repeater {
                                                    model: grpWrap.isMulti ? grpWrap.modelData.items.slice(1) : []
                                                    delegate: Rectangle {
                                                        id: subItem
                                                        required property var modelData
                                                        property real subSlideX: 0
                                                        property real subOpacity: 1.0

                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: subCol.implicitHeight + 14
                                                        radius: 6
                                                        color: subMa.containsMouse ? Theme.surfaceHover : Theme.bg
                                                        border.color: modelData.urgency === 2 ? Theme.urgent : (subMa.containsMouse ? Theme.border : Theme.borderSubtle)
                                                        border.width: 1
                                                        opacity: subOpacity
                                                        transform: Translate { x: subItem.subSlideX }

                                                        Behavior on color { ColorAnimation { duration: 110 } }
                                                        Behavior on border.color { ColorAnimation { duration: 110 } }

                                                        // Smooth slide-out animation when dismissing an individual notification
                                                        SequentialAnimation {
                                                            id: subDismissAnim
                                                            ParallelAnimation {
                                                                NumberAnimation { target: subItem; property: "subSlideX";  to: 36;  duration: 140; easing.type: Easing.OutCubic }
                                                                NumberAnimation { target: subItem; property: "subOpacity"; to: 0.0; duration: 130; easing.type: Easing.OutCubic }
                                                            }
                                                            ScriptAction {
                                                                script: NotificationService.removeNotification(subItem.modelData.id)
                                                            }
                                                        }

                                                        MouseArea { id: subMa; anchors.fill: parent; hoverEnabled: true }

                                                        ColumnLayout {
                                                            id: subCol
                                                            anchors.left: parent.left
                                                            anchors.right: parent.right
                                                            anchors.top: parent.top
                                                            anchors.margins: 7
                                                            spacing: 2

                                                            RowLayout {
                                                                Layout.fillWidth: true
                                                                spacing: 6
                                                                Text {
                                                                    Layout.fillWidth: true
                                                                    text: subItem.modelData.summary || subItem.modelData.appName
                                                                    color: Theme.fg
                                                                    font.family: Theme.fontMono
                                                                    font.pixelSize: 10
                                                                    font.bold: true
                                                                    elide: Text.ElideRight
                                                                }
                                                                Text {
                                                                    text: subItem.modelData.timeStr
                                                                    color: Theme.fgDim
                                                                    font.family: Theme.fontMono
                                                                    font.pixelSize: 9
                                                                }
                                                                Rectangle {
                                                                    Layout.preferredWidth: 16
                                                                    Layout.preferredHeight: 16
                                                                    radius: 4
                                                                    color: sxMa.containsMouse ? Theme.accentBg : "transparent"
                                                                    scale: sxMa.pressed ? 0.85 : (sxMa.containsMouse ? 1.14 : 1.0)
                                                                    Behavior on color { ColorAnimation { duration: 110 } }
                                                                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                                                    Text {
                                                                        anchors.centerIn: parent
                                                                        text: "\udb80\udd56"
                                                                        color: sxMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                                                        font.family: Theme.fontMono
                                                                        font.pixelSize: 10
                                                                        Behavior on color { ColorAnimation { duration: 110 } }
                                                                    }
                                                                    MouseArea {
                                                                        id: sxMa
                                                                        anchors.fill: parent
                                                                        hoverEnabled: true
                                                                        cursorShape: Qt.PointingHandCursor
                                                                        onClicked: subDismissAnim.start()
                                                                    }
                                                                }
                                                            }

                                                            Text {
                                                                visible: (subItem.modelData.body || "").length > 0
                                                                Layout.fillWidth: true
                                                                text: subItem.modelData.body
                                                                color: Theme.fgMuted
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: 10
                                                                wrapMode: Text.WordWrap
                                                                maximumLineCount: 3
                                                                elide: Text.ElideRight
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // PANE 2: WI-FI NETWORK PICKER (nmcli)
                // =============================================================
                ColumnLayout {
                    visible: ccWin.activePane === "wifi"
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        HudPill {
                            prefix: "\udb80\udd41"
                            text: "BACK"
                            pixelSize: 10
                            onClicked: {
                                SystemInfoService.wifiNeedPasswordSsid = ""
                                ccWin.activePane = "main"
                            }
                        }

                        Text {
                            text: "WI-FI"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            font.bold: true
                            font.letterSpacing: 1.2
                            Layout.fillWidth: true
                        }

                        HudPill {
                            prefix: "\udb81\udc50"
                            text: SystemInfoService.wifiScanning ? "..." : "SCAN"
                            pixelSize: 10
                            active: SystemInfoService.wifiScanning
                            onClicked: SystemInfoService.scanWifi(true)
                        }

                        HudPill {
                            text: SystemInfoService.wifiEnabled ? "ON" : "OFF"
                            pixelSize: 10
                            active: SystemInfoService.wifiEnabled
                            onClicked: SystemInfoService.toggleWifi()
                        }
                    }

                    Text {
                        visible: SystemInfoService.wifiStatusMsg.length > 0
                        Layout.fillWidth: true
                        text: "> " + SystemInfoService.wifiStatusMsg
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.borderSubtle
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            visible: !SystemInfoService.wifiEnabled || SystemInfoService.wifiNetworks.length === 0
                            text: !SystemInfoService.wifiEnabled
                                ? "Wi-Fi radio disabled"
                                : (SystemInfoService.wifiScanning ? "Scanning networks..." : "No networks found — tap SCAN")
                            color: Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                        }

                        ListView {
                            visible: SystemInfoService.wifiEnabled && SystemInfoService.wifiNetworks.length > 0
                            anchors.fill: parent
                            spacing: 7
                            clip: true
                            model: SystemInfoService.wifiNetworks

                            delegate: Rectangle {
                                id: wRow
                                required property var modelData
                                readonly property bool needPass: SystemInfoService.wifiNeedPasswordSsid === modelData.ssid
                                readonly property bool isBusy: SystemInfoService.wifiBusySsid === modelData.ssid

                                width: ListView.view.width
                                height: wCol.implicitHeight + 18
                                radius: 8
                                color: modelData.inUse ? Theme.accentBg : (wMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                border.color: modelData.inUse ? Theme.accentHi : (needPass ? Theme.accentSoft : Theme.borderSubtle)
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: 110 } }

                                ColumnLayout {
                                    id: wCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 9
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 9

                                        Text {
                                            text: SystemInfoService.wifiSignalIcon(wRow.modelData.signal)
                                            color: wRow.modelData.inUse ? Theme.accentHi : Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 16
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            RowLayout {
                                                spacing: 5
                                                Text {
                                                    text: wRow.modelData.ssid
                                                    color: Theme.fg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    font.bold: wRow.modelData.inUse
                                                    elide: Text.ElideRight
                                                    Layout.maximumWidth: 165
                                                }
                                                Text {
                                                    visible: wRow.modelData.secured
                                                    text: "\udb80\udf3e"
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                }
                                            }
                                            Text {
                                                text: {
                                                    if (wRow.isBusy) return "Connecting..."
                                                    if (wRow.modelData.inUse) return "Connected · " + wRow.modelData.signal + "%"
                                                    return (wRow.modelData.saved ? "Saved · " : "") + wRow.modelData.signal + "%" + (wRow.modelData.secured ? " · " + wRow.modelData.security : " · Open")
                                                }
                                                color: wRow.modelData.inUse ? Theme.accentHi : Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 9
                                                elide: Text.ElideRight
                                            }
                                        }

                                        HudPill {
                                            text: wRow.isBusy ? "..." : (wRow.modelData.inUse ? "DROP" : "JOIN")
                                            pixelSize: 9
                                            active: wRow.modelData.inUse
                                            onClicked: {
                                                if (wRow.modelData.inUse) {
                                                    SystemInfoService.disconnectWifi(wRow.modelData.ssid)
                                                } else {
                                                    SystemInfoService.connectWifi(wRow.modelData.ssid, "", wRow.modelData.saved, wRow.modelData.secured)
                                                }
                                            }
                                        }
                                    }

                                    // Inline password prompt for secured unsaved networks
                                    RowLayout {
                                        visible: wRow.needPass
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 28
                                            radius: 6
                                            color: Theme.bg
                                            border.color: Theme.accentSoft
                                            border.width: 1

                                            TextInput {
                                                id: passInput
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.fg
                                                font.family: Theme.fontMono
                                                font.pixelSize: 11
                                                echoMode: TextInput.Password
                                                clip: true

                                                onVisibleChanged: {
                                                    if (visible) {
                                                        text = ""
                                                        forceActiveFocus()
                                                    }
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Enter Wi-Fi password..."
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    visible: passInput.text.length === 0
                                                }

                                                Keys.onReturnPressed: SystemInfoService.connectWifi(wRow.modelData.ssid, passInput.text, false, true)
                                                Keys.onEnterPressed: SystemInfoService.connectWifi(wRow.modelData.ssid, passInput.text, false, true)
                                            }
                                        }

                                        HudPill {
                                            text: "OK"
                                            pixelSize: 10
                                            accentStyle: true
                                            onClicked: SystemInfoService.connectWifi(wRow.modelData.ssid, passInput.text, false, true)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: wMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    z: -1
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // PANE 3: BLUETOOTH DEVICE MANAGER (Quickshell.Bluetooth)
                // =============================================================
                ColumnLayout {
                    visible: ccWin.activePane === "bluetooth"
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        HudPill {
                            prefix: "\udb80\udd41"
                            text: "BACK"
                            pixelSize: 10
                            onClicked: {
                                SystemInfoService.stopBtScan()
                                ccWin.activePane = "main"
                            }
                        }

                        Text {
                            text: "BLUETOOTH"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            font.bold: true
                            font.letterSpacing: 1.2
                            Layout.fillWidth: true
                        }

                        HudPill {
                            prefix: "\udb81\udc50"
                            text: SystemInfoService.btDiscovering ? "STOP" : "SCAN"
                            pixelSize: 10
                            active: SystemInfoService.btDiscovering
                            onClicked: SystemInfoService.toggleBtScan()
                        }

                        HudPill {
                            text: SystemInfoService.btEnabled ? "ON" : "OFF"
                            pixelSize: 10
                            active: SystemInfoService.btEnabled
                            onClicked: SystemInfoService.toggleBluetooth()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.borderSubtle
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            visible: !SystemInfoService.btEnabled || SystemInfoService.btDevices.length === 0
                            text: !SystemInfoService.btEnabled
                                ? "Bluetooth adapter disabled"
                                : (SystemInfoService.btDiscovering ? "Scanning for nearby devices..." : "No devices — tap SCAN to discover")
                            color: Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                        }

                        ListView {
                            visible: SystemInfoService.btEnabled && SystemInfoService.btDevices.length > 0
                            anchors.fill: parent
                            spacing: 7
                            clip: true
                            model: SystemInfoService.btDevices

                            delegate: Rectangle {
                                id: btRow
                                required property var modelData
                                readonly property bool isConn: !!modelData.connected
                                readonly property bool isPaired: !!modelData.paired

                                width: ListView.view.width
                                height: 54
                                radius: 8
                                color: isConn ? Theme.accentBg : (bMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                border.color: isConn ? Theme.accentHi : Theme.borderSubtle
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: 110 } }

                                MouseArea { id: bMa; anchors.fill: parent; hoverEnabled: true }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: 8
                                        color: Theme.bg
                                        border.color: btRow.isConn ? Theme.accentSoft : Theme.borderSubtle
                                        border.width: 1

                                        Text {
                                            anchors.centerIn: parent
                                            text: SystemInfoService.btDeviceIcon(btRow.modelData)
                                            color: btRow.isConn ? Theme.accentHi : Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 15
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: btRow.modelData.name || btRow.modelData.address
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            font.bold: btRow.isConn
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: {
                                                const bat = btRow.modelData.batteryAvailable
                                                    ? (" · " + Math.round((btRow.modelData.battery || 0) * 100) + "%")
                                                    : ""
                                                if (btRow.isConn) return "Connected" + bat
                                                if (btRow.modelData.pairing) return "Pairing..."
                                                return btRow.isPaired ? ("Paired" + bat) : "Available"
                                            }
                                            color: btRow.isConn ? Theme.accentHi : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                        }
                                    }

                                    HudPill {
                                        text: btRow.isConn ? "DROP" : (btRow.isPaired ? "LINK" : "PAIR")
                                        pixelSize: 9
                                        active: btRow.isConn
                                        onClicked: SystemInfoService.btConnect(btRow.modelData)
                                    }

                                    Rectangle {
                                        visible: btRow.isPaired
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22
                                        radius: 5
                                        color: fgMa.containsMouse ? Theme.accentBg : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "\udb80\udd56"
                                            color: fgMa.containsMouse ? Theme.urgent : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: fgMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: SystemInfoService.btForget(btRow.modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
