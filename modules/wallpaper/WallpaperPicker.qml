import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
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
        Behavior on animP { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }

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

        property string filterText: ""
        property string activeFolder: "ALL"   // "ALL" | folder name
        property bool   onlyFavs: false
        property int    selectedIndex: 0
        readonly property int gridCols: 3

        onOpenChanged: {
            if (open) {
                if (WallpaperService.wallpapers.length === 0) WallpaperService.refresh()
                selectCurrentOnOpen()
                wpFocusTimer.restart()
            }
        }

        onActiveFolderChanged: if (open) galleryFadeAnim.restart()
        onOnlyFavsChanged: if (open) galleryFadeAnim.restart()

        Timer {
            id: wpFocusTimer
            interval: 16
            repeat: false
            onTriggered: searchInput.forceActiveFocus()
        }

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

            onSelectedItemChanged: {
                if (open && selectedItem) previewPopAnim.restart()
            }

            onFilteredListChanged: {
                if (selectedIndex >= filteredList.length) {
                    selectedIndex = Math.max(0, filteredList.length - 1)
                }
            }

            function selectCurrentOnOpen() {
                if (!Config.currentWallpaper) return
                for (let i = 0; i < filteredList.length; i++) {
                    if (filteredList[i].path === Config.currentWallpaper) {
                        selectedIndex = i
                        galleryGrid.positionViewAtIndex(i, GridView.Center)
                        return
                    }
                }
            }

            function moveSelection(delta) {
                const len = filteredList.length
                if (len <= 0) return
                selectedIndex = (selectedIndex + delta + len) % len
                galleryGrid.positionViewAtIndex(selectedIndex, GridView.Contain)
            }

            function applySelected(forceMatugen) {
                if (!selectedItem) return
                WallpaperService.applyWallpaper(selectedItem.path, !!forceMatugen)
            }

            function pickRandom() {
                const picked = WallpaperService.applyRandom(filteredList)
                if (!picked) return
                for (let i = 0; i < filteredList.length; i++) {
                    if (filteredList[i].path === picked) {
                        selectedIndex = i
                        galleryGrid.positionViewAtIndex(i, GridView.Center)
                        break
                    }
                }
            }

            // Transparent click-outside catcher (consistent with all panels)
            MouseArea {
                anchors.fill: parent
                onClicked: ShellState.wallpaperOpen = false
            }

            // Reusable compact option chip inside the Inspector
            component OptChip: Rectangle {
                id: chip
                property string label: ""
                property bool   active: false
                signal clicked()

                implicitHeight: 24
                implicitWidth: Math.max(40, chipTxt.implicitWidth + 14)
                radius: 6
                color: active ? Theme.accentBg : (cMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                border.color: active ? Theme.accentHi : (cMa.containsMouse ? Theme.border : Theme.borderSubtle)
                border.width: 1
                scale: cMa.pressed ? 0.92 : (cMa.containsMouse ? 1.05 : 1.0)

                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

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

            // ==================== CENTERED OBSIDIAN WALLPAPER STUDIO ====================
            HudCard {
                id: studioCard
                anchors.centerIn: parent
                width: Math.min(960, parent.width - Config.barWidth - 48)
                height: Math.min(600, parent.height - 64)
                showCrest: true
                crestWidth: 96
                surfaceOpacity: 0.96

                scale: 0.93 + 0.07 * wpWin.animP
                opacity: wpWin.animP
                transform: Translate { y: (1.0 - wpWin.animP) * 18 }

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 10

                    // ==================== HEADER + SEARCH + QUICK ACTIONS ====================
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
                            text: "WALLPAPER STUDIO"
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1.2
                        }

                        // Search capsule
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
                                        text: "Search wallpapers (↑↓←→ browse, Enter apply, Esc close)..."
                                        color: Theme.fgDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 11
                                        visible: searchInput.text.length === 0
                                    }

                                    Keys.onEscapePressed: ShellState.wallpaperOpen = false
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
                                    Keys.onReturnPressed: wpWin.applySelected(false)
                                    Keys.onEnterPressed: wpWin.applySelected(false)
                                }

                                Text {
                                    text: wpWin.filteredList.length + " WALLS"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                }
                            }
                        }

                        // Random button
                        HudPill {
                            prefix: "\udb81\udc9f"
                            text: "RANDOM"
                            pixelSize: 10
                            onClicked: wpWin.pickRandom()
                        }

                        // Favorites filter toggle
                        HudPill {
                            prefix: wpWin.onlyFavs ? "\udb81\udcce" : "\udb81\udcd2"
                            text: "FAVS" + ((Config.wallpaperFavorites && Config.wallpaperFavorites.length > 0) ? (" " + Config.wallpaperFavorites.length) : "")
                            pixelSize: 10
                            active: wpWin.onlyFavs
                            onClicked: wpWin.onlyFavs = !wpWin.onlyFavs
                        }

                        // Rescan directory
                        HudPill {
                            prefix: "\udb81\udc50"
                            text: ""
                            pixelSize: 12
                            padX: 8
                            active: WallpaperService.scanning
                            onClicked: WallpaperService.refresh()
                        }

                        // Close button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 7
                            color: closeMa.containsMouse ? Theme.accentBg : Theme.surfaceAlt
                            border.color: closeMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                            border.width: 1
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

                    // ==================== AUTO-DISCOVERED FOLDER TABS ====================
                    Flickable {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        contentWidth: folderRow.implicitWidth
                        contentHeight: 26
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

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.borderSubtle
                    }

                    // ==================== MAIN 2-COLUMN STUDIO STAGE ====================
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 14

                        // ---------- LEFT: 3-COLUMN VISUAL GALLERY ----------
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
                                    ? "No favorite wallpapers yet — click ★ on any wallpaper"
                                    : (WallpaperService.scanning ? "Scanning ~/Pictures/wallpapers..." : "No wallpapers match filter")
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                            }

                            GridView {
                                id: galleryGrid
                                visible: wpWin.filteredList.length > 0
                                anchors.fill: parent
                                cellWidth: Math.floor(width / wpWin.gridCols)
                                cellHeight: Math.round(cellWidth * 0.62)
                                clip: true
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
                                        radius: 8
                                        color: Theme.surfaceAlt
                                        antialiasing: true
                                        scale: gMa.pressed ? 0.97 : (gMa.containsMouse ? 1.02 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                                        Image {
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: tileCap.top
                                            source: "file://" + tileWrap.modelData.path
                                            sourceSize: Qt.size(320, 180)
                                            asynchronous: true
                                            cache: true
                                            fillMode: Image.PreserveAspectCrop
                                        }

                                        // Bottom caption strip
                                        Rectangle {
                                            id: tileCap
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 24
                                            color: tileWrap.isSel ? Theme.accentBg : Theme.surfaceAlt

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                verticalAlignment: Text.AlignVCenter
                                                text: tileWrap.modelData.name
                                                color: tileWrap.isSel ? Theme.fg : Theme.fgMuted
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                font.bold: tileWrap.isSel
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Main click / double-click catcher
                                        MouseArea {
                                            id: gMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpWin.selectedIndex = tileWrap.index
                                            onDoubleClicked: {
                                                wpWin.selectedIndex = tileWrap.index
                                                wpWin.applySelected(false)
                                            }
                                        }

                                        // Top-left Favorite star button
                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.margins: 6
                                            width: 22
                                            height: 22
                                            radius: 6
                                            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, tileWrap.isFav ? 0.85 : (starMa.containsMouse ? 0.80 : 0.45))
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

                                        // Top-right ACTIVE / GIF badges
                                        Row {
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            spacing: 4

                                            Rectangle {
                                                visible: tileWrap.modelData.isGif
                                                width: 28; height: 18; radius: 4
                                                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.86)
                                                border.color: Theme.border; border.width: 1
                                                Text { anchors.centerIn: parent; text: "GIF"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 9; font.bold: true }
                                            }

                                            Rectangle {
                                                visible: tileWrap.isCur
                                                width: 44; height: 18; radius: 4
                                                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.88)
                                                border.color: Theme.accentHi; border.width: 1
                                                Text { anchors.centerIn: parent; text: "ACTIVE"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 9; font.bold: true }
                                            }
                                        }

                                        // Crisp border overlay
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 8
                                            color: "transparent"
                                            border.color: tileWrap.isSel ? Theme.accentHi : (tileWrap.isCur ? Theme.accentSoft : (gMa.containsMouse ? Theme.border : Theme.borderSubtle))
                                            border.width: tileWrap.isSel ? 2 : 1
                                            Behavior on border.color { ColorAnimation { duration: 120 } }
                                        }
                                    }
                                }
                            }
                        }

                        // Vertical divider
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: Theme.borderSubtle
                        }

                        // ---------- RIGHT: LIVE PREVIEW + AWWW FX INSPECTOR ----------
                        Flickable {
                            Layout.preferredWidth: 278
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: inspectorCol.implicitHeight
                            clip: true

                            ColumnLayout {
                                id: inspectorCol
                                width: parent.width
                                spacing: 11

                                // Large crisp live preview (smooth cross-pop on selection change)
                                ClippingRectangle {
                                    id: previewBox
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 146
                                    radius: 8
                                    color: Theme.surfaceAlt
                                    antialiasing: true

                                    ParallelAnimation {
                                        id: previewPopAnim
                                        NumberAnimation { target: previewBox; property: "scale";   from: 0.96; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
                                        NumberAnimation { target: previewBox; property: "opacity"; from: 0.65; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
                                    }

                                    Image {
                                        id: studioPrevImg
                                        anchors.fill: parent
                                        source: wpWin.selectedItem ? ("file://" + wpWin.selectedItem.path) : ""
                                        sourceSize: Qt.size(520, 292)
                                        asynchronous: true
                                        fillMode: Image.PreserveAspectCrop
                                        visible: wpWin.selectedItem !== null && !Config.wpFxNeedsPixel
                                    }

                                    MultiEffect {
                                        anchors.fill: parent
                                        visible: wpWin.selectedItem !== null && Config.wpFxNeedsPixel
                                        source: studioPrevImg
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
                                        visible: wpWin.selectedItem !== null && Config.wpFxDim > 0.005
                                        color: Qt.rgba(0.02, 0.02, 0.03, Config.wpFxDim)
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: wpWin.selectedItem === null
                                        text: "\udb83\ude09"
                                        color: Theme.border
                                        font.family: Theme.fontMono
                                        font.pixelSize: 28
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: "transparent"
                                        border.color: Theme.borderSubtle
                                        border.width: 1
                                    }
                                }

                                // Selected filename + folder + Star toggle
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: wpWin.selectedItem ? wpWin.selectedItem.name : "No Selection"
                                            color: Theme.fg
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: wpWin.selectedItem ? ("FOLDER · " + wpWin.selectedItem.folder.toUpperCase()) : ""
                                            color: Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Rectangle {
                                        visible: wpWin.selectedItem !== null
                                        readonly property bool fav: wpWin.selectedItem ? Config.isFavoriteWallpaper(wpWin.selectedItem.path) : false
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: 7
                                        color: fav ? Theme.accentBg : Theme.surfaceAlt
                                        border.color: fav ? Theme.accentHi : Theme.borderSubtle
                                        border.width: 1

                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.fav ? "\udb81\udcce" : "\udb81\udcd2"
                                            color: parent.fav ? Theme.accentHi : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 14
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (wpWin.selectedItem) Config.toggleFavoriteWallpaper(wpWin.selectedItem.path)
                                            }
                                        }
                                    }
                                }

                                // Primary APPLY + EXTRACT buttons
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34
                                        radius: 8
                                        color: applyMa.containsMouse ? Theme.accent : Theme.accentBg
                                        border.color: Theme.accentHi
                                        border.width: 1
                                        scale: applyMa.pressed ? 0.94 : (applyMa.containsMouse ? 1.03 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Text { text: "\udb80\udd2c"; color: applyMa.containsMouse ? Theme.bg : Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 14 }
                                            Text { text: "APPLY"; color: applyMa.containsMouse ? Theme.bg : Theme.fg; font.family: Theme.fontMono; font.pixelSize: 11; font.bold: true }
                                        }
                                        MouseArea {
                                            id: applyMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpWin.applySelected(false)
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 108
                                        Layout.preferredHeight: 34
                                        radius: 8
                                        color: extMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                                        border.color: extMa.containsMouse ? Theme.accentHi : Theme.borderSubtle
                                        border.width: 1
                                        scale: extMa.pressed ? 0.94 : (extMa.containsMouse ? 1.03 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on border.color { ColorAnimation { duration: 120 } }
                                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 5
                                            Text { text: "\udb80\udfd8"; color: Theme.accentHi; font.family: Theme.fontMono; font.pixelSize: 13 }
                                            Text { text: "EXTRACT"; color: Theme.fg; font.family: Theme.fontMono; font.pixelSize: 10; font.bold: true }
                                        }
                                        MouseArea {
                                            id: extMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpWin.applySelected(true)
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.borderSubtle }

                                // Transition Type selector
                                Text {
                                    text: "TRANSITION EFFECT"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 5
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

                                // Transition Duration / Speed
                                Text {
                                    text: "SPEED (DURATION)"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }

                                Row {
                                    spacing: 5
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

                                // Transition Origin (for grow / outer)
                                Text {
                                    visible: Config.wallpaperTransition === "grow" || Config.wallpaperTransition === "outer"
                                    text: "ORIGIN POINT"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }

                                Flow {
                                    visible: Config.wallpaperTransition === "grow" || Config.wallpaperTransition === "outer"
                                    Layout.fillWidth: true
                                    spacing: 5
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

                                // Resize Mode
                                Text {
                                    text: "RESIZE MODE"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }

                                Row {
                                    spacing: 5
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

                                // Scale Filter
                                Text {
                                    text: "SCALE FILTER"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }

                                Row {
                                    spacing: 5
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

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.borderSubtle }

                                // Live Wallpaper Overlay FX Quick Presets
                                Text {
                                    text: "OVERLAY FX PRESET"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 5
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
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.borderSubtle }

                                // Auto-Matugen & One-Click Dusty Rose Reset
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    OptChip {
                                        Layout.fillWidth: true
                                        label: Config.matugenOnWallpaper ? "AUTO-MATUGEN: ON" : "AUTO-MATUGEN: OFF"
                                        active: Config.matugenOnWallpaper
                                        onClicked: {
                                            Config.matugenOnWallpaper = !Config.matugenOnWallpaper
                                            Config.save()
                                        }
                                    }

                                    OptChip {
                                        label: "DUSTY ROSE"
                                        active: Config.themeMode === "static" && Config.themePreset === "black-metal"
                                        onClicked: Theme.applyStatic("black-metal")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
}
