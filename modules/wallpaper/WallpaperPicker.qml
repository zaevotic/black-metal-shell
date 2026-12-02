import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.components

Scope {
    id: wpScope

    PanelWindow {
        id: wpWin

        readonly property bool open: ShellState.wallpaperOpen
        property real animP: open ? 1.0 : 0.0
        Behavior on animP { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        // Two screens: "studio" (preview + options) and "gallery" (wallpaper selection)
        property string screenMode: "studio"
        property real screenP: screenMode === "gallery" ? 1.0 : 0.0
        Behavior on screenP { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        property string optTab: "motion"      // motion | display | filters | color
        property string filterText: ""
        property string activeFolder: "ALL"   // "ALL" | folder name
        property bool   onlyFavs: false
        property int    selectedIndex: 0
        readonly property int gridCols: 4

        readonly property real aspect: {
            const s = wpWin.screen
            if (!s || !s.width) return 0.5625
            return Math.max(0.5, Math.min(0.7, s.height / s.width))
        }

        readonly property string curPath: Config.currentWallpaper || ""
        readonly property string curName: curPath.length > 0 ? curPath.split("/").pop() : "No wallpaper selected"
        readonly property string curFolder: {
            if (curPath.length === 0) return ""
            const parts = curPath.split("/")
            return parts.length > 1 ? parts[parts.length - 2] : ""
        }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "transparent"
        visible: open || animP > 0.01

        WlrLayershell.namespace: "black-metal-wallpaper"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        onOpenChanged: {
            if (open) {
                if (WallpaperService.wallpapers.length === 0) WallpaperService.refresh()
            } else {
                searchInput.focus = false
            }
        }

        onVisibleChanged: {
            // NOTE: never assign screenP here (it would destroy its screenMode binding)
            if (!visible) screenMode = "studio"
        }

        // ==================== SELECTION STATE ====================
        readonly property var filteredList: {
            // Touch favorites list so QML re-evaluates when toggling stars
            const favs = Config.wallpaperFavorites || []
            const q = filterText.trim().toLowerCase()
            const all = WallpaperService.wallpapers || []
            const out = []
            for (let i = 0; i < all.length; i++) {
                const w = all[i]
                if (onlyFavs && favs.indexOf(w.path) < 0) continue
                if (activeFolder !== "ALL" && w.folder !== activeFolder) continue
                if (q && !w.name.toLowerCase().includes(q) && !w.folder.toLowerCase().includes(q)) continue
                out.push(w)
            }
            return out
        }

        readonly property var selectedItem: (selectedIndex >= 0 && selectedIndex < filteredList.length)
            ? filteredList[selectedIndex]
            : null

        onFilteredListChanged: {
            if (selectedIndex >= filteredList.length) {
                selectedIndex = Math.max(0, filteredList.length - 1)
            }
        }

        onActiveFolderChanged: if (open) galleryFadeAnim.restart()
        onOnlyFavsChanged: if (open) galleryFadeAnim.restart()

        function syncSelectionToCurrent() {
            if (!Config.currentWallpaper) return
            for (let i = 0; i < filteredList.length; i++) {
                if (filteredList[i].path === Config.currentWallpaper) {
                    selectedIndex = i
                    galleryGrid.positionViewAtIndex(i, GridView.Center)
                    return
                }
            }
        }

        function openGallery() {
            if (WallpaperService.wallpapers.length === 0) WallpaperService.refresh()
            screenMode = "gallery"
            syncSelectionToCurrent()
            focusTimer.restart()
        }

        function goStudio() {
            searchInput.focus = false
            screenMode = "studio"
        }

        function moveSelection(delta) {
            const len = filteredList.length
            if (len <= 0) return
            selectedIndex = (selectedIndex + delta + len) % len
            galleryGrid.positionViewAtIndex(selectedIndex, GridView.Contain)
        }

        function applySelectedAndReturn() {
            if (!selectedItem) return
            WallpaperService.applyWallpaper(selectedItem.path, false)
            goStudio()
        }

        function pickRandom(fromGallery) {
            const picked = WallpaperService.applyRandom(fromGallery ? filteredList : null)
            if (!picked) return
            if (fromGallery) {
                for (let i = 0; i < filteredList.length; i++) {
                    if (filteredList[i].path === picked) {
                        selectedIndex = i
                        galleryGrid.positionViewAtIndex(i, GridView.Center)
                        break
                    }
                }
            }
        }

        Timer {
            id: focusTimer
            interval: 70
            repeat: false
            onTriggered: searchInput.forceActiveFocus()
        }

        Shortcut {
            enabled: wpWin.open
            sequence: "Escape"
            onActivated: {
                if (wpWin.screenMode === "gallery") wpWin.goStudio()
                else ShellState.wallpaperOpen = false
            }
        }

        Shortcut {
            enabled: wpWin.open && wpWin.screenMode === "studio"
            sequence: "Return"
            onActivated: wpWin.openGallery()
        }

        // Transparent click-outside catcher (consistent with all panels)
        MouseArea {
            anchors.fill: parent
            enabled: wpWin.open
            onClicked: ShellState.wallpaperOpen = false
        }

        // ==================== REUSABLE INLINE COMPONENTS ====================
        component OptChip: Rectangle {
            id: chip
            property string label: ""
            property bool   active: false
            signal clicked()

            implicitHeight: 26
            implicitWidth: Math.max(44, chipTxt.implicitWidth + 18)
            radius: 7
            color: active ? Theme.accentBg : (cMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
            border.color: active ? Theme.accentHi : (cMa.containsMouse ? Theme.border : Theme.borderSubtle)
            border.width: 1
            scale: cMa.pressed ? 0.94 : 1.0

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Text {
                id: chipTxt
                anchors.centerIn: parent
                text: chip.label
                color: chip.active ? Theme.accentHi : (cMa.containsMouse ? Theme.fg : Theme.fgMuted)
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: chip.active
            }

            MouseArea {
                id: cMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: chip.clicked()
            }
        }

        component SectionLabel: Text {
            color: Theme.fgDim
            font.family: Theme.fontMono
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: 1.0
        }

        component FxSlider: Column {
            id: fs
            property string label: ""
            property string valueText: ""
            property real   norm: 0.0
            signal moved(real v)

            spacing: 5

            Item {
                width: fs.width
                height: 14
                Text { anchors.left: parent.left; text: fs.label; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                Text { anchors.right: parent.right; text: fs.valueText; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
            }

            HudSlider {
                width: fs.width
                value: fs.norm
                onMoved: v => fs.moved(v)
            }
        }

        component SummaryCard: Rectangle {
            id: sc
            property string title: ""
            property string value: ""
            signal clicked()

            radius: 10
            color: scMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
            border.color: scMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
            border.width: 1
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Text { text: sc.title; color: Theme.fgDim; font.family: Theme.fontMono; font.pixelSize: 9; font.letterSpacing: 1.0 }
                Text {
                    width: parent.width
                    text: sc.value
                    color: Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: scMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sc.clicked()
            }
        }

        // ==================== CENTERED OBSIDIAN WALLPAPER CARD ====================
        HudCard {
            id: studioCard
            anchors.centerIn: parent
            width: Math.min(1000, parent.width - Config.barWidth - 48)
            height: Math.min(650, parent.height - 64)
            showCrest: true
            crestWidth: 96
            surfaceOpacity: 0.96

            scale: 0.93 + 0.07 * wpWin.animP
            opacity: wpWin.animP
            transform: Translate { y: (1.0 - wpWin.animP) * 18 }

            MouseArea { anchors.fill: parent }

            Item {
                id: stage
                anchors.fill: parent
                anchors.margins: 18
                clip: true

                // =====================================================
                // SCREEN 1: STUDIO (preview + configuration)
                // =====================================================
                Item {
                    id: studioScreen
                    anchors.fill: parent
                    opacity: 1.0 - wpWin.screenP
                    visible: opacity > 0.01
                    transform: Translate { x: -wpWin.screenP * 44 }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 12

                        // ---------- HEADER ----------
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 9

                            Rectangle { Layout.preferredWidth: 6; Layout.preferredHeight: 6; radius: 3; color: Theme.accentHi }

                            Text {
                                text: "WALLPAPER STUDIO"
                                color: Theme.accentHi
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                                font.bold: true
                                font.letterSpacing: 1.4
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: WallpaperService.wallpapers.length + " WALLPAPERS"
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                            }

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 7
                                color: closeMa.containsMouse ? Theme.accentBg : Theme.surfaceAlt
                                border.color: closeMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Text {
                                    anchors.centerIn: parent
                                    text: "\udb80\udd56"
                                    color: closeMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                }
                                MouseArea {
                                    id: closeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.wallpaperOpen = false
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.borderSubtle }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 18

                            // ---------- LEFT: PREVIEW + CURRENT WALLPAPER ----------
                            ColumnLayout {
                                Layout.preferredWidth: 548
                                Layout.minimumWidth: 548
                                Layout.maximumWidth: 548
                                Layout.fillHeight: true
                                spacing: 12

                                // Large live preview with filters applied
                                ClippingRectangle {
                                    id: pvBox
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Math.round(548 * wpWin.aspect)
                                    radius: 10
                                    color: Theme.bg
                                    antialiasing: true

                                    property string curPath: wpWin.curPath
                                    property string lastPath: wpWin.curPath
                                    property string oldPath: ""
                                    property real   oldOp: 0.0

                                    onCurPathChanged: {
                                        oldPath = lastPath
                                        lastPath = curPath
                                        if (oldPath.length > 0 && wpWin.open) {
                                            oldOp = 1.0
                                            pvFade.restart()
                                        }
                                    }

                                    NumberAnimation {
                                        id: pvFade
                                        target: pvBox
                                        property: "oldOp"
                                        from: 1.0
                                        to: 0.0
                                        duration: 560
                                        easing.type: Easing.InOutCubic
                                    }

                                    // Source stack (always visible so MultiEffect never stalls on a hidden source)
                                    Item {
                                        id: pvStack
                                        anchors.fill: parent

                                        Rectangle {
                                            anchors.fill: parent
                                            color: Theme.bg
                                        }

                                        Image {
                                            anchors.fill: parent
                                            source: pvBox.curPath.length > 0 ? ("file://" + pvBox.curPath) : ""
                                            sourceSize: Qt.size(1120, 700)
                                            asynchronous: true
                                            retainWhileLoading: true
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                        }

                                        Image {
                                            anchors.fill: parent
                                            source: pvBox.oldPath.length > 0 ? ("file://" + pvBox.oldPath) : ""
                                            sourceSize: Qt.size(1120, 700)
                                            asynchronous: true
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                            opacity: pvBox.oldOp
                                            visible: opacity > 0.01
                                        }
                                    }

                                    MultiEffect {
                                        anchors.fill: parent
                                        visible: Config.wpFxNeedsPixel
                                        source: pvStack
                                        autoPaddingEnabled: false
                                        blurEnabled: Config.wpFxBlur > 0.005
                                        blur: Config.wpFxBlur
                                        blurMax: 32
                                        contrast: Config.wpFxContrast
                                        saturation: Config.wpFxSaturation
                                        brightness: Config.wpFxBrightness
                                        colorization: Config.wpFxTint
                                        colorizationColor: Config.wpFxHue >= 0 ? Qt.hsla(Config.wpFxHue, 0.72, 0.54, 1.0) : Theme.accent
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        visible: Config.wpFxDim > 0.005
                                        color: Qt.rgba(0.02, 0.02, 0.03, Config.wpFxDim)
                                    }

                                    Canvas {
                                        anchors.fill: parent
                                        visible: Config.wpFxVignette > 0.005
                                        property real strength: Config.wpFxVignette
                                        onWidthChanged: requestPaint()
                                        onHeightChanged: requestPaint()
                                        onStrengthChanged: requestPaint()
                                        onPaint: {
                                            const ctx = getContext("2d")
                                            ctx.reset()
                                            if (strength <= 0.005 || width <= 0 || height <= 0) return
                                            const cx = width * 0.5
                                            const cy = height * 0.5
                                            const rInner = Math.min(width, height) * 0.28
                                            const rOuter = Math.hypot(cx, cy) * 1.05
                                            const grad = ctx.createRadialGradient(cx, cy, rInner, cx, cy, rOuter)
                                            grad.addColorStop(0.0, "transparent")
                                            grad.addColorStop(0.58, Qt.rgba(0.02, 0.02, 0.03, strength * 0.22))
                                            grad.addColorStop(1.0, Qt.rgba(0.01, 0.01, 0.02, strength * 0.86))
                                            ctx.fillStyle = grad
                                            ctx.fillRect(0, 0, width, height)
                                        }
                                    }

                                    Canvas {
                                        anchors.fill: parent
                                        visible: Config.wpFxScanlines > 0.005
                                        opacity: Math.min(1.0, Config.wpFxScanlines * 1.15)
                                        onWidthChanged: requestPaint()
                                        onHeightChanged: requestPaint()
                                        onVisibleChanged: if (visible) requestPaint()
                                        Component.onCompleted: requestPaint()
                                        onPaint: {
                                            const ctx = getContext("2d")
                                            ctx.reset()
                                            if (width <= 0 || height <= 0) return
                                            for (let y = 0; y < height; y += 3) {
                                                ctx.fillStyle = "rgba(0, 0, 0, 0.85)"
                                                ctx.fillRect(0, y, width, 1)
                                                ctx.fillStyle = "rgba(255, 170, 185, 0.07)"
                                                ctx.fillRect(0, y + 1, width, 1)
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: pvBox.curPath.length === 0
                                        text: "\udb83\ude09"
                                        color: Theme.border
                                        font.family: Theme.fontMono
                                        font.pixelSize: 40
                                    }

                                    // "LIVE PREVIEW" corner tag
                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.margins: 10
                                        width: pvTag.implicitWidth + 16
                                        height: 20
                                        radius: 6
                                        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.82)
                                        border.color: Theme.borderSubtle
                                        border.width: 1
                                        Text {
                                            id: pvTag
                                            anchors.centerIn: parent
                                            text: Config.wpFxAnyActive ? "LIVE PREVIEW · FILTERS ON" : "CURRENT WALLPAPER"
                                            color: Config.wpFxAnyActive ? Theme.accentHi : Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            font.bold: true
                                            font.letterSpacing: 0.8
                                        }
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: "transparent"
                                        border.color: Theme.borderSubtle
                                        border.width: 1
                                    }
                                }

                                // Current wallpaper info + favorite
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    spacing: 10

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: wpWin.curName
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 13
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: wpWin.curFolder.length > 0 ? ("FOLDER · " + wpWin.curFolder.toUpperCase()) : "Pick a wallpaper to get started"
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Rectangle {
                                        readonly property bool fav: wpWin.curPath.length > 0 && Config.isFavoriteWallpaper(wpWin.curPath)
                                        visible: wpWin.curPath.length > 0
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: 8
                                        color: fav ? Theme.accentBg : (favMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                        border.color: fav ? Theme.accentHi : Theme.borderSubtle
                                        border.width: 1
                                        scale: favMa.pressed ? 0.92 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.fav ? "\udb81\udcce" : "\udb81\udcd2"
                                            color: parent.fav ? Theme.accentHi : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 15
                                        }
                                        MouseArea {
                                            id: favMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Config.toggleFavoriteWallpaper(wpWin.curPath)
                                        }
                                    }
                                }

                                // Primary actions
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 42
                                    spacing: 10

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 10
                                        color: selMa.containsMouse ? Theme.accent : Theme.accentBg
                                        border.color: Theme.accentHi
                                        border.width: 1
                                        scale: selMa.pressed ? 0.97 : 1.0
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 9
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "\udb83\ude09"; color: selMa.containsMouse ? Theme.bg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 16 }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "SELECT WALLPAPER"; color: selMa.containsMouse ? Theme.bg : Theme.fg; font.family: Theme.fontMono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 1.0 }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "\udb80\udd42"; color: selMa.containsMouse ? Theme.bg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 14 }
                                        }

                                        MouseArea {
                                            id: selMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpWin.openGallery()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 128
                                        Layout.fillHeight: true
                                        radius: 10
                                        color: rndMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                        border.color: rndMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                                        border.width: 1
                                        scale: rndMa.pressed ? 0.96 : 1.0
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on border.color { ColorAnimation { duration: 120 } }
                                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 7
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "\udb81\udc9f"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 14 }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "RANDOM"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                        }

                                        MouseArea {
                                            id: rndMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpWin.pickRandom(false)
                                        }
                                    }
                                }

                                // Current setup summary (click to jump to the matching option tab)
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 52
                                    spacing: 10

                                    SummaryCard {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        title: "TRANSITION"
                                        value: Config.wallpaperTransition + " · " + Config.wallpaperDuration.toFixed(1) + "s"
                                        onClicked: wpWin.optTab = "motion"
                                    }

                                    SummaryCard {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        title: "FILTERS"
                                        value: Config.wpFxAnyActive
                                            ? (Config.wpFxPreset.charAt(0).toUpperCase() + Config.wpFxPreset.slice(1))
                                            : "Off"
                                        onClicked: wpWin.optTab = "filters"
                                    }

                                    SummaryCard {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        title: "COLOR"
                                        value: Config.wpFxTint > 0.005
                                            ? ((Config.wpFxHue >= 0 ? ("Hue " + Math.round(Config.wpFxHue * 360) + "°") : "Theme Tint") + " · " + Math.round(Config.wpFxTint * 100) + "%")
                                            : (Math.abs(Config.wpFxSaturation) > 0.01 ? ("Sat " + (Config.wpFxSaturation >= 0 ? "+" : "") + Math.round(Config.wpFxSaturation * 100) + "%") : "Natural")
                                        onClicked: wpWin.optTab = "color"
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }

                            Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Theme.borderSubtle }

                            // ---------- RIGHT: TABBED CONFIGURATION ----------
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 12

                                // Segmented tab selector with sliding indicator
                                Rectangle {
                                    id: optTrack
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 36
                                    radius: 10
                                    color: Theme.surfaceAlt
                                    border.color: Theme.borderSubtle
                                    border.width: 1

                                    readonly property real tabW: (width - 8) / 4
                                    readonly property int activeIdx: wpWin.optTab === "motion" ? 0
                                        : (wpWin.optTab === "display" ? 1 : (wpWin.optTab === "filters" ? 2 : 3))

                                    Rectangle {
                                        y: 3
                                        height: parent.height - 6
                                        x: 4 + optTrack.activeIdx * optTrack.tabW
                                        width: optTrack.tabW
                                        radius: 8
                                        color: Theme.accentBg
                                        border.color: Theme.accentHi
                                        border.width: 1
                                        Behavior on x { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
                                    }

                                    Row {
                                        x: 4
                                        height: parent.height

                                        Repeater {
                                            model: [
                                                { id: "motion",  label: "MOTION" },
                                                { id: "display", label: "DISPLAY" },
                                                { id: "filters", label: "FILTERS" },
                                                { id: "color",   label: "COLOR" }
                                            ]
                                            delegate: Item {
                                                id: tabItem
                                                required property var modelData
                                                readonly property bool act: wpWin.optTab === modelData.id
                                                width: optTrack.tabW
                                                height: optTrack.height

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: tabItem.modelData.label
                                                    color: tabItem.act ? Theme.accentHi : (tabMa.containsMouse ? Theme.fg : Theme.fgDim)
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    font.bold: tabItem.act
                                                    font.letterSpacing: 0.9
                                                    Behavior on color { ColorAnimation { duration: 120 } }
                                                }

                                                MouseArea {
                                                    id: tabMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: wpWin.optTab = tabItem.modelData.id
                                                }
                                            }
                                        }
                                    }
                                }

                                // Tab content
                                Item {
                                    id: optStage
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true

                                    property real swapY: 0
                                    transform: Translate { y: optStage.swapY }

                                    ParallelAnimation {
                                        id: optSwapAnim
                                        NumberAnimation { target: optStage; property: "swapY";   from: 12;   to: 0;   duration: 190; easing.type: Easing.OutCubic }
                                        NumberAnimation { target: optStage; property: "opacity"; from: 0.25; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
                                    }

                                    Connections {
                                        target: wpWin
                                        function onOptTabChanged() { optSwapAnim.restart() }
                                    }

                                    Flickable {
                                        id: optFlick
                                        anchors.fill: parent
                                        contentWidth: width
                                        contentHeight: (wpWin.optTab === "motion" ? motionCol.implicitHeight
                                            : (wpWin.optTab === "display" ? displayCol.implicitHeight
                                            : (wpWin.optTab === "filters" ? filtersCol.implicitHeight : colorCol.implicitHeight))) + 8
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds

                                        onContentHeightChanged: if (contentY > contentHeight - height) contentY = Math.max(0, contentHeight - height)

                                        readonly property real colW: width - 12

                                        // ---------- MOTION ----------
                                        Column {
                                            id: motionCol
                                            visible: wpWin.optTab === "motion"
                                            width: optFlick.colW
                                            spacing: 10

                                            SectionLabel { text: "TRANSITION EFFECT" }

                                            Flow {
                                                width: parent.width
                                                spacing: 6
                                                Repeater {
                                                    model: ["grow", "outer", "wipe", "wave", "fade", "left", "right", "top", "bottom", "center", "any", "random", "none"]
                                                    delegate: OptChip {
                                                        required property string modelData
                                                        label: modelData
                                                        active: Config.wallpaperTransition === modelData
                                                        onClicked: { Config.wallpaperTransition = modelData; Config.save() }
                                                    }
                                                }
                                            }

                                            Item { width: 1; height: 4 }

                                            SectionLabel { text: "SPEED" }

                                            Row {
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { label: "0.4s", val: 0.4 },
                                                        { label: "0.9s", val: 0.9 },
                                                        { label: "1.6s", val: 1.6 },
                                                        { label: "2.5s", val: 2.5 }
                                                    ]
                                                    delegate: OptChip {
                                                        required property var modelData
                                                        label: modelData.label
                                                        active: Math.abs(Config.wallpaperDuration - modelData.val) < 0.15
                                                        onClicked: { Config.wallpaperDuration = modelData.val; Config.save() }
                                                    }
                                                }
                                            }

                                            Item { width: 1; height: 4; visible: originCol.visible }

                                            Column {
                                                id: originCol
                                                visible: Config.wallpaperTransition === "grow" || Config.wallpaperTransition === "outer"
                                                width: parent.width
                                                spacing: 10

                                                SectionLabel { text: "ORIGIN POINT" }

                                                Flow {
                                                    width: parent.width
                                                    spacing: 6
                                                    Repeater {
                                                        model: ["center", "top-left", "top-right", "bottom-left", "bottom-right", "any"]
                                                        delegate: OptChip {
                                                            required property string modelData
                                                            label: modelData
                                                            active: Config.wallpaperPosition === modelData
                                                            onClicked: { Config.wallpaperPosition = modelData; Config.save() }
                                                        }
                                                    }
                                                }
                                            }

                                            Item { width: 1; height: 4 }

                                            Text {
                                                width: parent.width
                                                text: "Transitions also play on top of active filters. Pick a wallpaper to see it."
                                                color: Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                wrapMode: Text.WordWrap
                                            }
                                        }

                                        // ---------- DISPLAY ----------
                                        Column {
                                            id: displayCol
                                            visible: wpWin.optTab === "display"
                                            width: optFlick.colW
                                            spacing: 10

                                            SectionLabel { text: "RESIZE MODE" }

                                            Flow {
                                                width: parent.width
                                                spacing: 6
                                                Repeater {
                                                    model: ["crop", "fit", "stretch", "no"]
                                                    delegate: OptChip {
                                                        required property string modelData
                                                        label: modelData
                                                        active: Config.wallpaperResize === modelData
                                                        onClicked: { Config.wallpaperResize = modelData; Config.save() }
                                                    }
                                                }
                                            }

                                            Item { width: 1; height: 4 }

                                            SectionLabel { text: "SCALE FILTER" }

                                            Flow {
                                                width: parent.width
                                                spacing: 6
                                                Repeater {
                                                    model: ["Lanczos3", "Mitchell", "Nearest"]
                                                    delegate: OptChip {
                                                        required property string modelData
                                                        label: modelData
                                                        active: Config.wallpaperFilter === modelData
                                                        onClicked: { Config.wallpaperFilter = modelData; Config.save() }
                                                    }
                                                }
                                            }

                                            Item { width: 1; height: 4 }

                                            Text {
                                                width: parent.width
                                                text: "Resize and scale filter take effect the next time a wallpaper is applied."
                                                color: Theme.fgDim
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                wrapMode: Text.WordWrap
                                            }

                                            OptChip {
                                                label: "APPLY NOW"
                                                active: true
                                                onClicked: {
                                                    if (wpWin.curPath.length > 0) WallpaperService.applyWallpaper(wpWin.curPath, false)
                                                }
                                            }
                                        }

                                        // ---------- FILTERS ----------
                                        Column {
                                            id: filtersCol
                                            visible: wpWin.optTab === "filters"
                                            width: optFlick.colW
                                            spacing: 10

                                            SectionLabel { text: "PRESET" }

                                            Flow {
                                                width: parent.width
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { id: "clean",   label: "CLEAN" },
                                                        { id: "noir",    label: "NOIR" },
                                                        { id: "frosted", label: "FROSTED" },
                                                        { id: "rose",    label: "ROSE" },
                                                        { id: "glitch",  label: "GLITCH" }
                                                    ]
                                                    delegate: OptChip {
                                                        required property var modelData
                                                        label: modelData.label
                                                        active: Config.wpFxPreset === modelData.id
                                                        onClicked: Config.applyWallpaperFxPreset(modelData.id)
                                                    }
                                                }
                                                OptChip {
                                                    visible: Config.wpFxPreset === "custom"
                                                    label: "CUSTOM"
                                                    active: true
                                                }
                                            }

                                            Item { width: 1; height: 2 }

                                            FxSlider {
                                                width: parent.width
                                                label: "Blur"
                                                valueText: Math.round(Config.wpFxBlur * 100) + "%"
                                                norm: Config.wpFxBlur
                                                onMoved: v => { Config.wpFxBlur = v; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Dim"
                                                valueText: Math.round((Config.wpFxDim / 0.85) * 100) + "%"
                                                norm: Config.wpFxDim / 0.85
                                                onMoved: v => { Config.wpFxDim = v * 0.85; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Contrast"
                                                valueText: (Config.wpFxContrast >= 0 ? "+" : "") + Math.round(Config.wpFxContrast * 100) + "%"
                                                norm: (Config.wpFxContrast + 0.5) / 1.3
                                                onMoved: v => {
                                                    const raw = v * 1.3 - 0.5
                                                    Config.wpFxContrast = Math.abs(raw) < 0.03 ? 0.0 : raw
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Saturation"
                                                valueText: (Config.wpFxSaturation >= 0 ? "+" : "") + Math.round(Config.wpFxSaturation * 100) + "%"
                                                norm: (Config.wpFxSaturation + 1.0) / 1.8
                                                onMoved: v => {
                                                    const raw = v * 1.8 - 1.0
                                                    Config.wpFxSaturation = Math.abs(raw) < 0.03 ? 0.0 : raw
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Accent Tint"
                                                valueText: Math.round((Config.wpFxTint / 0.6) * 100) + "%"
                                                norm: Config.wpFxTint / 0.6
                                                onMoved: v => { Config.wpFxTint = v * 0.6; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Vignette"
                                                valueText: Math.round(Config.wpFxVignette * 100) + "%"
                                                norm: Config.wpFxVignette
                                                onMoved: v => { Config.wpFxVignette = v; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "CRT Scanlines"
                                                valueText: Math.round(Config.wpFxScanlines * 100) + "%"
                                                norm: Config.wpFxScanlines
                                                onMoved: v => { Config.wpFxScanlines = v; Config.wpFxPreset = "custom"; Config.saveDebounced() }
                                            }

                                            SectionLabel { text: "VHS GLITCH" }

                                            Row {
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { id: "off",    label: "OFF" },
                                                        { id: "subtle", label: "SUBTLE" },
                                                        { id: "heavy",  label: "HEAVY" }
                                                    ]
                                                    delegate: OptChip {
                                                        required property var modelData
                                                        label: modelData.label
                                                        active: Config.wpFxGlitch === modelData.id
                                                        onClicked: {
                                                            Config.wpFxGlitch = modelData.id
                                                            Config.wpFxPreset = "custom"
                                                            Config.saveDebounced()
                                                        }
                                                    }
                                                }
                                            }

                                            OptChip {
                                                label: "RESET ALL FILTERS"
                                                onClicked: Config.applyWallpaperFxPreset("clean")
                                            }
                                        }

                                        // ---------- COLOR (WALLPAPER HUE & TINT ONLY) ----------
                                        Column {
                                            id: colorCol
                                            visible: wpWin.optTab === "color"
                                            width: optFlick.colW
                                            spacing: 11

                                            SectionLabel { text: "WALLPAPER HUE SWATCHES" }

                                            Flow {
                                                width: parent.width
                                                spacing: 6

                                                OptChip {
                                                    label: "MATCH THEME"
                                                    active: Config.wpFxHue < 0 && Config.wpFxTint > 0.005
                                                    onClicked: {
                                                        Config.wpFxHue = -1.0
                                                        if (Config.wpFxTint <= 0.005) Config.wpFxTint = 0.28
                                                        Config.wpFxPreset = "custom"
                                                        Config.saveDebounced()
                                                    }
                                                }

                                                Repeater {
                                                    model: [
                                                        { label: "ROSE",    hue: 0.97 },
                                                        { label: "AMBER",   hue: 0.08 },
                                                        { label: "GOLD",    hue: 0.14 },
                                                        { label: "SAGE",    hue: 0.42 },
                                                        { label: "GLACIER", hue: 0.56 },
                                                        { label: "VIOLET",  hue: 0.76 },
                                                        { label: "CRIMSON", hue: 0.94 }
                                                    ]
                                                    delegate: OptChip {
                                                        required property var modelData
                                                        label: modelData.label
                                                        active: Config.wpFxHue >= 0 && Math.abs(Config.wpFxHue - modelData.hue) < 0.025 && Config.wpFxTint > 0.005
                                                        onClicked: {
                                                            Config.wpFxHue = modelData.hue
                                                            if (Config.wpFxTint <= 0.005) Config.wpFxTint = 0.32
                                                            Config.wpFxPreset = "custom"
                                                            Config.saveDebounced()
                                                        }
                                                    }
                                                }
                                            }

                                            Item { width: 1; height: 2 }

                                            // Spectrum Hue Bar + Slider
                                            Column {
                                                width: parent.width
                                                spacing: 6

                                                Item {
                                                    width: parent.width
                                                    height: 14
                                                    Text { anchors.left: parent.left; text: "Hue"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                                    Text {
                                                        anchors.right: parent.right
                                                        text: Config.wpFxHue >= 0 ? (Math.round(Config.wpFxHue * 360) + "°") : "Theme"
                                                        color: Theme.accentHi
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                    }
                                                }

                                                // Subtle hue spectrum strip
                                                Rectangle {
                                                    width: parent.width
                                                    height: 6
                                                    radius: 3
                                                    gradient: Gradient {
                                                        orientation: Gradient.Horizontal
                                                        GradientStop { position: 0.00; color: "#D94A5A" }
                                                        GradientStop { position: 0.17; color: "#D9C44A" }
                                                        GradientStop { position: 0.33; color: "#4AD96C" }
                                                        GradientStop { position: 0.50; color: "#4AC9D9" }
                                                        GradientStop { position: 0.67; color: "#5A6CD9" }
                                                        GradientStop { position: 0.83; color: "#C44AD9" }
                                                        GradientStop { position: 1.00; color: "#D94A5A" }
                                                    }
                                                }

                                                HudSlider {
                                                    width: parent.width
                                                    value: Config.wpFxHue >= 0 ? Config.wpFxHue : 0.97
                                                    onMoved: v => {
                                                        Config.wpFxHue = v
                                                        if (Config.wpFxTint <= 0.005) Config.wpFxTint = 0.30
                                                        Config.wpFxPreset = "custom"
                                                        Config.saveDebounced()
                                                    }
                                                }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Hue Strength"
                                                valueText: Math.round(Config.wpFxTint * 100) + "%"
                                                norm: Config.wpFxTint
                                                onMoved: v => {
                                                    Config.wpFxTint = v
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Saturation"
                                                valueText: (Config.wpFxSaturation >= 0 ? "+" : "") + Math.round(Config.wpFxSaturation * 100) + "%"
                                                norm: (Config.wpFxSaturation + 1.0) / 1.8
                                                onMoved: v => {
                                                    const raw = v * 1.8 - 1.0
                                                    Config.wpFxSaturation = Math.abs(raw) < 0.03 ? 0.0 : raw
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }

                                            FxSlider {
                                                width: parent.width
                                                label: "Brightness"
                                                valueText: (Config.wpFxBrightness >= 0 ? "+" : "") + Math.round(Config.wpFxBrightness * 100) + "%"
                                                norm: (Config.wpFxBrightness + 0.5) / 1.0
                                                onMoved: v => {
                                                    const raw = v - 0.5
                                                    Config.wpFxBrightness = Math.abs(raw) < 0.025 ? 0.0 : raw
                                                    Config.wpFxPreset = "custom"
                                                    Config.saveDebounced()
                                                }
                                            }

                                            OptChip {
                                                label: "RESET WALLPAPER COLOR"
                                                onClicked: {
                                                    Config.wpFxHue = -1.0
                                                    Config.wpFxTint = 0.0
                                                    Config.wpFxSaturation = 0.0
                                                    Config.wpFxBrightness = 0.0
                                                    Config.wpFxPreset = Config.wpFxAnyActive ? "custom" : "clean"
                                                    Config.save()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =====================================================
                // SCREEN 2: GALLERY (wallpaper selection)
                // =====================================================
                Item {
                    id: galleryScreen
                    anchors.fill: parent
                    opacity: wpWin.screenP
                    visible: opacity > 0.01
                    transform: Translate { x: (1.0 - wpWin.screenP) * 44 }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 10

                        // ---------- HEADER ----------
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: backRow.implicitWidth + 22
                                Layout.preferredHeight: 30
                                radius: 8
                                color: backMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                border.color: backMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                                border.width: 1
                                scale: backMa.pressed ? 0.95 : 1.0
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                Row {
                                    id: backRow
                                    anchors.centerIn: parent
                                    spacing: 7
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "\udb80\udd41"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 14 }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "STUDIO"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.0 }
                                }

                                MouseArea {
                                    id: backMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: wpWin.goStudio()
                                }
                            }

                            Rectangle { Layout.preferredWidth: 6; Layout.preferredHeight: 6; radius: 3; color: Theme.accentHi }

                            Text {
                                text: "SELECT WALLPAPER"
                                color: Theme.accentHi
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                                font.bold: true
                                font.letterSpacing: 1.4
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: wpWin.filteredList.length + " WALLS"
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                            }

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 7
                                color: gCloseMa.containsMouse ? Theme.accentBg : Theme.surfaceAlt
                                border.color: gCloseMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Text {
                                    anchors.centerIn: parent
                                    text: "\udb80\udd56"
                                    color: gCloseMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                }
                                MouseArea {
                                    id: gCloseMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.wallpaperOpen = false
                                }
                            }
                        }

                        // ---------- SEARCH + QUICK FILTERS ----------
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 8
                                color: Theme.surfaceAlt
                                border.color: searchInput.activeFocus ? Theme.accentSoft : Theme.borderSubtle
                                border.width: 1
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: "\udb80\udf49"
                                        color: Theme.accentHi
                                        font.family: Theme.fontMono
                                        font.pixelSize: 14
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        color: Theme.fg
                                        selectionColor: Theme.accentSoft
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                        clip: true
                                        onTextChanged: wpWin.filterText = text

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Search wallpapers..."
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            visible: searchInput.text.length === 0
                                        }

                                        Keys.onDownPressed: wpWin.moveSelection(wpWin.gridCols)
                                        Keys.onUpPressed: wpWin.moveSelection(-wpWin.gridCols)
                                        Keys.onRightPressed: event => {
                                            if (searchInput.cursorPosition === searchInput.text.length) {
                                                wpWin.moveSelection(1)
                                                event.accepted = true
                                            }
                                        }
                                        Keys.onLeftPressed: event => {
                                            if (searchInput.cursorPosition === 0) {
                                                wpWin.moveSelection(-1)
                                                event.accepted = true
                                            }
                                        }
                                        Keys.onReturnPressed: wpWin.applySelectedAndReturn()
                                        Keys.onEnterPressed: wpWin.applySelectedAndReturn()
                                    }
                                }
                            }

                            HudPill {
                                prefix: wpWin.onlyFavs ? "\udb81\udcce" : "\udb81\udcd2"
                                text: "FAVS" + ((Config.wallpaperFavorites && Config.wallpaperFavorites.length > 0) ? (" " + Config.wallpaperFavorites.length) : "")
                                pixelSize: 10
                                active: wpWin.onlyFavs
                                onClicked: wpWin.onlyFavs = !wpWin.onlyFavs
                            }

                            HudPill {
                                prefix: "\udb81\udc9f"
                                text: "RANDOM"
                                pixelSize: 10
                                onClicked: wpWin.pickRandom(true)
                            }

                            HudPill {
                                prefix: "\udb81\udc50"
                                text: ""
                                pixelSize: 12
                                padX: 8
                                active: WallpaperService.scanning
                                onClicked: WallpaperService.refresh()
                            }
                        }

                        // ---------- FOLDER TABS ----------
                        Flickable {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            contentWidth: folderRow.implicitWidth
                            contentHeight: 28
                            clip: true
                            flickableDirection: Flickable.HorizontalFlick

                            Row {
                                id: folderRow
                                spacing: 6

                                OptChip {
                                    label: "ALL"
                                    active: wpWin.activeFolder === "ALL"
                                    onClicked: wpWin.activeFolder = "ALL"
                                }

                                Repeater {
                                    model: WallpaperService.folders
                                    delegate: OptChip {
                                        required property string modelData
                                        label: modelData.toUpperCase()
                                        active: wpWin.activeFolder === modelData
                                        onClicked: wpWin.activeFolder = modelData
                                    }
                                }
                            }
                        }

                        // ---------- GALLERY GRID ----------
                        Item {
                            id: galleryStage
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            property real slideY: 0
                            transform: Translate { y: galleryStage.slideY }

                            ParallelAnimation {
                                id: galleryFadeAnim
                                NumberAnimation { target: galleryStage; property: "slideY";  from: 10;   to: 0;   duration: 170; easing.type: Easing.OutCubic }
                                NumberAnimation { target: galleryStage; property: "opacity"; from: 0.35; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: wpWin.filteredList.length === 0
                                text: wpWin.onlyFavs
                                    ? "No favorite wallpapers yet. Click the star on any wallpaper."
                                    : (WallpaperService.scanning ? "Scanning wallpapers..." : "No wallpapers match the current filter")
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                            }

                            GridView {
                                id: galleryGrid
                                visible: wpWin.filteredList.length > 0
                                anchors.fill: parent
                                cellWidth: Math.floor(width / wpWin.gridCols)
                                cellHeight: Math.round(cellWidth * 0.60)
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: wpWin.filteredList
                                currentIndex: wpWin.selectedIndex

                                delegate: Item {
                                    id: tileWrap
                                    required property var modelData
                                    required property int index

                                    readonly property bool isSel: index === wpWin.selectedIndex
                                    readonly property bool isCur: modelData.path === Config.currentWallpaper
                                    readonly property bool isFav: Config.isFavoriteWallpaper(modelData.path)

                                    width: galleryGrid.cellWidth
                                    height: galleryGrid.cellHeight

                                    ClippingRectangle {
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        radius: 9
                                        color: Theme.surfaceAlt
                                        antialiasing: true
                                        scale: gMa.pressed ? 0.97 : (gMa.containsMouse ? 1.02 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                                        Image {
                                            anchors.fill: parent
                                            source: "file://" + tileWrap.modelData.path
                                            sourceSize: Qt.size(360, 220)
                                            asynchronous: true
                                            cache: true
                                            fillMode: Image.PreserveAspectCrop
                                        }

                                        // Translucent caption strip over the image
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 24
                                            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, tileWrap.isSel ? 0.92 : 0.78)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 9
                                                anchors.rightMargin: 9
                                                verticalAlignment: Text.AlignVCenter
                                                text: tileWrap.modelData.name
                                                color: tileWrap.isSel ? Theme.fg : Theme.fgMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                font.bold: tileWrap.isSel
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: gMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpWin.selectedIndex = tileWrap.index
                                            onDoubleClicked: {
                                                wpWin.selectedIndex = tileWrap.index
                                                wpWin.applySelectedAndReturn()
                                            }
                                        }

                                        // Favorite star (top-left)
                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.margins: 7
                                            width: 24
                                            height: 24
                                            radius: 7
                                            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, tileWrap.isFav ? 0.88 : (starMa.containsMouse ? 0.82 : 0.5))
                                            border.color: tileWrap.isFav ? Theme.accentHi : "transparent"
                                            border.width: 1
                                            opacity: (tileWrap.isFav || gMa.containsMouse || starMa.containsMouse) ? 1.0 : 0.0
                                            Behavior on opacity { NumberAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: tileWrap.isFav ? "\udb81\udcce" : "\udb81\udcd2"
                                                color: tileWrap.isFav ? Theme.accentHi : Theme.fgMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 12
                                            }

                                            MouseArea {
                                                id: starMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Config.toggleFavoriteWallpaper(tileWrap.modelData.path)
                                            }
                                        }

                                        // GIF / ACTIVE badges (top-right)
                                        Row {
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 7
                                            spacing: 4

                                            Rectangle {
                                                visible: tileWrap.modelData.isGif
                                                width: 28; height: 18; radius: 5
                                                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.88)
                                                border.color: Theme.border; border.width: 1
                                                Text { anchors.centerIn: parent; text: "GIF"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 9; font.bold: true }
                                            }

                                            Rectangle {
                                                visible: tileWrap.isCur
                                                width: 46; height: 18; radius: 5
                                                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.9)
                                                border.color: Theme.accentHi; border.width: 1
                                                Text { anchors.centerIn: parent; text: "ACTIVE"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 9; font.bold: true }
                                            }
                                        }

                                        // Selection / hover border
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 9
                                            color: "transparent"
                                            border.color: tileWrap.isSel ? Theme.accentHi : (tileWrap.isCur ? Theme.accentSoft : (gMa.containsMouse ? Theme.border : Theme.borderSubtle))
                                            border.width: tileWrap.isSel ? 2 : 1
                                            Behavior on border.color { ColorAnimation { duration: 120 } }
                                        }
                                    }
                                }
                            }
                        }

                        // ---------- FOOTER: SELECTED + APPLY ----------
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 50
                            radius: 10
                            color: Theme.surfaceAlt
                            border.color: Theme.borderSubtle
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 8
                                spacing: 10

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        text: wpWin.selectedItem ? wpWin.selectedItem.name : "No wallpaper selected"
                                        color: Theme.fg
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: wpWin.selectedItem
                                            ? ("FOLDER · " + wpWin.selectedItem.folder.toUpperCase() + "   ·   ARROWS BROWSE   ENTER APPLY   ESC BACK")
                                            : "ARROWS BROWSE   ENTER APPLY   ESC BACK"
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    readonly property bool fav: wpWin.selectedItem ? Config.isFavoriteWallpaper(wpWin.selectedItem.path) : false
                                    visible: wpWin.selectedItem !== null
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: fav ? Theme.accentBg : (fFavMa.containsMouse ? Theme.surfaceHover : Theme.bg)
                                    border.color: fav ? Theme.accentHi : Theme.borderSubtle
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.fav ? "\udb81\udcce" : "\udb81\udcd2"
                                        color: parent.fav ? Theme.accentHi : Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 15
                                    }
                                    MouseArea {
                                        id: fFavMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (wpWin.selectedItem) Config.toggleFavoriteWallpaper(wpWin.selectedItem.path)
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 128
                                    Layout.preferredHeight: 36
                                    radius: 9
                                    opacity: wpWin.selectedItem ? 1.0 : 0.45
                                    color: apMa.containsMouse ? Theme.accent : Theme.accentBg
                                    border.color: Theme.accentHi
                                    border.width: 1
                                    scale: apMa.pressed ? 0.95 : 1.0
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 7
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: "\udb80\udd2c"; color: apMa.containsMouse ? Theme.bg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 14 }
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: "APPLY"; color: apMa.containsMouse ? Theme.bg : Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true; font.letterSpacing: 1.0 }
                                    }

                                    MouseArea {
                                        id: apMa
                                        anchors.fill: parent
                                        enabled: wpWin.selectedItem !== null
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wpWin.applySelectedAndReturn()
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
