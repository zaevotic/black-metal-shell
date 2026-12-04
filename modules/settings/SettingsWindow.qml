import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.components

Scope {
    id: settingsScope

    PanelWindow {
        id: setWin

        readonly property bool open: ShellState.settingsOpen
        property bool pickingFile: false
        property real animP: (open && !pickingFile) ? 1.0 : 0.0
        Behavior on animP { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "transparent"
        visible: (open || animP > 0.01) && !pickingFile

        WlrLayershell.namespace: "black-metal-settings"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: (open && !pickingFile) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        property string activeTab: "profile"
        property bool showWifiPass: false

        readonly property string resolvedAvatar: {
            if (Config.profileAvatar && Config.profileAvatar.length > 0) {
                return Config.profileAvatar.startsWith("file://") ? Config.profileAvatar : ("file://" + Config.profileAvatar)
            }
            if (SystemInfoService.hasFaceAvatar) {
                return "file://" + Config.homeDir + "/.face"
            }
            return ""
        }

        readonly property string avatarInitial: {
            const n = (Config.profileName || SystemInfoService.username || "Z").trim()
            return n.length > 0 ? n.charAt(0).toUpperCase() : "Z"
        }

        function switchTab(id) {
            if (activeTab === id) return
            if (activeTab === "bluetooth" && id !== "bluetooth") {
                SystemInfoService.stopBtScan()
            }
            activeTab = id
            contentFlick.contentY = 0
            if (open) tabSwapAnim.restart()
            if (id === "wifi" && SystemInfoService.wifiEnabled) {
                SystemInfoService.scanWifi(false)
            }
        }

        function launchAvatarPicker() {
            if (avatarPickerProc.running) return
            setWin.pickingFile = true
            avatarPickerProc.running = true
        }

        Process {
            id: avatarPickerProc
            command: ["python3", Config.shellDir + "/scripts/pick-image.py"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const picked = (text || "").trim()
                    if (picked.length > 0) {
                        Config.profileAvatar = picked
                        Config.save()
                    }
                }
            }
            onExited: {
                setWin.pickingFile = false
            }
        }

        onOpenChanged: {
            if (open) {
                contentFlick.contentY = 0
                if (activeTab === "wifi" && SystemInfoService.wifiEnabled) {
                    SystemInfoService.scanWifi(false)
                }
            } else {
                nameInput.focus = false
                bioInput.focus = false
                wifiPassInput.focus = false
                weatherLocInput.focus = false
                bdayInput.focus = false
                SystemInfoService.stopBtScan()
                SystemInfoService.wifiNeedPasswordSsid = ""
                SystemInfoService.wifiStatusMsg = ""
                WeatherService.clearSuggestions()
            }
        }

        Shortcut {
            enabled: setWin.open && !setWin.pickingFile
            sequence: "Escape"
            onActivated: {
                if (SystemInfoService.wifiNeedPasswordSsid.length > 0) {
                    SystemInfoService.wifiNeedPasswordSsid = ""
                    wifiPassInput.text = ""
                } else if (WeatherService.locationSuggestions.length > 0 || WeatherService.searchingLocations) {
                    WeatherService.clearSuggestions()
                } else {
                    ShellState.settingsOpen = false
                }
            }
        }

        // Outside-click dismissal (disabled during close fade / file picker)
        MouseArea {
            anchors.fill: parent
            enabled: setWin.open && !setWin.pickingFile
            onClicked: ShellState.settingsOpen = false
        }

        // ==================== INLINE ANDROID-STYLE SETTING COMPONENTS ====================

        component SectionHeader: Column {
            property string kicker: ""
            property string title: ""
            property string subtitle: ""
            width: parent ? parent.width : 680
            spacing: 3

            Text {
                visible: kicker.length > 0
                text: kicker
                color: Theme.accentHi
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.4
            }
            Text {
                text: title
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 19
                font.bold: true
            }
            Text {
                visible: subtitle.length > 0
                width: parent.width
                text: subtitle
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }
        }

        component GroupLabel: Text {
            color: Theme.fgDim
            font.family: Theme.fontMono
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 1.2
        }

        component SettingCard: Rectangle {
            width: parent ? parent.width : 680
            radius: 12
            color: Qt.rgba(Theme.surfaceAlt.r, Theme.surfaceAlt.g, Theme.surfaceAlt.b, 0.92)
            border.color: Theme.borderSubtle
            border.width: 1
            clip: true
        }

        component Hairline: Rectangle {
            width: parent ? parent.width : 640
            height: 1
            color: Theme.borderSubtle
            opacity: 0.55
        }

        component SwitchPill: Item {
            id: sw
            property bool checked: false
            signal toggled()

            width: 44
            height: 24
            scale: swMa.pressed ? 0.92 : (swMa.containsMouse ? 1.04 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

            Rectangle {
                anchors.fill: parent
                radius: 12
                color: sw.checked ? Theme.accentBg : Theme.bg
                border.color: sw.checked ? Theme.accentHi : (swMa.containsMouse ? Theme.border : Theme.borderSubtle)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                Rectangle {
                    y: 4
                    x: sw.checked ? (parent.width - width - 4) : 4
                    width: 16
                    height: 16
                    radius: 8
                    color: sw.checked ? Theme.accentHi : Theme.fgDim
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
            }

            MouseArea {
                id: swMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sw.toggled()
            }
        }

        component ToggleRow: Item {
            id: tr
            property string icon: ""
            property string title: ""
            property string subtitle: ""
            property bool checked: false
            signal toggled()

            width: parent ? parent.width : 640
            height: 54

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 34; height: 34; radius: 8
                color: tr.checked ? Theme.accentBg : Theme.bg
                border.color: tr.checked ? Theme.accentSoft : Theme.borderSubtle
                border.width: 1
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Text {
                    anchors.centerIn: parent
                    text: tr.icon
                    color: tr.checked ? Theme.accentHi : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 15
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 46
                anchors.right: swCtrl.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    width: parent.width
                    text: tr.title
                    color: Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: tr.subtitle.length > 0
                    text: tr.subtitle
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
            }

            SwitchPill {
                id: swCtrl
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                checked: tr.checked
                onToggled: tr.toggled()
            }
        }

        component NavItem: Rectangle {
            id: ni
            property string tabId: ""
            property string icon: ""
            property string title: ""
            property string subtitle: ""
            readonly property bool sel: setWin.activeTab === tabId

            width: parent ? parent.width : 240
            height: 48
            radius: 10
            color: sel ? Theme.accentBg : (niMa.containsMouse ? Theme.surfaceHover : "transparent")
            border.color: sel ? Theme.accentHi : (niMa.containsMouse ? Theme.borderSubtle : "transparent")
            border.width: 1
            clip: true

            Behavior on color { ColorAnimation { duration: 130 } }
            Behavior on border.color { ColorAnimation { duration: 130 } }

            // Left active accent bar
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: ni.sel ? 22 : 0
                radius: 2
                color: Theme.accentHi
                Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 11
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28; radius: 7
                color: ni.sel ? Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.16) : Theme.bg
                border.color: ni.sel ? Theme.accentSoft : Theme.borderSubtle
                border.width: 1
                Behavior on color { ColorAnimation { duration: 130 } }

                Text {
                    anchors.centerIn: parent
                    text: ni.icon
                    color: ni.sel ? Theme.accentHi : (niMa.containsMouse ? Theme.fg : Theme.fgDim)
                    font.family: Theme.fontMono
                    font.pixelSize: 13
                    Behavior on color { ColorAnimation { duration: 130 } }
                }
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 48
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                    width: parent.width
                    text: ni.title
                    color: ni.sel ? Theme.fg : Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: ni.sel
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: ni.subtitle.length > 0
                    text: ni.subtitle
                    color: ni.sel ? Theme.accentHi : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 9
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: niMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: setWin.switchTab(ni.tabId)
            }
        }

        // ==================== RIGHT-EDGE CONCAVE OBSIDIAN SETTINGS DRAWER ====================
        // Pops seamlessly out from the right screen edge (mirroring the top Command Dock!)
        Item {
            id: drawerHost
            readonly property int targetW: Math.min(1040, Math.max(840, (setWin.screen ? setWin.screen.width : 1920) - 120))
            readonly property int targetH: Math.min(680, Math.max(560, (setWin.screen ? setWin.screen.height : 1080) - 96))
            readonly property int earH: 20

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.round(targetW * setWin.animP))
            height: targetH + earH * 2
            opacity: Math.min(1.0, setWin.animP * 1.45)

            // Block outside-click dismissal inside the drawer
            MouseArea { anchors.fill: parent }

            // Seamless obsidian wing with cubic-Bezier concave top & bottom ears fused to the right screen edge
            Canvas {
                id: wingCanvas
                anchors.fill: parent

                property color fillCol: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96)
                property color strokeCol: Theme.border
                property color accentCol: Theme.accentHi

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
                    if (w < 4 || h < 48) return
                    const e = drawerHost.earH
                    const r = Math.min(14, Math.max(4, w - 4))
                    const filletX = Math.min(e, Math.max(4, w - r))

                    ctx.beginPath()
                    ctx.moveTo(w, 0)
                    ctx.bezierCurveTo(w, e * 0.55, w - filletX * 0.45, e, w - filletX, e)
                    ctx.lineTo(r, e)
                    ctx.quadraticCurveTo(0, e, 0, e + r)
                    ctx.lineTo(0, h - e - r)
                    ctx.quadraticCurveTo(0, h - e, r, h - e)
                    ctx.lineTo(w - filletX, h - e)
                    ctx.bezierCurveTo(w - filletX * 0.45, h - e, w, h - e * 0.55, w, h)
                    ctx.closePath()

                    ctx.fillStyle = fillCol
                    ctx.fill()

                    ctx.beginPath()
                    ctx.moveTo(w - 0.5, 0)
                    ctx.bezierCurveTo(w - 0.5, e * 0.55, w - filletX * 0.45, e + 0.5, w - filletX, e + 0.5)
                    ctx.lineTo(r, e + 0.5)
                    ctx.quadraticCurveTo(0.5, e + 0.5, 0.5, e + r)
                    ctx.lineTo(0.5, h - e - r)
                    ctx.quadraticCurveTo(0.5, h - e - 0.5, r, h - e - 0.5)
                    ctx.lineTo(w - filletX, h - e - 0.5)
                    ctx.bezierCurveTo(w - filletX * 0.45, h - e - 0.5, w - 0.5, h - e * 0.55, w - 0.5, h)
                    ctx.strokeStyle = strokeCol
                    ctx.lineWidth = 1
                    ctx.stroke()

                    // Left-edge signature dusty-rose hairline crest
                    const barH = Math.min(96, (h - e * 2) * 0.22)
                    ctx.fillStyle = accentCol
                    ctx.fillRect(0, (h - barH) / 2, 2, barH)
                }
            }

            // Clipped viewport revealing fixed-size inner stage (ZERO reflow during slide animation!)
            Item {
                id: bodyClip
                x: 2
                y: drawerHost.earH + 1
                width: Math.max(0, parent.width - 3)
                height: drawerHost.targetH - 2
                clip: true

                Item {
                    id: fixedStage
                    x: Math.round((1.0 - setWin.animP) * 32)
                    y: 0
                    width: drawerHost.targetW - 3
                    height: drawerHost.targetH - 2

                    // ==================== LEFT ANDROID-STYLE CATEGORIZED SIDEBAR (268px) ====================
                    Item {
                        id: sidebar
                        x: 0; y: 0
                        width: 268
                        height: parent.height
                        clip: true

                        // Rounded on outer left corners, flush straight seam against center divider (single uniform fill)
                        Rectangle {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.rightMargin: -14
                            radius: 13
                            color: Qt.rgba(Theme.surfaceAlt.r, Theme.surfaceAlt.g, Theme.surfaceAlt.b, 0.48)
                        }

                        // Top bar: SETTINGS title + close button
                        Item {
                            id: sideTop
                            x: 16; y: 16
                            width: 236; height: 28

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                height: 18
                                spacing: 8
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6; height: 6; radius: 3
                                    color: Theme.accentHi
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "SETTINGS"
                                    color: Theme.accentHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                    font.bold: true
                                    font.letterSpacing: 1.4
                                }
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 26; radius: 7
                                color: closeMa.containsMouse ? Theme.accentBg : Theme.bg
                                border.color: closeMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                                border.width: 1
                                scale: closeMa.pressed ? 0.90 : (closeMa.containsMouse ? 1.06 : 1.0)
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "\udb80\udd56"
                                    color: closeMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                }
                                MouseArea {
                                    id: closeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.settingsOpen = false
                                }
                            }
                        }

                        // Dedicated Profile Banner Card (Android-style top account card)
                        Rectangle {
                            id: profileBanner
                            x: 16; y: 56
                            width: 236; height: 64
                            radius: 12
                            readonly property bool sel: setWin.activeTab === "profile"
                            color: sel ? Theme.accentBg : (profMa.containsMouse ? Theme.surfaceHover : Theme.bg)
                            border.color: sel ? Theme.accentHi : (profMa.containsMouse ? Theme.border : Theme.borderSubtle)
                            border.width: 1
                            clip: true
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            ClippingRectangle {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 42; height: 42
                                radius: 21
                                color: Theme.surfaceAlt
                                antialiasing: true

                                Image {
                                    id: sideAvatarImg
                                    anchors.fill: parent
                                    source: setWin.resolvedAvatar
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: sideAvatarImg.status !== Image.Ready
                                    text: setWin.avatarInitial
                                    color: Theme.accentHi
                                    font.family: Theme.fontMono
                                    font.pixelSize: 16
                                    font.bold: true
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 21
                                    color: "transparent"
                                    border.color: profileBanner.sel ? Theme.accentHi : Theme.accentSoft
                                    border.width: 1.5
                                }
                            }

                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 60
                                anchors.right: parent.right
                                anchors.rightMargin: 24
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: Config.profileName || SystemInfoService.username
                                    color: Theme.fg
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: SystemInfoService.username + "@" + SystemInfoService.hostname
                                    color: profileBanner.sel ? Theme.accentHi : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\udb80\udd42"
                                color: profileBanner.sel ? Theme.accentHi : Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                            }

                            MouseArea {
                                id: profMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: setWin.switchTab("profile")
                            }
                        }

                        // Categorized Navigation List
                        Flickable {
                            x: 16; y: 132
                            width: 236
                            height: parent.height - 166
                            contentWidth: width
                            contentHeight: navCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: navCol
                                width: parent.width
                                spacing: 4

                                GroupLabel { text: "CONNECTIVITY"; leftPadding: 4; topPadding: 2; bottomPadding: 2 }

                                NavItem {
                                    tabId: "wifi"
                                    icon: SystemInfoService.wifiEnabled ? "\udb82\udd28" : "\udb82\udd2d"
                                    title: "Wi-Fi"
                                    subtitle: SystemInfoService.netConnected
                                        ? (SystemInfoService.netName + " · " + SystemInfoService.wifiSignal + "%")
                                        : (SystemInfoService.wifiEnabled ? "Not connected" : "Off")
                                }

                                NavItem {
                                    tabId: "bluetooth"
                                    icon: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
                                    title: "Bluetooth"
                                    subtitle: SystemInfoService.btEnabled
                                        ? (SystemInfoService.btDiscovering ? "Scanning..." : (SystemInfoService.btDevices.length + " devices"))
                                        : "Off"
                                }

                                NavItem {
                                    tabId: "phone"
                                    icon: "\udb80\udd1c"
                                    title: "Phone Link"
                                    subtitle: "Not paired · Ready"
                                }

                                GroupLabel { text: "DEVICE"; leftPadding: 4; topPadding: 12; bottomPadding: 2 }

                                NavItem {
                                    tabId: "display"
                                    icon: "\udb80\udce0"
                                    title: "Display & Sound"
                                    subtitle: BrightnessService.percent + "% brt · " + (AudioService.muted ? "Muted" : (AudioService.volumePercent + "% vol"))
                                }

                                NavItem {
                                    tabId: "notifications"
                                    icon: "\udb80\udc9a"
                                    title: "Notifications"
                                    subtitle: Config.dndEnabled ? "Do Not Disturb" : (NotificationService.count > 0 ? (NotificationService.count + " unread") : "Alerts active")
                                }

                                GroupLabel { text: "PERSONALIZATION"; leftPadding: 4; topPadding: 12; bottomPadding: 2 }

                                NavItem {
                                    tabId: "appearance"
                                    icon: "\udb80\udfd8"
                                    title: "Appearance"
                                    subtitle: Config.themeMode === "matugen" ? "Matugen · Dynamic" : ("Preset · " + Config.themePreset)
                                }

                                NavItem {
                                    tabId: "wallpapers"
                                    icon: "\udb83\ude09"
                                    title: "Wallpaper & Style"
                                    subtitle: Config.wallpaperTransition + " · " + (Config.matugenOnWallpaper ? "Auto-Matugen" : "Static")
                                }

                                NavItem {
                                    tabId: "widgets"
                                    icon: "\udb81\udd70"
                                    title: "Widgets & Shell"
                                    subtitle: Config.workspaceStyle + " · " + (Config.showVisualizer ? "Spectrum On" : "Minimal")
                                }

                                NavItem {
                                    tabId: "lockscreen"
                                    icon: "\udb80\udf3e"
                                    title: "Lock Screen"
                                    subtitle: {
                                        const names = { swiss: "Swiss Hairline", rail: "Open Stage + Rail", landscape: "Landscape 12-Col", hud: "HUD Perimeter" }
                                        return (names[Config.lockLayout] || "Swiss Hairline") + " · " + (Config.lockBackdrop === "wallpaper" ? "Wallpaper" : "Live Blur")
                                    }
                                }

                                NavItem {
                                    tabId: "weather"
                                    icon: WeatherService.icon
                                    title: "Weather"
                                    subtitle: WeatherService.ready
                                        ? (WeatherService.tempDisplay + " · " + (WeatherService.location || (Config.weatherAutoLocation ? "Auto" : "Custom")))
                                        : (Config.weatherAutoLocation ? "Auto Location" : (Config.weatherLocation || "Configure"))
                                }

                                GroupLabel { text: "SYSTEM"; leftPadding: 4; topPadding: 12; bottomPadding: 2 }

                                NavItem {
                                    tabId: "about"
                                    icon: "\udb80\udcfd"
                                    title: "About Device"
                                    subtitle: SystemInfoService.hostname + " · Arch"
                                }
                            }
                        }

                        // Sidebar Footer
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 12
                            text: "black-metal-shell // ESC close"
                            color: Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                        }
                    }

                    // Vertical Divider
                    Rectangle {
                        x: 268; y: 0
                        width: 1; height: parent.height
                        color: Theme.borderSubtle
                    }

                    // ==================== RIGHT SCROLLABLE CONTENT PANE ====================
                    Item {
                        id: contentStage
                        x: 269; y: 0
                        width: parent.width - 269
                        height: parent.height
                        clip: true

                        property real swapY: 0
                        transform: Translate { y: contentStage.swapY }

                        ParallelAnimation {
                            id: tabSwapAnim
                            NumberAnimation { target: contentStage; property: "swapY";   from: 12;   to: 0;   duration: 190; easing.type: Easing.OutCubic }
                            NumberAnimation { target: contentStage; property: "opacity"; from: 0.28; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                        }

                        // Full-area Flickable with inner horizontal padding so hovered items NEVER clip or bleed under the sidebar
                        Flickable {
                            id: contentFlick
                            anchors.fill: parent
                            contentWidth: width
                            contentHeight: activePageHeight + 52
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            readonly property real innerW: width - 56
                            readonly property real activePageHeight: {
                                if (setWin.activeTab === "profile")       return pageProfile.implicitHeight
                                if (setWin.activeTab === "wifi")          return pageWifi.implicitHeight
                                if (setWin.activeTab === "bluetooth")     return pageBluetooth.implicitHeight
                                if (setWin.activeTab === "phone")         return pagePhone.implicitHeight
                                if (setWin.activeTab === "display")       return pageDisplay.implicitHeight
                                if (setWin.activeTab === "notifications") return pageNotifications.implicitHeight
                                if (setWin.activeTab === "appearance")    return pageAppearance.implicitHeight
                                if (setWin.activeTab === "wallpapers")    return pageWallpapers.implicitHeight
                                if (setWin.activeTab === "widgets")       return pageWidgets.implicitHeight
                                if (setWin.activeTab === "lockscreen")    return pageLockscreen.implicitHeight
                                if (setWin.activeTab === "weather")       return pageWeather.implicitHeight
                                if (setWin.activeTab === "about")         return pageAbout.implicitHeight
                                return 400
                            }

                            // =====================================================
                            // 1. PROFILE SECTION
                            // =====================================================
                            Column {
                                id: pageProfile
                                visible: setWin.activeTab === "profile"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "ACCOUNT"
                                    title: "Profile & Identity"
                                    subtitle: "Upload your profile picture, set your display name, and view session details"
                                }

                                // Hero Profile Card
                                SettingCard {
                                    height: 102

                                    ClippingRectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 68; height: 68
                                        radius: 34
                                        color: Theme.bg
                                        antialiasing: true

                                        Image {
                                            id: heroAvatarImg
                                            anchors.fill: parent
                                            source: setWin.resolvedAvatar
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth: true
                                            mipmap: true
                                            visible: status === Image.Ready
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: heroAvatarImg.status !== Image.Ready
                                            text: setWin.avatarInitial
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 28
                                            font.bold: true
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 34
                                            color: "transparent"
                                            border.color: Theme.accentHi
                                            border.width: 2
                                        }

                                        // Click avatar directly to upload picture
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: setWin.launchAvatarPicker()
                                        }
                                    }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 104
                                        anchors.right: parent.right
                                        anchors.rightMargin: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4

                                        Row {
                                            spacing: 8
                                            Text {
                                                text: Config.profileName || SystemInfoService.username
                                                color: Theme.fg
                                                font.family: Theme.fontMono
                                                font.pixelSize: 17
                                                font.bold: true
                                            }
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: hostTag.implicitWidth + 12
                                                height: 18
                                                radius: 5
                                                color: Theme.accentBg
                                                border.color: Theme.accentSoft
                                                border.width: 1
                                                Text {
                                                    id: hostTag
                                                    anchors.centerIn: parent
                                                    text: SystemInfoService.hostname.toUpperCase()
                                                    color: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                }
                                            }
                                        }

                                        Text {
                                            visible: Config.profileBio.trim().length > 0
                                            width: parent.width
                                            text: Config.profileBio
                                            color: Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: SystemInfoService.osName + "  ·  " + (SystemStatsService.uptimeStr ? ("up " + SystemStatsService.uptimeStr) : "Active Session")
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                GroupLabel { text: "PROFILE DETAILS" }

                                SettingCard {
                                    height: profEditCol.implicitHeight + 28

                                    Column {
                                        id: profEditCol
                                        x: 16; y: 14
                                        width: parent.width - 32
                                        spacing: 14

                                        // Avatar Upload & Options
                                        Column {
                                            width: parent.width
                                            spacing: 7
                                            Text { text: "Profile Picture"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 11 }
                                            Row {
                                                spacing: 8
                                                HudPill {
                                                    prefix: "\udb83\ude09"
                                                    text: "Upload Picture..."
                                                    accentStyle: true
                                                    onClicked: setWin.launchAvatarPicker()
                                                }
                                                HudPill {
                                                    text: "Use Wallpaper"
                                                    enabled: Config.currentWallpaper.length > 0
                                                    opacity: enabled ? 1.0 : 0.45
                                                    onClicked: {
                                                        Config.profileAvatar = Config.currentWallpaper
                                                        Config.save()
                                                    }
                                                }
                                                HudPill {
                                                    visible: SystemInfoService.hasFaceAvatar
                                                    text: "Use ~/.face"
                                                    onClicked: {
                                                        Config.profileAvatar = Config.homeDir + "/.face"
                                                        Config.save()
                                                    }
                                                }
                                                HudPill {
                                                    visible: Config.profileAvatar.length > 0
                                                    text: "Remove"
                                                    onClicked: {
                                                        Config.profileAvatar = ""
                                                        Config.save()
                                                    }
                                                }
                                            }
                                            Text {
                                                visible: Config.profileAvatar.length > 0
                                                width: parent.width
                                                text: Config.profileAvatar
                                                color: Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 9
                                                elide: Text.ElideMiddle
                                            }
                                        }

                                        Hairline {}

                                        // Display Name Input
                                        Column {
                                            width: parent.width
                                            spacing: 5
                                            Text { text: "Display Name"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 11 }
                                            Rectangle {
                                                width: parent.width; height: 36; radius: 8
                                                color: Theme.bg
                                                border.color: nameInput.activeFocus ? Theme.accentHi : Theme.borderSubtle
                                                border.width: 1
                                                TextInput {
                                                    id: nameInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    text: Config.profileName
                                                    color: Theme.fg
                                                    selectionColor: Theme.accentBg
                                                    selectedTextColor: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 12
                                                    clip: true
                                                    onEditingFinished: {
                                                        Config.profileName = text.trim() || SystemInfoService.username
                                                        Config.save()
                                                    }
                                                }
                                            }
                                        }

                                        // Bio / Tagline Input (empty by default!)
                                        Column {
                                            width: parent.width
                                            spacing: 5
                                            Text { text: "Status / Tagline"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 11 }
                                            Rectangle {
                                                width: parent.width; height: 36; radius: 8
                                                color: Theme.bg
                                                border.color: bioInput.activeFocus ? Theme.accentHi : Theme.borderSubtle
                                                border.width: 1

                                                Text {
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: bioInput.text.length === 0
                                                    text: "Optional status or tagline..."
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    opacity: 0.65
                                                }

                                                TextInput {
                                                    id: bioInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    text: Config.profileBio
                                                    color: Theme.fg
                                                    selectionColor: Theme.accentBg
                                                    selectedTextColor: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 12
                                                    clip: true
                                                    onEditingFinished: {
                                                        Config.profileBio = text.trim()
                                                        Config.save()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "SESSION IDENTITY" }

                                SettingCard {
                                    height: idCol.implicitHeight + 24

                                    Column {
                                        id: idCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 8

                                        Repeater {
                                            model: [
                                                { k: "USER",       v: SystemInfoService.username },
                                                { k: "HOSTNAME",   v: SystemInfoService.hostname },
                                                { k: "HOME",       v: Config.homeDir },
                                                { k: "COMPOSITOR", v: "Niri Wayland" }
                                            ]
                                            delegate: Item {
                                                required property var modelData
                                                width: idCol.width
                                                height: 22
                                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: modelData.k; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10; font.letterSpacing: 0.8 }
                                                Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: modelData.v; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 2A. WI-FI SECTION
                            // =====================================================
                            Column {
                                id: pageWifi
                                visible: setWin.activeTab === "wifi"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "CONNECTIVITY"
                                    title: "Wi-Fi"
                                    subtitle: "Connect to wireless networks, manage saved credentials, and inspect signal strength"
                                }

                                // Wi-Fi Radio Master Card
                                SettingCard {
                                    height: wifiMasterCol.implicitHeight + 20

                                    Column {
                                        id: wifiMasterCol
                                        x: 16; y: 10
                                        width: parent.width - 32
                                        spacing: 4

                                        ToggleRow {
                                            icon: SystemInfoService.wifiEnabled ? "\udb82\udd28" : "\udb82\udd2d"
                                            title: "Wi-Fi Radio"
                                            subtitle: SystemInfoService.netConnected
                                                ? ("Connected to " + SystemInfoService.netName + " (" + SystemInfoService.wifiSignal + "%)")
                                                : (SystemInfoService.wifiEnabled ? "Enabled · Not connected" : "Wireless radio disabled")
                                            checked: SystemInfoService.wifiEnabled
                                            onToggled: SystemInfoService.toggleWifi()
                                        }
                                    }
                                }

                                // Inline Wi-Fi Password Prompt
                                SettingCard {
                                    visible: SystemInfoService.wifiNeedPasswordSsid.length > 0
                                    border.color: Theme.accentHi
                                    height: passCol.implicitHeight + 28

                                    Column {
                                        id: passCol
                                        x: 16; y: 14
                                        width: parent.width - 32
                                        spacing: 10

                                        Text {
                                            text: "ENTER PASSWORD FOR  " + SystemInfoService.wifiNeedPasswordSsid
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            font.bold: true
                                            font.letterSpacing: 0.9
                                        }

                                        Item {
                                            width: parent.width
                                            height: 36

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.right: passBtns.left
                                                anchors.rightMargin: 10
                                                height: 36
                                                radius: 8
                                                color: Theme.bg
                                                border.color: wifiPassInput.activeFocus ? Theme.accentHi : Theme.borderSubtle
                                                border.width: 1

                                                Text {
                                                    anchors.left: parent.left; anchors.leftMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: wifiPassInput.text.length === 0
                                                    text: "Wi-Fi passphrase..."
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    opacity: 0.65
                                                }

                                                TextInput {
                                                    id: wifiPassInput
                                                    anchors.left: parent.left; anchors.leftMargin: 12
                                                    anchors.right: eyeBtn.left; anchors.rightMargin: 8
                                                    anchors.top: parent.top; anchors.bottom: parent.bottom
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    echoMode: setWin.showWifiPass ? TextInput.Normal : TextInput.Password
                                                    color: Theme.fg
                                                    selectionColor: Theme.accentBg
                                                    selectedTextColor: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 12
                                                    clip: true
                                                    onAccepted: {
                                                        if (text.length > 0) {
                                                            SystemInfoService.connectWifi(SystemInfoService.wifiNeedPasswordSsid, text, false, true)
                                                            text = ""
                                                        }
                                                    }
                                                }

                                                Text {
                                                    id: eyeBtn
                                                    anchors.right: parent.right; anchors.rightMargin: 10
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: setWin.showWifiPass ? "\udb80\ude09" : "\udb80\ude08"
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 14
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: setWin.showWifiPass = !setWin.showWifiPass
                                                    }
                                                }
                                            }

                                            Row {
                                                id: passBtns
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                HudPill {
                                                    text: "Connect"
                                                    accentStyle: true
                                                    onClicked: {
                                                        if (wifiPassInput.text.length > 0) {
                                                            SystemInfoService.connectWifi(SystemInfoService.wifiNeedPasswordSsid, wifiPassInput.text, false, true)
                                                            wifiPassInput.text = ""
                                                        }
                                                    }
                                                }
                                                HudPill {
                                                    text: "Cancel"
                                                    onClicked: {
                                                        SystemInfoService.wifiNeedPasswordSsid = ""
                                                        wifiPassInput.text = ""
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Wi-Fi Status Message Banner
                                Text {
                                    visible: SystemInfoService.wifiStatusMsg.length > 0
                                    width: parent.width
                                    text: "> " + SystemInfoService.wifiStatusMsg
                                    color: SystemInfoService.wifiBusySsid.length > 0 ? Theme.accentHi : Theme.urgent
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                }

                                // Available Wi-Fi Networks Header
                                Item {
                                    width: parent.width
                                    height: 26
                                    GroupLabel { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "AVAILABLE NETWORKS (" + SystemInfoService.wifiNetworks.length + ")" }
                                    HudPill {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        prefix: "\udb81\udc50"
                                        text: SystemInfoService.wifiScanning ? "Scanning..." : "Rescan"
                                        enabled: SystemInfoService.wifiEnabled && !SystemInfoService.wifiScanning
                                        onClicked: SystemInfoService.scanWifi(true)
                                    }
                                }

                                SettingCard {
                                    height: wifiListCol.implicitHeight + 20

                                    Column {
                                        id: wifiListCol
                                        x: 14; y: 10
                                        width: parent.width - 28
                                        spacing: 6

                                        Text {
                                            visible: !SystemInfoService.wifiEnabled
                                            text: "Turn on Wi-Fi above to view and connect to nearby networks."
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            topPadding: 6; bottomPadding: 6
                                        }

                                        Text {
                                            visible: SystemInfoService.wifiEnabled && SystemInfoService.wifiNetworks.length === 0
                                            text: SystemInfoService.wifiScanning ? "Scanning wireless spectrum..." : "No networks found. Click Rescan."
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            topPadding: 6; bottomPadding: 6
                                        }

                                        Repeater {
                                            model: SystemInfoService.wifiEnabled ? SystemInfoService.wifiNetworks : []
                                            delegate: Rectangle {
                                                id: wnRow
                                                required property var modelData
                                                readonly property bool isBusy: SystemInfoService.wifiBusySsid === modelData.ssid
                                                width: wifiListCol.width
                                                height: 46
                                                radius: 8
                                                color: modelData.inUse ? Theme.accentBg : (wnMa.containsMouse ? Theme.surfaceHover : Theme.bg)
                                                border.color: modelData.inUse ? Theme.accentSoft : Theme.borderSubtle
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: 110 } }

                                                Text {
                                                    anchors.left: parent.left; anchors.leftMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: SystemInfoService.wifiSignalIcon(wnRow.modelData.signal)
                                                    color: wnRow.modelData.inUse ? Theme.accentHi : Theme.fgMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 15
                                                }

                                                Column {
                                                    anchors.left: parent.left; anchors.leftMargin: 38
                                                    anchors.right: parent.right; anchors.rightMargin: 124
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 1
                                                    Text {
                                                        width: parent.width
                                                        text: wnRow.modelData.ssid
                                                        color: wnRow.modelData.inUse ? Theme.fg : Theme.fgMuted
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 12
                                                        font.bold: wnRow.modelData.inUse
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        text: (wnRow.modelData.inUse ? "Connected" : (wnRow.modelData.saved ? "Saved" : (wnRow.modelData.secured ? wnRow.modelData.security : "Open"))) + " · " + wnRow.modelData.signal + "%"
                                                        color: wnRow.modelData.inUse ? Theme.accentHi : Theme.fgDim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 9
                                                    }
                                                }

                                                HudPill {
                                                    anchors.right: parent.right; anchors.rightMargin: 10
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: wnRow.isBusy ? "..." : (wnRow.modelData.inUse ? "Disconnect" : "Connect")
                                                    active: wnRow.modelData.inUse
                                                    onClicked: {
                                                        if (wnRow.modelData.inUse) {
                                                            SystemInfoService.disconnectWifi(wnRow.modelData.ssid)
                                                        } else if (wnRow.modelData.secured && !wnRow.modelData.saved) {
                                                            SystemInfoService.wifiNeedPasswordSsid = wnRow.modelData.ssid
                                                            wifiPassInput.text = ""
                                                            wifiPassInput.forceActiveFocus()
                                                        } else {
                                                            SystemInfoService.connectWifi(wnRow.modelData.ssid, "", wnRow.modelData.saved, wnRow.modelData.secured)
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: wnMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    acceptedButtons: Qt.NoButton
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 2B. BLUETOOTH SECTION
                            // =====================================================
                            Column {
                                id: pageBluetooth
                                visible: setWin.activeTab === "bluetooth"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "CONNECTIVITY"
                                    title: "Bluetooth"
                                    subtitle: "Pair headphones, controllers, and wireless peripherals via native BlueZ"
                                }

                                // Bluetooth Adapter Master Card
                                SettingCard {
                                    height: btMasterCol.implicitHeight + 20

                                    Column {
                                        id: btMasterCol
                                        x: 16; y: 10
                                        width: parent.width - 32
                                        spacing: 4

                                        ToggleRow {
                                            icon: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
                                            title: "Bluetooth Adapter"
                                            subtitle: SystemInfoService.btEnabled
                                                ? (SystemInfoService.btDiscovering ? "Scanning for nearby devices..." : (SystemInfoService.btDevices.length + " known devices"))
                                                : "Adapter powered off"
                                            checked: SystemInfoService.btEnabled
                                            onToggled: SystemInfoService.toggleBluetooth()
                                        }
                                    }
                                }

                                // Bluetooth Devices Header
                                Item {
                                    width: parent.width
                                    height: 26
                                    GroupLabel { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "DEVICES (" + SystemInfoService.btDevices.length + ")" }
                                    HudPill {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        prefix: "\udb80\udcaf"
                                        text: SystemInfoService.btDiscovering ? "Stop Scan" : "Scan Devices"
                                        active: SystemInfoService.btDiscovering
                                        onClicked: SystemInfoService.toggleBtScan()
                                    }
                                }

                                SettingCard {
                                    height: btListCol.implicitHeight + 20

                                    Column {
                                        id: btListCol
                                        x: 14; y: 10
                                        width: parent.width - 28
                                        spacing: 6

                                        Text {
                                            visible: !SystemInfoService.btEnabled
                                            text: "Turn on Bluetooth above to pair or connect audio and input devices."
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            topPadding: 6; bottomPadding: 6
                                        }

                                        Text {
                                            visible: SystemInfoService.btEnabled && SystemInfoService.btDevices.length === 0
                                            text: SystemInfoService.btDiscovering ? "Discovering nearby Bluetooth devices..." : "No paired devices yet. Click Scan Devices."
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            topPadding: 6; bottomPadding: 6
                                        }

                                        Repeater {
                                            model: SystemInfoService.btEnabled ? SystemInfoService.btDevices : []
                                            delegate: Rectangle {
                                                id: btRow
                                                required property var modelData
                                                width: btListCol.width
                                                height: 46
                                                radius: 8
                                                color: modelData.connected ? Theme.accentBg : (btMa.containsMouse ? Theme.surfaceHover : Theme.bg)
                                                border.color: modelData.connected ? Theme.accentSoft : Theme.borderSubtle
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: 110 } }

                                                Text {
                                                    anchors.left: parent.left; anchors.leftMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: SystemInfoService.btDeviceIcon(btRow.modelData)
                                                    color: btRow.modelData.connected ? Theme.accentHi : Theme.fgMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 15
                                                }

                                                Column {
                                                    anchors.left: parent.left; anchors.leftMargin: 38
                                                    anchors.right: btActRow.left; anchors.rightMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 1
                                                    Text {
                                                        width: parent.width
                                                        text: btRow.modelData.name || btRow.modelData.address
                                                        color: Theme.fg
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 12
                                                        font.bold: !!btRow.modelData.connected
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        text: (btRow.modelData.connected ? "Connected" : (btRow.modelData.paired ? "Paired" : "Available")) + " · " + (btRow.modelData.address || "")
                                                        color: btRow.modelData.connected ? Theme.accentHi : Theme.fgDim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 9
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Row {
                                                    id: btActRow
                                                    anchors.right: parent.right; anchors.rightMargin: 10
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 6

                                                    HudPill {
                                                        visible: !!btRow.modelData.paired
                                                        text: "Forget"
                                                        onClicked: SystemInfoService.btForget(btRow.modelData)
                                                    }

                                                    HudPill {
                                                        text: btRow.modelData.connected ? "Disconnect" : (btRow.modelData.paired ? "Connect" : "Pair")
                                                        active: !!btRow.modelData.connected
                                                        onClicked: SystemInfoService.btConnect(btRow.modelData)
                                                    }
                                                }

                                                MouseArea {
                                                    id: btMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    acceptedButtons: Qt.NoButton
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 2C. PHONE LINK SECTION (STAGING HUB FOR LAPTOP <-> PHONE)
                            // =====================================================
                            Column {
                                id: pagePhone
                                visible: setWin.activeTab === "phone"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "CONNECTIVITY"
                                    title: "Phone Link"
                                    subtitle: "Dedicated hub for bridging your phone with " + SystemInfoService.hostname + " (notifications, clipboard, files, screen mirror)"
                                }

                                // Hero Phone Status Card
                                SettingCard {
                                    height: 104

                                    Rectangle {
                                        anchors.left: parent.left; anchors.leftMargin: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 58; height: 58; radius: 14
                                        color: Theme.bg
                                        border.color: Theme.accentSoft
                                        border.width: 1

                                        Text {
                                            anchors.centerIn: parent
                                            text: "\udb80\udd1c"
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 28
                                        }
                                    }

                                    Column {
                                        anchors.left: parent.left; anchors.leftMargin: 92
                                        anchors.right: phoneBadge.left; anchors.rightMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4

                                        Text {
                                            text: "No Phone Linked Yet"
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 15
                                            font.bold: true
                                        }
                                        Text {
                                            width: parent.width
                                            text: "Space reserved for KDE Connect / Valent / ADB + scrcpy integration."
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    Rectangle {
                                        id: phoneBadge
                                        anchors.right: parent.right; anchors.rightMargin: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: pbTxt.implicitWidth + 18
                                        height: 26
                                        radius: 7
                                        color: Theme.accentBg
                                        border.color: Theme.accentSoft
                                        border.width: 1

                                        Text {
                                            id: pbTxt
                                            anchors.centerIn: parent
                                            text: "READY TO WIRE"
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            font.bold: true
                                            font.letterSpacing: 0.9
                                        }
                                    }
                                }

                                GroupLabel { text: "PLANNED BRIDGE MODULES" }

                                Grid {
                                    width: parent.width
                                    columns: 2
                                    rowSpacing: 10
                                    columnSpacing: 10

                                    Repeater {
                                        model: [
                                            { icon: "\udb80\udc9a", title: "Notification Mirror",  desc: "Forward phone alerts straight into obsidian desktop toasts & reply inline" },
                                            { icon: "\udb80\udd4c", title: "Shared Clipboard",     desc: "Two-way copy/paste bridge synced with cliphist" },
                                            { icon: "\udb80\udda7", title: "Wireless File Drop",   desc: "Send photos, links, and files between phone and laptop over LAN" },
                                            { icon: "\udb80\udce0", title: "Screen Mirror & Calls", desc: "Launch scrcpy display mirror, battery telemetry, and ring-to-find" }
                                        ]
                                        delegate: SettingCard {
                                            required property var modelData
                                            width: Math.floor((pagePhone.width - 10) / 2)
                                            height: 86

                                            Rectangle {
                                                x: 14; y: 14
                                                width: 30; height: 30; radius: 8
                                                color: Theme.bg
                                                border.color: Theme.borderSubtle
                                                border.width: 1
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.icon
                                                    color: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 14
                                                }
                                            }

                                            Column {
                                                anchors.left: parent.left; anchors.leftMargin: 54
                                                anchors.right: parent.right; anchors.rightMargin: 14
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 3
                                                Text {
                                                    width: parent.width
                                                    text: modelData.title
                                                    color: Theme.fg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width
                                                    text: modelData.desc
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    wrapMode: Text.WordWrap
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "SUPPORTED BACKENDS (UPCOMING)" }

                                SettingCard {
                                    height: 62

                                    Row {
                                        anchors.left: parent.left; anchors.leftMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Repeater {
                                            model: ["KDE Connect (D-Bus)", "Valent", "ADB · scrcpy"]
                                            delegate: Rectangle {
                                                required property string modelData
                                                width: bkTxt.implicitWidth + 18
                                                height: 28
                                                radius: 7
                                                color: Theme.bg
                                                border.color: Theme.borderSubtle
                                                border.width: 1
                                                Text {
                                                    id: bkTxt
                                                    anchors.centerIn: parent
                                                    text: modelData
                                                    color: Theme.fgMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 3. DISPLAY & SOUND SECTION
                            // =====================================================
                            Column {
                                id: pageDisplay
                                visible: setWin.activeTab === "display"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "DEVICE"
                                    title: "Display & Sound"
                                    subtitle: "Brightness, wlsunset eye comfort, PipeWire volume, and on-screen indicators"
                                }

                                GroupLabel { text: "DISPLAY" }

                                SettingCard {
                                    height: dispCol.implicitHeight + 24

                                    Column {
                                        id: dispCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 10

                                        Column {
                                            width: parent.width
                                            spacing: 6
                                            Item {
                                                width: parent.width; height: 18
                                                Text { anchors.left: parent.left; text: "\udb80\udce0  Backlight Brightness"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                                Text { anchors.right: parent.right; text: BrightnessService.percent + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: BrightnessService.level
                                                onMoved: val => BrightnessService.setPercent(val * 100)
                                            }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb81\udd94"
                                            title: "Night Light (wlsunset)"
                                            subtitle: SystemInfoService.nightLightEnabled ? ("Active at " + Config.nightLightTemp + "K warm tint") : "Reduces blue light for late sessions"
                                            checked: SystemInfoService.nightLightEnabled
                                            onToggled: SystemInfoService.toggleNightLight()
                                        }

                                        Item {
                                            width: parent.width
                                            height: 32
                                            Text {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Color Temperature"
                                                color: Theme.fgMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 11
                                            }
                                            Row {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { k: 3200, label: "3200K" },
                                                        { k: 3800, label: "3800K" },
                                                        { k: 4500, label: "4500K" },
                                                        { k: 5200, label: "5200K" }
                                                    ]
                                                    delegate: HudPill {
                                                        required property var modelData
                                                        text: modelData.label
                                                        active: Config.nightLightTemp === modelData.k
                                                        onClicked: SystemInfoService.setNightLightTemp(modelData.k)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "AUDIO & OVERLAYS" }

                                SettingCard {
                                    height: sndCol.implicitHeight + 24

                                    Column {
                                        id: sndCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 10

                                        Column {
                                            width: parent.width
                                            spacing: 6
                                            Item {
                                                width: parent.width; height: 18
                                                Text {
                                                    anchors.left: parent.left
                                                    text: (AudioService.muted ? "\udb81\udd81" : "\udb81\udd7e") + "  Output Volume"
                                                    color: AudioService.muted ? Theme.urgent : Theme.fg
                                                    font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true
                                                }
                                                Text {
                                                    anchors.right: parent.right
                                                    text: AudioService.muted ? "MUTED" : (AudioService.volumePercent + "%")
                                                    color: AudioService.muted ? Theme.urgent : Theme.accentHi
                                                    font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true
                                                }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: AudioService.muted ? 0 : Math.min(1.0, AudioService.volume)
                                                muted: AudioService.muted
                                                onMoved: val => AudioService.setVolume(val)
                                            }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: AudioService.muted ? "\udb81\udd81" : "\udb81\udd7e"
                                            title: "Mute Output Audio"
                                            subtitle: AudioService.muted ? "Speakers / headphones silenced" : "Audio output active"
                                            checked: AudioService.muted
                                            onToggled: AudioService.toggleMute()
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: AudioService.micMuted ? "\udb80\udf6d" : "\udb80\udf6c"
                                            title: "Mute Microphone"
                                            subtitle: AudioService.micMuted ? "Input capture muted" : "Microphone live"
                                            checked: AudioService.micMuted
                                            onToggled: AudioService.toggleMicMute()
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb80\udf79"
                                            title: "Volume & Brightness OSD"
                                            subtitle: "Bottom concave obsidian notch meter on media key changes"
                                            checked: Config.osdEnabled
                                            onToggled: { Config.osdEnabled = !Config.osdEnabled; Config.save() }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 4. NOTIFICATIONS SECTION
                            // =====================================================
                            Column {
                                id: pageNotifications
                                visible: setWin.activeTab === "notifications"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "DEVICE"
                                    title: "Notifications"
                                    subtitle: "Built-in obsidian toast daemon, Do Not Disturb, and alert history"
                                }

                                SettingCard {
                                    height: notifCol.implicitHeight + 20

                                    Column {
                                        id: notifCol
                                        x: 16; y: 10
                                        width: parent.width - 32
                                        spacing: 4

                                        ToggleRow {
                                            icon: Config.dndEnabled ? "\udb80\udc9b" : "\udb80\udc9a"
                                            title: "Do Not Disturb"
                                            subtitle: Config.dndEnabled ? "Popup toasts suppressed (still logged in Control Center)" : "Incoming desktop toasts displayed top-right"
                                            checked: Config.dndEnabled
                                            onToggled: { Config.dndEnabled = !Config.dndEnabled; Config.save() }
                                        }
                                    }
                                }

                                GroupLabel { text: "QUEUE & DIAGNOSTICS" }

                                SettingCard {
                                    height: 76

                                    Column {
                                        anchors.left: parent.left; anchors.leftMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Text {
                                            text: NotificationService.count + " Stored Notifications"
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 13
                                            font.bold: true
                                        }
                                        Text {
                                            text: "Manage full history inside Control Center (Mod+N)"
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                        }
                                    }

                                    Row {
                                        anchors.right: parent.right; anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8
                                        HudPill {
                                            text: "Send Test"
                                            accentStyle: true
                                            onClicked: NotificationService.sendTest()
                                        }
                                        HudPill {
                                            text: "Clear All"
                                            enabled: NotificationService.count > 0
                                            opacity: enabled ? 1.0 : 0.45
                                            onClicked: NotificationService.clearAll()
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 5. APPEARANCE & THEMES SECTION
                            // =====================================================
                            Column {
                                id: pageAppearance
                                visible: setWin.activeTab === "appearance"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "PERSONALIZATION"
                                    title: "Appearance & Themes"
                                    subtitle: "Curated obsidian presets, custom accent tints, and live Matugen wallpaper extraction"
                                }

                                // Active Palette & Color Engine Card
                                SettingCard {
                                    height: engCol.implicitHeight + 24

                                    Column {
                                        id: engCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 12

                                        Item {
                                            width: parent.width; height: 28
                                            Row {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 8
                                                Repeater {
                                                    model: [Theme.bg, Theme.surface, Theme.surfaceAlt, Theme.border, Theme.fgDim, Theme.fg, Theme.accentSoft, Theme.accent, Theme.accentHi]
                                                    delegate: Rectangle {
                                                        required property color modelData
                                                        width: 26; height: 26; radius: 6
                                                        color: modelData
                                                        border.color: Theme.border
                                                        border.width: 1
                                                    }
                                                }
                                            }
                                            Text {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: Theme.activeName.toUpperCase()
                                                color: Theme.accentHi
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                font.bold: true
                                                font.letterSpacing: 1.0
                                            }
                                        }

                                        Hairline {}

                                        Item {
                                            width: parent.width; height: 32
                                            Text {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Color Engine"
                                                color: Theme.fg
                                                font.family: Theme.fontMono
                                                font.pixelSize: 12
                                                font.bold: true
                                            }
                                            Row {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 8
                                                HudPill {
                                                    text: "Static Preset"
                                                    active: Config.themeMode === "static"
                                                    onClicked: Theme.applyStatic(Config.themePreset)
                                                }
                                                HudPill {
                                                    text: "Matugen (Wallpaper)"
                                                    active: Config.themeMode === "matugen"
                                                    onClicked: Theme.applyMatugen(Config.currentWallpaper)
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "OBSIDIAN THEME PRESETS" }

                                // 3x2 Visual Theme Preset Cards (clean border/glow hover with ZERO horizontal overflow!)
                                Grid {
                                    width: parent.width
                                    columns: 3
                                    rowSpacing: 10
                                    columnSpacing: 10

                                    Repeater {
                                        model: Theme.presets
                                        delegate: Rectangle {
                                            id: preCard
                                            required property var modelData
                                            readonly property bool act: Config.themeMode === "static" && Config.themePreset === modelData.id

                                            width: Math.floor((pageAppearance.width - 20) / 3)
                                            height: 82
                                            radius: 10
                                            clip: true
                                            color: act ? Theme.accentBg : (pcMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                            border.color: act ? Theme.accentHi : (pcMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle)
                                            border.width: act ? 1.5 : 1
                                            Behavior on color { ColorAnimation { duration: 130 } }
                                            Behavior on border.color { ColorAnimation { duration: 130 } }

                                            // Top accent sheen on hover / active (clipped cleanly inside card)
                                            Rectangle {
                                                anchors.top: parent.top
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: preCard.act ? 56 : (pcMa.containsMouse ? 36 : 0)
                                                height: 2
                                                radius: 1
                                                color: preCard.modelData.accentHi
                                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                            }

                                            Row {
                                                x: 14; y: 14
                                                spacing: 5
                                                Rectangle { width: 18; height: 12; radius: 4; color: preCard.modelData.bg; border.color: Theme.border; border.width: 1 }
                                                Rectangle { width: 18; height: 12; radius: 4; color: preCard.modelData.surface; border.color: Theme.border; border.width: 1 }
                                                Rectangle { width: 18; height: 12; radius: 4; color: preCard.modelData.accent }
                                                Rectangle { width: 18; height: 12; radius: 4; color: preCard.modelData.accentHi }
                                            }

                                            Rectangle {
                                                visible: preCard.act
                                                anchors.right: parent.right; anchors.rightMargin: 12
                                                anchors.top: parent.top; anchors.topMargin: 16
                                                width: 8; height: 8; radius: 4
                                                color: Theme.accentHi
                                            }

                                            Column {
                                                x: 14; y: 36
                                                width: parent.width - 28
                                                spacing: 2
                                                Text {
                                                    width: parent.width
                                                    text: preCard.modelData.label
                                                    color: Theme.fg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    width: parent.width
                                                    text: preCard.modelData.sub
                                                    color: preCard.act ? Theme.accentHi : Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: pcMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Theme.applyStatic(preCard.modelData.id)
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "QUICK ACCENT TINT" }

                                SettingCard {
                                    height: 68

                                    Row {
                                        anchors.left: parent.left; anchors.leftMargin: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 16

                                        Repeater {
                                            model: Theme.accentSwatches
                                            delegate: Item {
                                                id: swItem
                                                required property var modelData
                                                readonly property bool act: String(Theme.accentHi).toUpperCase() === modelData.hi.toUpperCase()
                                                width: 50; height: 46

                                                Rectangle {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 3
                                                    width: 24; height: 24; radius: 12
                                                    color: swItem.modelData.hi
                                                    border.color: swItem.act ? Theme.fg : Theme.borderSubtle
                                                    border.width: swItem.act ? 2 : 1
                                                    scale: swDotMa.pressed ? 0.88 : (swDotMa.containsMouse ? 1.12 : 1.0)
                                                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }
                                                }

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.bottom: parent.bottom
                                                    text: swItem.modelData.name
                                                    color: swItem.act ? Theme.fg : Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 9
                                                }

                                                MouseArea {
                                                    id: swDotMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Theme.applyAccentSwatch(swItem.modelData)
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "SYSTEM-WIDE PROPAGATION" }

                                SettingCard {
                                    height: syncCol.implicitHeight + 20

                                    Column {
                                        id: syncCol
                                        x: 16; y: 10
                                        width: parent.width - 32
                                        spacing: 6

                                        ToggleRow {
                                            icon: "\udb81\udc56"
                                            title: "Sync Layer 4 Apps"
                                            subtitle: "Write active colors to Niri, Ghostty, GTK 3/4, Qt5ct/Qt6ct, and btop"
                                            checked: Config.syncLayer4Apps
                                            onToggled: { Config.syncLayer4Apps = !Config.syncLayer4Apps; Config.save() }
                                        }
                                    }
                                }

                                Text {
                                    visible: Theme.lastError.length > 0
                                    width: parent.width
                                    text: "> " + Theme.lastError
                                    color: Theme.urgent
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                }
                            }

                            // =====================================================
                            // 6. WALLPAPER & STYLE SECTION
                            // =====================================================
                            Column {
                                id: pageWallpapers
                                visible: setWin.activeTab === "wallpapers"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "PERSONALIZATION"
                                    title: "Wallpaper & Style"
                                    subtitle: "Live awww wallpaper transitions, scaling filters, and dynamic Matugen triggers"
                                }

                                SettingCard {
                                    height: 132

                                    ClippingRectangle {
                                        anchors.left: parent.left; anchors.leftMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 188; height: 104
                                        radius: 9
                                        color: Theme.bg
                                        antialiasing: true

                                        Image {
                                            id: wpPreviewImg
                                            anchors.fill: parent
                                            source: Config.currentWallpaper ? ("file://" + Config.currentWallpaper) : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth: true
                                            mipmap: true
                                            visible: status === Image.Ready && !Config.wpFxNeedsPixel
                                        }

                                        MultiEffect {
                                            anchors.fill: parent
                                            visible: wpPreviewImg.status === Image.Ready && Config.wpFxNeedsPixel
                                            source: wpPreviewImg
                                            autoPaddingEnabled: false
                                            blurEnabled: Config.wpFxBlur > 0.005
                                            blur: Config.wpFxBlur
                                            blurMax: 32
                                            contrast: Config.wpFxContrast
                                            saturation: Config.wpFxSaturation
                                            colorization: Config.wpFxTint
                                            colorizationColor: Theme.accent
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            visible: Config.wpFxDim > 0.005
                                            color: Qt.rgba(0.02, 0.02, 0.03, Config.wpFxDim)
                                        }

                                        Canvas {
                                            anchors.fill: parent
                                            visible: Config.wpFxVignette > 0.005
                                            property real s: Config.wpFxVignette
                                            onSChanged: requestPaint()
                                            onPaint: {
                                                const ctx = getContext("2d")
                                                ctx.reset()
                                                if (s <= 0.005) return
                                                const g = ctx.createRadialGradient(width / 2, height / 2, height * 0.2, width / 2, height / 2, width * 0.7)
                                                g.addColorStop(0.0, "transparent")
                                                g.addColorStop(1.0, Qt.rgba(0.01, 0.01, 0.02, s * 0.85))
                                                ctx.fillStyle = g
                                                ctx.fillRect(0, 0, width, height)
                                            }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: wpPreviewImg.status !== Image.Ready
                                            text: "\udb83\ude09"
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 28
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 9
                                            color: "transparent"
                                            border.color: Theme.borderSubtle
                                            border.width: 1
                                        }
                                    }

                                    Column {
                                        anchors.left: parent.left; anchors.leftMargin: 220
                                        anchors.right: parent.right; anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 10

                                        Column {
                                            width: parent.width
                                            spacing: 2
                                            Text {
                                                width: parent.width
                                                text: Config.currentWallpaper ? Config.currentWallpaper.split("/").pop() : "No Wallpaper Selected"
                                                color: Theme.fg
                                                font.family: Theme.fontMono
                                                font.pixelSize: 13
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: Config.wallpaperDir
                                                color: Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                elide: Text.ElideMiddle
                                            }
                                        }

                                        Row {
                                            spacing: 8
                                            HudPill {
                                                prefix: "\udb83\ude09"
                                                text: "Open Wallpaper Studio"
                                                accentStyle: true
                                                onClicked: ShellState.toggleExclusive("wallpaperOpen")
                                            }
                                            HudPill {
                                                prefix: "\udb81\udc9f"
                                                text: "Random"
                                                onClicked: WallpaperService.applyRandom(null)
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "AWWW TRANSITION ENGINE" }

                                SettingCard {
                                    height: wpFxCol.implicitHeight + 24

                                    Column {
                                        id: wpFxCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 12

                                        Item {
                                            width: parent.width; height: 32
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Transition"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: ["grow", "outer", "wipe", "wave", "fade", "random"]
                                                    delegate: HudPill {
                                                        required property string modelData
                                                        text: modelData
                                                        active: Config.wallpaperTransition === modelData
                                                        onClicked: { Config.wallpaperTransition = modelData; Config.save() }
                                                    }
                                                }
                                            }
                                        }

                                        Hairline {}

                                        Item {
                                            width: parent.width; height: 32
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Duration"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: [0.5, 1.1, 1.8, 2.6]
                                                    delegate: HudPill {
                                                        required property real modelData
                                                        text: modelData + "s"
                                                        active: Math.abs(Config.wallpaperDuration - modelData) < 0.05
                                                        onClicked: { Config.wallpaperDuration = modelData; Config.save() }
                                                    }
                                                }
                                            }
                                        }

                                        Hairline {}

                                        Item {
                                            width: parent.width; height: 32
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Resize Mode"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: ["crop", "fit", "stretch"]
                                                    delegate: HudPill {
                                                        required property string modelData
                                                        text: modelData
                                                        active: Config.wallpaperResize === modelData
                                                        onClicked: { Config.wallpaperResize = modelData; Config.save() }
                                                    }
                                                }
                                            }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb80\udfd8"
                                            title: "Auto-Matugen on Wallpaper Pick"
                                            subtitle: "Regenerate dusty-obsidian palette whenever a new wallpaper is applied"
                                            checked: Config.matugenOnWallpaper
                                            onToggled: { Config.matugenOnWallpaper = !Config.matugenOnWallpaper; Config.save() }
                                        }
                                    }
                                }

                                // Live GPU Wallpaper Overlays & FX Controls
                                Item {
                                    width: parent.width
                                    height: 26
                                    GroupLabel { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "WALLPAPER OVERLAYS & FX" }
                                    HudPill {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Reset All"
                                        enabled: Config.wpFxAnyActive
                                        opacity: enabled ? 1.0 : 0.45
                                        onClicked: Config.applyWallpaperFxPreset("clean")
                                    }
                                }

                                SettingCard {
                                    height: wpOverlayCol.implicitHeight + 26

                                    Column {
                                        id: wpOverlayCol
                                        x: 16; y: 13
                                        width: parent.width - 32
                                        spacing: 12

                                        // 1-Click FX Presets
                                        Item {
                                            width: parent.width; height: 32
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "FX Preset"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { id: "clean",   label: "Clean" },
                                                        { id: "noir",    label: "Noir" },
                                                        { id: "frosted", label: "Frosted" },
                                                        { id: "rose",    label: "Dusty Rose" },
                                                        { id: "glitch",  label: "VHS Glitch" }
                                                    ]
                                                    delegate: HudPill {
                                                        required property var modelData
                                                        text: modelData.label
                                                        active: Config.wpFxPreset === modelData.id
                                                        onClicked: Config.applyWallpaperFxPreset(modelData.id)
                                                    }
                                                }
                                            }
                                        }

                                        Hairline {}

                                        // Glitch Mode
                                        Item {
                                            width: parent.width; height: 32
                                            Column {
                                                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 1
                                                Text { text: "Live Glitch Burst"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                                Text { text: "Periodic RGB chromatic split, slice tears, and VHS scan bars"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 9 }
                                            }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { id: "off",    label: "Off" },
                                                        { id: "subtle", label: "Subtle" },
                                                        { id: "heavy",  label: "Heavy" }
                                                    ]
                                                    delegate: HudPill {
                                                        required property var modelData
                                                        text: modelData.label
                                                        active: Config.wpFxGlitch === modelData.id
                                                        onClicked: {
                                                            Config.wpFxGlitch = modelData.id
                                                            Config.wpFxPreset = "custom"
                                                            Config.save()
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Hairline {}

                                        // Blur Slider (0% .. 100%)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Gaussian Blur"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round(Config.wpFxBlur * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.wpFxBlur
                                                onMoved: val => { Config.wpFxBlur = val; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }
                                        }

                                        // Dim Slider (0% .. 85%)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Dim / Darken"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round((Config.wpFxDim / 0.85) * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.wpFxDim / 0.85
                                                onMoved: val => { Config.wpFxDim = val * 0.85; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }
                                        }

                                        // Contrast Slider (-50% .. +80%)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Contrast"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text {
                                                    anchors.right: parent.right
                                                    text: (Config.wpFxContrast >= 0 ? "+" : "") + Math.round(Config.wpFxContrast * 100) + "%"
                                                    color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true
                                                }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: (Config.wpFxContrast + 0.5) / 1.3
                                                onMoved: val => {
                                                    const raw = val * 1.3 - 0.5
                                                    Config.wpFxContrast = Math.abs(raw) < 0.03 ? 0.0 : raw
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }
                                        }

                                        // Saturation Slider (-100% Grayscale .. +80% Vivid)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Saturation (Left = Monochrome)"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text {
                                                    anchors.right: parent.right
                                                    text: (Config.wpFxSaturation >= 0 ? "+" : "") + Math.round(Config.wpFxSaturation * 100) + "%"
                                                    color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true
                                                }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: (Config.wpFxSaturation + 1.0) / 1.8
                                                onMoved: val => {
                                                    const raw = val * 1.8 - 1.0
                                                    Config.wpFxSaturation = Math.abs(raw) < 0.03 ? 0.0 : raw
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }
                                        }

                                        // Theme Accent Tint Slider (0% .. 60%)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Theme Accent Tint"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round((Config.wpFxTint / 0.6) * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.wpFxTint / 0.6
                                                onMoved: val => { Config.wpFxTint = val * 0.6; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }
                                        }

                                        // Vignette Slider (0% .. 100%)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Vignette"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round(Config.wpFxVignette * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.wpFxVignette
                                                onMoved: val => { Config.wpFxVignette = val; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }
                                        }

                                        // CRT Scanlines Slider (0% .. 100%)
                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "CRT Scanlines"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round(Config.wpFxScanlines * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.wpFxScanlines
                                                onMoved: val => { Config.wpFxScanlines = val; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 7. WIDGETS & SHELL SECTION
                            // =====================================================
                            Column {
                                id: pageWidgets
                                visible: setWin.activeTab === "widgets"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "PERSONALIZATION"
                                    title: "Widgets & Shell"
                                    subtitle: "Configure left rail modules, workspace indicators, live audio spectrum, and top command dock"
                                }

                                GroupLabel { text: "LEFT OBSIDIAN RAIL" }

                                SettingCard {
                                    height: railCol.implicitHeight + 24

                                    Column {
                                        id: railCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 10

                                        Item {
                                            width: parent.width; height: 34
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Workspace Style"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                HudPill { text: "Morph Pills"; active: Config.workspaceStyle === "dots"; onClicked: { Config.workspaceStyle = "dots"; Config.save() } }
                                                HudPill { text: "Korean (일/이)"; active: Config.workspaceStyle === "korean"; onClicked: { Config.workspaceStyle = "korean"; Config.save() } }
                                                HudPill { text: "Numeric"; active: Config.workspaceStyle === "numeric"; onClicked: { Config.workspaceStyle = "numeric"; Config.save() } }
                                            }
                                        }

                                        Hairline {}

                                        Item {
                                            width: parent.width; height: 34
                                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "Clock Format"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                            Row {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                HudPill { text: "24-Hour"; active: Config.clock24h; onClicked: { Config.clock24h = true; Config.save() } }
                                                HudPill { text: "12-Hour"; active: !Config.clock24h; onClicked: { Config.clock24h = false; Config.save() } }
                                            }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb81\udf5a"
                                            title: "Vertical Audio Visualizer"
                                            subtitle: "14-band live PipeWire spectrum bars below workspace indicators"
                                            checked: Config.showVisualizer
                                            onToggled: { Config.showVisualizer = !Config.showVisualizer; Config.save() }
                                        }
                                    }
                                }

                                GroupLabel { text: "TOP CONCAVE NOTCH & COMMAND DOCK" }

                                SettingCard {
                                    height: dockCol.implicitHeight + 24

                                    Column {
                                        id: dockCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 10

                                        ToggleRow {
                                            icon: "\udb81\udd70"
                                            title: "Top Concave Notch"
                                            subtitle: "Show ambient media / clock notch anchored at top screen center"
                                            checked: Config.showMediaInBar
                                            onToggled: { Config.showMediaInBar = !Config.showMediaInBar; Config.save() }
                                        }

                                        Hairline {}

                                        Item {
                                            width: parent.width; height: 36
                                            Column {
                                                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                                spacing: 2
                                                Text { text: "Command Dock (Overview / Media / Perf)"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                                Text { text: "Shortcut: Mod+D · Switch tabs with 1, 2, 3"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                            }
                                            HudPill {
                                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                text: "Open Dock"
                                                accentStyle: true
                                                onClicked: ShellState.toggleExclusive("dashboardOpen")
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "LIVE DESKTOP WIDGETS" }

                                SettingCard {
                                    height: deskWCol.implicitHeight + 24

                                    Column {
                                        id: deskWCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 8

                                        ToggleRow {
                                            icon: "\udb81\udd70"
                                            title: "Desktop Widgets Layer"
                                            subtitle: "Live elements rendered directly over your wallpaper"
                                            checked: Config.widgetsEnabled
                                            onToggled: { Config.widgetsEnabled = !Config.widgetsEnabled; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb80\udd50"
                                            title: "Greeting & Clock"
                                            subtitle: "Time-of-day greeting, display name, and live date"
                                            checked: Config.widgetGreeting
                                            onToggled: { Config.widgetGreeting = !Config.widgetGreeting; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb82\udce6"
                                            title: "Memory Vault Graph"
                                            subtitle: VaultService.found
                                                ? (VaultService.noteCount + " notes · " + VaultService.vaultPath.split("/").pop())
                                                : "Obsidian constellation & latest recalled note"
                                            checked: Config.widgetVault
                                            onToggled: { Config.widgetVault = !Config.widgetVault; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb81\udf5a"
                                            title: "Synced Lyrics"
                                            subtitle: "Playback-synced LRC lines via lrclib.net while media plays"
                                            checked: Config.widgetLyrics
                                            onToggled: { Config.widgetLyrics = !Config.widgetLyrics; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb81\udc1f"
                                            title: "Countdown Rings"
                                            subtitle: "Day, Week, Month, and Birthday circular progress arcs"
                                            checked: Config.widgetCountdowns
                                            onToggled: { Config.widgetCountdowns = !Config.widgetCountdowns; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb81\udcc5"
                                            title: "System 60s Waveform"
                                            subtitle: "Rolling 60-second CPU, RAM, and Temperature spline chart"
                                            checked: Config.widgetSystem
                                            onToggled: { Config.widgetSystem = !Config.widgetSystem; Config.save() }
                                        }

                                        Hairline {}

                                        // Birthday Date Input (MM-DD)
                                        Item {
                                            width: parent.width
                                            height: 36

                                            Column {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 1
                                                Text { text: "Birthday Date (MM-DD)"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                                Text { text: "Shown on the 4th Countdown Ring"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                            }

                                            Row {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 8

                                                Rectangle {
                                                    width: 96; height: 32; radius: 7
                                                    color: Theme.bg
                                                    border.color: bdayInput.activeFocus ? Theme.accentHi : Theme.borderSubtle
                                                    border.width: 1

                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: bdayInput.text.length === 0
                                                        text: "MM-DD"
                                                        color: Theme.fgDim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 11
                                                        opacity: 0.6
                                                    }

                                                    TextInput {
                                                        id: bdayInput
                                                        anchors.fill: parent
                                                        horizontalAlignment: TextInput.AlignHCenter
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        text: Config.widgetBirthday
                                                        color: Theme.fg
                                                        selectionColor: Theme.accentBg
                                                        selectedTextColor: Theme.accentHi
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 12
                                                        clip: true
                                                        onAccepted: {
                                                            Config.widgetBirthday = text.trim()
                                                            Config.save()
                                                        }
                                                    }
                                                }

                                                HudPill {
                                                    text: "Save"
                                                    accentStyle: true
                                                    onClicked: {
                                                        Config.widgetBirthday = bdayInput.text.trim()
                                                        Config.save()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 7A-2. LOCK SCREEN SECTION
                            // =====================================================
                            Column {
                                id: pageLockscreen
                                visible: setWin.activeTab === "lockscreen"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "PERSONALIZATION"
                                    title: "Lock Screen"
                                    subtitle: "Choose layout presets, backdrop blur, and privacy modules for your session locker"
                                }

                                GroupLabel { text: "LAYOUT PRESET" }

                                SettingCard {
                                    height: lockLayoutCol.implicitHeight + 28

                                    Column {
                                        id: lockLayoutCol
                                        x: 16; y: 14
                                        width: parent.width - 32
                                        spacing: 12

                                        Grid {
                                            id: lockGrid
                                            width: parent.width
                                            columns: 2
                                            columnSpacing: 10
                                            rowSpacing: 10

                                            Repeater {
                                                model: [
                                                    { id: "swiss", name: "Swiss Hairline", sub: "Unified monolith split by 1px grid rules" },
                                                    { id: "rail", name: "Open Stage + Rail", sub: "Full wallpaper stage & docked right rail" },
                                                    { id: "landscape", name: "Landscape 12-Col", sub: "Horizontal hero over wide media deck" },
                                                    { id: "hud", name: "HUD Perimeter", sub: "Floating center auth & 4 corner modules" }
                                                ]
                                                delegate: Rectangle {
                                                    id: llCard
                                                    required property var modelData
                                                    readonly property bool act: Config.lockLayout === modelData.id
                                                    width: (lockGrid.width - lockGrid.columnSpacing) / 2
                                                    height: 88
                                                    radius: 10
                                                    color: act ? Theme.accentBg : (llMa.containsMouse ? Theme.surfaceHover : Theme.bg)
                                                    border.color: act ? Theme.accentHi : (llMa.containsMouse ? Theme.border : Theme.borderSubtle)
                                                    border.width: 1
                                                    Behavior on color { ColorAnimation { duration: 140 } }
                                                    Behavior on border.color { ColorAnimation { duration: 140 } }

                                                    // Mini wireframe preview
                                                    Rectangle {
                                                        id: wireBox
                                                        x: 10
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 80
                                                        height: 54
                                                        radius: 6
                                                        color: Theme.surface
                                                        border.color: llCard.act ? Theme.accentSoft : Theme.borderSubtle
                                                        border.width: 1
                                                        clip: true

                                                        readonly property color hiCol: llCard.act ? Theme.accentHi : Theme.fgMuted
                                                        readonly property color blkCol: llCard.act ? Theme.accentSoft : Theme.border

                                                        // 1. Swiss Hairline silhouette
                                                        Item {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            visible: llCard.modelData.id === "swiss"
                                                            Rectangle {
                                                                anchors.fill: parent
                                                                radius: 3
                                                                color: "transparent"
                                                                border.color: wireBox.blkCol
                                                                border.width: 1
                                                                Rectangle { x: 0; y: 7; width: parent.width; height: 1; color: wireBox.blkCol }
                                                                Rectangle { x: 40; y: 7; width: 1; height: parent.height - 7; color: wireBox.blkCol }
                                                                Rectangle { x: 11; y: 12; width: 18; height: 5; radius: 1.5; color: wireBox.hiCol }
                                                                Rectangle { x: 15; y: 21; width: 10; height: 10; radius: 5; color: wireBox.hiCol }
                                                                Rectangle { x: 8; y: 34; width: 24; height: 4; radius: 2; color: wireBox.blkCol }
                                                                Rectangle { x: 41; y: 21; width: parent.width - 41; height: 1; color: wireBox.blkCol }
                                                                Rectangle { x: 41; y: 33; width: parent.width - 41; height: 1; color: wireBox.blkCol }
                                                                Rectangle { x: 56; y: 21; width: 1; height: 12; color: wireBox.blkCol }
                                                                Rectangle { x: 44; y: 11; width: 14; height: 4; radius: 1.5; color: wireBox.hiCol }
                                                            }
                                                        }

                                                        // 2. Open Stage + Docked Right Rail silhouette
                                                        Item {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            visible: llCard.modelData.id === "rail"
                                                            Rectangle { x: 2; y: 2; width: 22; height: 4; radius: 2; color: wireBox.blkCol }
                                                            Rectangle { x: 14; y: 13; width: 20; height: 5; radius: 1.5; color: wireBox.hiCol }
                                                            Rectangle { x: 19; y: 22; width: 10; height: 10; radius: 5; color: wireBox.hiCol }
                                                            Rectangle { x: 11; y: 35; width: 26; height: 4; radius: 2; color: wireBox.blkCol }
                                                            Rectangle { x: 47; y: 2; width: 23; height: 14; radius: 2.5; color: wireBox.hiCol; opacity: 0.75 }
                                                            Rectangle { x: 47; y: 18; width: 11; height: 12; radius: 2.5; color: wireBox.blkCol }
                                                            Rectangle { x: 59; y: 18; width: 11; height: 12; radius: 2.5; color: wireBox.blkCol }
                                                            Rectangle { x: 47; y: 32; width: 23; height: 12; radius: 2.5; color: wireBox.blkCol }
                                                        }

                                                        // 3. Landscape 12-Col Split silhouette
                                                        Item {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            visible: llCard.modelData.id === "landscape"
                                                            Rectangle {
                                                                anchors.fill: parent
                                                                radius: 3
                                                                color: "transparent"
                                                                border.color: wireBox.blkCol
                                                                border.width: 1
                                                                Rectangle { x: 5; y: 8; width: 22; height: 7; radius: 2; color: wireBox.hiCol }
                                                                Rectangle { x: 5; y: 17; width: 16; height: 2.5; radius: 1; color: wireBox.blkCol }
                                                                Rectangle { x: 46; y: 5; width: 10; height: 10; radius: 5; color: wireBox.hiCol }
                                                                Rectangle { x: 39; y: 18; width: 24; height: 4; radius: 2; color: wireBox.blkCol }
                                                                Rectangle { x: 3; y: 26; width: 25; height: 17; radius: 2.5; color: wireBox.hiCol; opacity: 0.75 }
                                                                Rectangle { x: 30; y: 26; width: 12; height: 17; radius: 2.5; color: wireBox.blkCol }
                                                                Rectangle { x: 44; y: 26; width: 12; height: 17; radius: 2.5; color: wireBox.blkCol }
                                                                Rectangle { x: 58; y: 26; width: 11; height: 17; radius: 2.5; color: wireBox.blkCol }
                                                            }
                                                        }

                                                        // 4. HUD Perimeter Grid silhouette
                                                        Item {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            visible: llCard.modelData.id === "hud"
                                                            Rectangle { x: 1; y: 1; width: 18; height: 12; radius: 2.5; color: wireBox.blkCol }
                                                            Rectangle { x: 53; y: 1; width: 18; height: 12; radius: 2.5; color: wireBox.blkCol }
                                                            Rectangle { x: 1; y: 33; width: 20; height: 12; radius: 2.5; color: wireBox.hiCol; opacity: 0.75 }
                                                            Rectangle { x: 53; y: 33; width: 18; height: 12; radius: 2.5; color: wireBox.blkCol }
                                                            Rectangle { x: 26; y: 10; width: 20; height: 5; radius: 1.5; color: wireBox.hiCol }
                                                            Rectangle { x: 31; y: 18; width: 10; height: 10; radius: 5; color: wireBox.hiCol }
                                                            Rectangle { x: 24; y: 31; width: 24; height: 4; radius: 2; color: wireBox.blkCol }
                                                        }
                                                    }

                                                    Column {
                                                        anchors.left: wireBox.right
                                                        anchors.leftMargin: 12
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 10
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 3

                                                        Text {
                                                            width: parent.width
                                                            text: llCard.modelData.name
                                                            color: llCard.act ? Theme.accentHi : Theme.fg
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: 12
                                                            font.bold: true
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            width: parent.width
                                                            text: llCard.modelData.sub
                                                            color: llCard.act ? Theme.fgMuted : Theme.fgDim
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: 10
                                                            wrapMode: Text.WordWrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: llMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            Config.lockLayout = llCard.modelData.id
                                                            Config.save()
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "BACKDROP & APPEARANCE" }

                                SettingCard {
                                    height: lockBackdropCol.implicitHeight + 28

                                    Column {
                                        id: lockBackdropCol
                                        x: 16; y: 14
                                        width: parent.width - 32
                                        spacing: 12

                                        Item {
                                            width: parent.width; height: 34
                                            Column {
                                                anchors.left: parent.left
                                                anchors.right: bdPills.left
                                                anchors.rightMargin: 12
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 2
                                                Text { text: "Backdrop Source"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                                Text { text: "Live screen snapshot (grim) or current wallpaper"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                            }
                                            Row {
                                                id: bdPills
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                HudPill {
                                                    text: "Live Blur"
                                                    active: Config.lockBackdrop === "screen"
                                                    onClicked: { Config.lockBackdrop = "screen"; Config.save() }
                                                }
                                                HudPill {
                                                    text: "Wallpaper Only"
                                                    active: Config.lockBackdrop === "wallpaper"
                                                    onClicked: { Config.lockBackdrop = "wallpaper"; Config.save() }
                                                }
                                            }
                                        }

                                        Hairline {}

                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Gaussian Blur"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round(Config.lockBlur * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.lockBlur
                                                onMoved: val => { Config.lockBlur = val; Config.saveDebounced() }
                                            }
                                        }

                                        Column {
                                            width: parent.width; spacing: 5
                                            Item {
                                                width: parent.width; height: 16
                                                Text { anchors.left: parent.left; text: "Backdrop Dim"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                                Text { anchors.right: parent.right; text: Math.round((Config.lockDim / 0.85) * 100) + "%"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                            }
                                            HudSlider {
                                                width: parent.width
                                                value: Config.lockDim / 0.85
                                                onMoved: val => { Config.lockDim = val * 0.85; Config.saveDebounced() }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "MODULES & PRIVACY" }

                                SettingCard {
                                    height: lockPrivacyCol.implicitHeight + 20

                                    Column {
                                        id: lockPrivacyCol
                                        x: 16; y: 10
                                        width: parent.width - 32
                                        spacing: 4

                                        ToggleRow {
                                            icon: "\udb81\udf5a"
                                            title: "Show Media Controls"
                                            subtitle: "Display album art, track info, and playback buttons while locked"
                                            checked: Config.lockShowMedia
                                            onToggled: { Config.lockShowMedia = !Config.lockShowMedia; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb80\udc9a"
                                            title: "Show Notification Counts"
                                            subtitle: "Display per-app unread badges without revealing message content"
                                            checked: Config.lockShowNotifications
                                            onToggled: { Config.lockShowNotifications = !Config.lockShowNotifications; Config.save() }
                                        }

                                        Hairline {}

                                        ToggleRow {
                                            icon: "\udb81\udc25"
                                            title: "Show Power Actions"
                                            subtitle: "Display Suspend, Reboot, and Power Off buttons on lock screen"
                                            checked: Config.lockShowPower
                                            onToggled: { Config.lockShowPower = !Config.lockShowPower; Config.save() }
                                        }
                                    }
                                }

                                GroupLabel { text: "PREVIEW & TEST" }

                                SettingCard {
                                    height: lockTestCol.implicitHeight + 24

                                    Column {
                                        id: lockTestCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 10

                                        Item {
                                            width: parent.width; height: 34
                                            Column {
                                                anchors.left: parent.left
                                                anchors.right: lockActionBtns.left
                                                anchors.rightMargin: 12
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 2
                                                Text { text: "Test Selected Layout"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true }
                                                Text { text: "Inspect your layout safely without engaging the session lock"; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10 }
                                            }
                                            Row {
                                                id: lockActionBtns
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 8
                                                HudPill {
                                                    prefix: "\udb80\ude08"
                                                    text: "Safe Preview"
                                                    accentStyle: true
                                                    onClicked: ShellState.previewLockScreen(true)
                                                }
                                                HudPill {
                                                    prefix: "\udb80\udf3e"
                                                    text: "Lock Now"
                                                    onClicked: ShellState.lockScreen()
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =====================================================
                            // 7B. WEATHER SECTION
                            // =====================================================
                            Column {
                                id: pageWeather
                                visible: setWin.activeTab === "weather"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "PERSONALIZATION"
                                    title: "Weather"
                                    subtitle: "Configure automatic IP geolocation, custom city lookup, and temperature units"
                                }

                                // Live Weather Preview Card
                                SettingCard {
                                    height: 108

                                    Rectangle {
                                        anchors.left: parent.left; anchors.leftMargin: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 62; height: 62; radius: 14
                                        color: Theme.bg
                                        border.color: Theme.accentSoft
                                        border.width: 1
                                        Text {
                                            anchors.centerIn: parent
                                            text: WeatherService.icon
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 28
                                        }
                                    }

                                    Column {
                                        anchors.left: parent.left; anchors.leftMargin: 96
                                        anchors.right: wRefBtn.left; anchors.rightMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 3

                                        Row {
                                            spacing: 10
                                            Text {
                                                text: WeatherService.ready ? WeatherService.tempDisplay : "--" + WeatherService.unitSymbol
                                                color: Theme.fg
                                                font.family: Theme.fontMono
                                                font.pixelSize: 24
                                                font.bold: true
                                            }
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: wLocTag.implicitWidth + 14
                                                height: 20; radius: 6
                                                color: Theme.accentBg
                                                border.color: Theme.accentSoft
                                                border.width: 1
                                                Text {
                                                    id: wLocTag
                                                    anchors.centerIn: parent
                                                    text: (WeatherService.location || (Config.weatherAutoLocation ? "AUTO" : "CUSTOM")).toUpperCase()
                                                    color: Theme.accentHi
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: WeatherService.loading
                                                ? "Fetching live weather..."
                                                : (WeatherService.condition || "Waiting for weather sync")
                                            color: Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: "FEELS " + WeatherService.feelsLikeDisplay + "  ·  HUMIDITY " + WeatherService.humidity + "%"
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                        }
                                    }

                                    HudPill {
                                        id: wRefBtn
                                        anchors.right: parent.right; anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        prefix: "\udb81\udc50"
                                        text: WeatherService.loading ? "Syncing..." : "Refresh"
                                        enabled: !WeatherService.loading
                                        onClicked: WeatherService.refresh()
                                    }
                                }

                                GroupLabel { text: "LOCATION" }

                                SettingCard {
                                    height: wLocCol.implicitHeight + 24

                                    Column {
                                        id: wLocCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 12

                                        ToggleRow {
                                            icon: "\udb80\udf4e"
                                            title: "Automatic Location"
                                            subtitle: Config.weatherAutoLocation
                                                ? (WeatherService.detectedCity ? ("Auto-detected: " + WeatherService.detectedCity) : "Detects your city automatically via IP geolocation")
                                                : "Using your custom location below"
                                            checked: Config.weatherAutoLocation
                                            onToggled: WeatherService.setAutoLocation(!Config.weatherAutoLocation)
                                        }

                                        Item {
                                            width: parent.width
                                            height: 30
                                            Text {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: WeatherService.detectedCity
                                                    ? ("Detected: " + WeatherService.detectedCity + (WeatherService.detectedCoords ? (" (" + WeatherService.detectedCoords + ")") : ""))
                                                    : "Re-run automatic IP city lookup"
                                                color: Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                            }
                                            HudPill {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                prefix: "\udb80\udf4e"
                                                text: WeatherService.loading ? "Detecting..." : "Detect Location"
                                                enabled: !WeatherService.loading
                                                onClicked: {
                                                    Config.weatherAutoLocation = true
                                                    Config.save()
                                                    WeatherService.detectAndRefresh()
                                                }
                                            }
                                        }

                                        Hairline {}

                                        // Custom City / Coordinates Input
                                        Column {
                                            width: parent.width
                                            spacing: 6

                                            Text {
                                                text: "Custom Location (City, Country, Postal Code, or lat,lon)"
                                                color: Theme.fgMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 11
                                            }

                                            Item {
                                                width: parent.width
                                                height: 36

                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.right: wApplyBtn.left
                                                    anchors.rightMargin: 8
                                                    height: 36
                                                    radius: 8
                                                    color: Theme.bg
                                                    border.color: weatherLocInput.activeFocus ? Theme.accentHi : Theme.borderSubtle
                                                    border.width: 1

                                                    Text {
                                                        anchors.left: parent.left; anchors.leftMargin: 12
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        visible: weatherLocInput.text.length === 0
                                                        text: "e.g. Tokyo, London, New York, 19.07,72.87..."
                                                        color: Theme.fgDim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 11
                                                        opacity: 0.65
                                                    }

                                                    TextInput {
                                                        id: weatherLocInput
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 12
                                                        anchors.rightMargin: 12
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        text: Config.weatherLocation
                                                        color: Theme.fg
                                                        selectionColor: Theme.accentBg
                                                        selectedTextColor: Theme.accentHi
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 12
                                                        clip: true
                                                        onTextChanged: {
                                                            if (activeFocus) {
                                                                WeatherService.searchLocations(text)
                                                            }
                                                        }
                                                        onAccepted: {
                                                            if (WeatherService.locationSuggestions.length > 0) {
                                                                WeatherService.selectSuggestion(WeatherService.locationSuggestions[0])
                                                                focus = false
                                                            } else {
                                                                WeatherService.setManualLocation(text)
                                                            }
                                                        }
                                                    }
                                                }

                                                HudPill {
                                                    id: wApplyBtn
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Apply"
                                                    accentStyle: true
                                                    onClicked: WeatherService.setManualLocation(weatherLocInput.text)
                                                }
                                            }

                                            // Autocomplete suggestions dropdown
                                            Rectangle {
                                                id: wSuggestBox
                                                readonly property bool hasItems: WeatherService.locationSuggestions.length > 0
                                                visible: WeatherService.searchingLocations || hasItems
                                                width: parent.width
                                                height: (WeatherService.searchingLocations && !hasItems)
                                                    ? 36
                                                    : Math.min(232, wSuggestCol.implicitHeight + 8)
                                                radius: 8
                                                color: Theme.bg
                                                border.color: Theme.borderSubtle
                                                border.width: 1
                                                clip: true

                                                Behavior on height {
                                                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                                                }

                                                Text {
                                                    anchors.left: parent.left; anchors.leftMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: WeatherService.searchingLocations && !wSuggestBox.hasItems
                                                    text: "Searching cities..."
                                                    color: Theme.fgDim
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                }

                                                Column {
                                                    id: wSuggestCol
                                                    width: parent.width
                                                    padding: 4
                                                    spacing: 2
                                                    visible: wSuggestBox.hasItems

                                                    Repeater {
                                                        model: WeatherService.locationSuggestions
                                                        delegate: Rectangle {
                                                            required property var modelData
                                                            width: wSuggestCol.width - 8
                                                            height: 36
                                                            radius: 6
                                                            color: wSuggMa.containsMouse ? Theme.surfaceAlt : "transparent"

                                                            Row {
                                                                anchors.fill: parent
                                                                anchors.leftMargin: 10
                                                                anchors.rightMargin: 10
                                                                spacing: 8

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    text: "\udb80\udf4e"
                                                                    color: wSuggMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                                                    font.family: Theme.fontMono
                                                                    font.pixelSize: 13
                                                                }

                                                                Column {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    width: parent.width - 108
                                                                    spacing: 1

                                                                    Text {
                                                                        width: parent.width
                                                                        text: modelData.name || ""
                                                                        color: Theme.fg
                                                                        font.family: Theme.fontMono
                                                                        font.pixelSize: 11
                                                                        font.bold: true
                                                                        elide: Text.ElideRight
                                                                    }

                                                                    Text {
                                                                        width: parent.width
                                                                        visible: (modelData.subtitle || "").length > 0
                                                                        text: modelData.subtitle || ""
                                                                        color: Theme.fgMuted
                                                                        font.family: Theme.fontMono
                                                                        font.pixelSize: 10
                                                                        elide: Text.ElideRight
                                                                    }
                                                                }

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    width: 82
                                                                    horizontalAlignment: Text.AlignRight
                                                                    text: modelData.coords || ""
                                                                    color: Theme.fgDim
                                                                    font.family: Theme.fontMono
                                                                    font.pixelSize: 9
                                                                }
                                                            }

                                                            MouseArea {
                                                                id: wSuggMa
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    WeatherService.selectSuggestion(modelData)
                                                                    weatherLocInput.focus = false
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "UNITS" }

                                SettingCard {
                                    height: 60

                                    Item {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16

                                        Text {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Temperature Unit"
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                            font.bold: true
                                        }

                                        Row {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8
                                            HudPill {
                                                text: "Celsius (°C)"
                                                active: Config.weatherUnit !== "F"
                                                onClicked: { Config.weatherUnit = "C"; Config.save() }
                                            }
                                            HudPill {
                                                text: "Fahrenheit (°F)"
                                                active: Config.weatherUnit === "F"
                                                onClicked: { Config.weatherUnit = "F"; Config.save() }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: WeatherService.lastError.length > 0
                                    width: parent.width
                                    text: "> " + WeatherService.lastError
                                    color: Theme.urgent
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                }
                            }

                            // =====================================================
                            // 8. ABOUT DEVICE SECTION
                            // =====================================================
                            Column {
                                id: pageAbout
                                visible: setWin.activeTab === "about"
                                x: 28; y: 24
                                width: contentFlick.innerW
                                spacing: 14

                                SectionHeader {
                                    kicker: "SYSTEM"
                                    title: "About Device"
                                    subtitle: "Hardware telemetry, OS specifications, and the 4-layer Black Metal stack"
                                }

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    Repeater {
                                        model: [
                                            { label: "CPU",  val: SystemStatsService.cpuPercent + "%", sub: SystemStatsService.cpuTemp > 0 ? (SystemStatsService.cpuTemp + "°C") : "Active" },
                                            { label: "GPU",  val: SystemStatsService.gpuPercent + "%", sub: SystemStatsService.gpuTemp > 0 ? (SystemStatsService.gpuTemp + "°C") : "Idle" },
                                            { label: "RAM",  val: SystemStatsService.ramUsedGiB.toFixed(1) + "G", sub: SystemStatsService.ramPercent + "% of " + SystemStatsService.ramTotalGiB.toFixed(0) + "G" },
                                            { label: "NVME", val: SystemStatsService.diskPercent + "%", sub: SystemStatsService.diskUsedGiB.toFixed(0) + " / " + SystemStatsService.diskTotalGiB.toFixed(0) + "G" }
                                        ]
                                        delegate: SettingCard {
                                            required property var modelData
                                            width: Math.floor((pageAbout.width - 30) / 4)
                                            height: 78

                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 3
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.label; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 9; font.letterSpacing: 1.0 }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.val; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 18; font.bold: true }
                                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.sub; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 9 }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "SPECIFICATIONS" }

                                SettingCard {
                                    height: specCol.implicitHeight + 24

                                    Column {
                                        id: specCol
                                        x: 16; y: 12
                                        width: parent.width - 32
                                        spacing: 8

                                        Repeater {
                                            model: [
                                                { k: "DEVICE",     v: SystemInfoService.hostname },
                                                { k: "OS",         v: SystemInfoService.osName },
                                                { k: "KERNEL",     v: SystemInfoService.kernelVersion || "Linux" },
                                                { k: "COMPOSITOR", v: "Niri Wayland" },
                                                { k: "SHELL",      v: "black-metal-shell v1.0 (Quickshell)" },
                                                { k: "CPU",        v: SystemInfoService.cpuModel || "Intel Core" },
                                                { k: "GPU",        v: SystemInfoService.gpuModel || "NVIDIA GeForce" },
                                                { k: "UPTIME",     v: SystemStatsService.uptimeStr || "Running" }
                                            ]
                                            delegate: Item {
                                                required property var modelData
                                                width: specCol.width
                                                height: 22
                                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: modelData.k; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 10; font.letterSpacing: 0.8 }
                                                Text {
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: specCol.width - 110
                                                    horizontalAlignment: Text.AlignRight
                                                    text: modelData.v
                                                    color: Theme.fg
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }

                                GroupLabel { text: "BLACK METAL 4-LAYER STACK" }

                                SettingCard {
                                    height: 66

                                    Row {
                                        anchors.left: parent.left; anchors.leftMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Repeater {
                                            model: ["01 rEFInd", "02 Plymouth", "03 SDDM", "04 Quickshell"]
                                            delegate: Rectangle {
                                                required property string modelData
                                                width: lTxt.implicitWidth + 16
                                                height: 28
                                                radius: 7
                                                color: modelData.indexOf("04") === 0 ? Theme.accentBg : Theme.bg
                                                border.color: modelData.indexOf("04") === 0 ? Theme.accentHi : Theme.borderSubtle
                                                border.width: 1
                                                Text {
                                                    id: lTxt
                                                    anchors.centerIn: parent
                                                    text: modelData
                                                    color: modelData.indexOf("04") === 0 ? Theme.accentHi : Theme.fgMuted
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    font.bold: modelData.indexOf("04") === 0
                                                }
                                            }
                                        }
                                    }

                                    HudPill {
                                        anchors.right: parent.right; anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        prefix: "\u23fb"
                                        text: "Power Menu"
                                        onClicked: ShellState.toggleExclusive("powerMenuOpen")
                                    }
                                }
                            }
                        }

                        // Subtle Obsidian Scrollbar Indicator
                        Rectangle {
                            visible: contentFlick.contentHeight > contentFlick.height
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            y: 16 + (contentFlick.visibleArea.yPosition * (contentFlick.height - 32))
                            width: 3
                            height: Math.max(28, contentFlick.visibleArea.heightRatio * (contentFlick.height - 32))
                            radius: 2
                            color: Theme.accentSoft
                            opacity: contentFlick.moving ? 0.85 : 0.35
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                        }
                    }
                }
            }
        }
    }
}
