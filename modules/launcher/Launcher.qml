import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.components

Scope {
    id: launcherScope

    PanelWindow {
        id: launchWin

        readonly property bool open: ShellState.launcherOpen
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

        WlrLayershell.namespace: "black-metal-launcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        property string query: ""
        property int    selectedIndex: 0
        property bool   gridView: true
        property var    clipItems: []
        property bool   clipLoaded: false

        readonly property string mode: ShellState.launcherMode
        readonly property int    gridCols: 3

        onOpenChanged: {
            if (open) {
                searchInput.text = ""
                query = ""
                selectedIndex = 0
                if (mode === "clip") loadClipboard()
                focusTimer.restart()
            }
        }

        Timer {
            id: focusTimer
            interval: 16
            repeat: false
            onTriggered: searchInput.forceActiveFocus()
        }

        // Safe inline math evaluator
        readonly property string calcResult: {
            let raw = query.trim()
            if (!raw) return ""
            const forced = raw.startsWith("=")
            if (forced) raw = raw.slice(1).trim()
            if (!raw) return ""
            if (!forced && !/[+\-*/%^()]/.test(raw)) return ""
            if (!/^[0-9\s+\-*/%().^]+$/.test(raw)) return ""
            try {
                const expr = raw.replace(/\^/g, "**")
                const val = Function("\"use strict\"; return (" + expr + ")")()
                if (typeof val === "number" && isFinite(val)) {
                    return Number.isInteger(val) ? String(val) : String(Math.round(val * 100000) / 100000)
                }
            } catch (e) {}
            return ""
        }

        readonly property var allApps: {
            const raw = DesktopEntries.applications ? DesktopEntries.applications.values : []
            const visible = []
            for (let i = 0; i < raw.length; i++) {
                const a = raw[i]
                if (a && !a.noDisplay && a.name) visible.push(a)
            }
            visible.sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()))
            return visible
        }

        readonly property var filteredApps: {
            const q = query.trim().toLowerCase()
            if (!q) return allApps
            const prefix = []
            const sub = []
            for (let i = 0; i < allApps.length; i++) {
                const a = allApps[i]
                const name = (a.name || "").toLowerCase()
                const gen = (a.genericName || "").toLowerCase()
                const com = (a.comment || "").toLowerCase()
                if (name.startsWith(q)) prefix.push(a)
                else if (name.includes(q) || gen.includes(q) || com.includes(q)) sub.push(a)
            }
            return prefix.concat(sub)
        }

        readonly property var filteredClips: {
            const q = query.trim().toLowerCase()
            if (!q) return clipItems
            return clipItems.filter(it => it.preview.toLowerCase().includes(q))
        }

        onFilteredAppsChanged: selectedIndex = 0
        onFilteredClipsChanged: selectedIndex = 0
        onModeChanged: {
            selectedIndex = 0
            if (mode === "clip") loadClipboard()
            if (open) {
                modeSwapAnim.restart()
                searchInput.forceActiveFocus()
            }
        }

        function setMode(m) {
            if (ShellState.launcherMode === m) {
                if (m === "clip") loadClipboard()
                searchInput.forceActiveFocus()
                return
            }
            ShellState.launcherMode = m
        }

        function cycleMode() {
            const order = ["apps", "clip", "run"]
            const next = order[(order.indexOf(mode) + 1) % order.length]
            setMode(next)
        }

        function loadClipboard() {
            clipBuf = []
            if (!clipListProc.running) clipListProc.running = true
        }

        property var clipBuf: []

        Process {
            id: clipListProc
            command: ["sh", "-c", "cliphist list 2>/dev/null | head -n 80"]
            stdout: SplitParser {
                onRead: line => {
                    if (!line) return
                    const tabIdx = line.indexOf("\t")
                    const idPart = tabIdx >= 0 ? line.slice(0, tabIdx) : ""
                    const preview = tabIdx >= 0 ? line.slice(tabIdx + 1).trim() : line.trim()
                    if (preview.length > 0) {
                        launchWin.clipBuf.push({ raw: line, id: idPart, preview: preview })
                    }
                }
            }
            onExited: {
                launchWin.clipItems = launchWin.clipBuf.slice()
                launchWin.clipLoaded = true
            }
        }

        function copyCalc() {
            if (!calcResult) return
            Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", calcResult])
            ShellState.launcherOpen = false
        }

        function activateSelected() {
            if (calcResult.length > 0 && (query.trim().startsWith("=") || (mode === "apps" && filteredApps.length === 0))) {
                copyCalc()
                return
            }
            if (mode === "apps") {
                const app = filteredApps[selectedIndex]
                if (!app) return
                ShellState.launcherOpen = false
                app.execute()
            } else if (mode === "clip") {
                const item = filteredClips[selectedIndex]
                if (!item) return
                Quickshell.execDetached(["sh", "-c", "printf '%s\n' \"$1\" | cliphist decode | wl-copy", "sh", item.raw])
                ShellState.launcherOpen = false
            } else if (mode === "run") {
                const cmd = query.trim()
                if (!cmd) return
                ShellState.launcherOpen = false
                Quickshell.execDetached(["sh", "-c", cmd])
            }
        }

        function moveSelection(delta) {
            const len = mode === "apps" ? filteredApps.length : (mode === "clip" ? filteredClips.length : 0)
            if (len <= 0) return
            selectedIndex = (selectedIndex + delta + len) % len
            if (mode === "apps") {
                if (gridView) appGrid.positionViewAtIndex(selectedIndex, GridView.Contain)
                else appList.positionViewAtIndex(selectedIndex, ListView.Contain)
            } else if (mode === "clip") {
                clipList.positionViewAtIndex(selectedIndex, ListView.Contain)
            }
        }

        // Transparent click-outside catcher
        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.launcherOpen = false
        }

        // Morphs smoothly outward to the right directly from the top-left Arch emblem (mirrors ControlCenter)
        HudCard {
            id: panel
            readonly property real targetW: 696
            readonly property real targetH: Math.min(540, launchWin.height - (Config.showMediaInBar ? 48 : 24))
            readonly property real startW: 36
            readonly property real startH: 34
            readonly property real p: launchWin.animP

            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: Config.barWidth + Config.barMargin + (Config.barMargin * p)
            anchors.topMargin: (Config.showMediaInBar ? 36 : Config.barMargin) + (10 * (1.0 - p))

            width: startW + (targetW - startW) * p
            height: startH + (targetH - startH) * p
            opacity: Math.min(1.0, p * 2.4)
            clip: true

            showCrest: true
            crestWidth: 84
            surfaceOpacity: 0.96

            // Left dusty-rose bridge tick linking visually back to the rail's Arch logo
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.topMargin: 14
                width: 2
                height: 28
                radius: 1
                color: Theme.accentHi
                opacity: panel.p
            }

            MouseArea { anchors.fill: parent }

            // Fixed-size inner stage so content glides smoothly into view without squishing during bloom
            Item {
                width: panel.targetW
                height: panel.targetH
                opacity: Math.max(0.0, Math.min(1.0, (panel.p - 0.25) / 0.75))

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                spacing: 12

                // ==================== SEARCH CAPSULE + MODE SWITCHER ====================
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: Theme.radiusMd
                    color: Theme.surfaceAlt
                    border.color: searchInput.activeFocus ? Theme.accentSoft : Theme.borderSubtle
                    border.width: 1

                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 8
                        spacing: 10

                        Text {
                            text: launchWin.mode === "clip" ? "\udb80\udd4c" : (launchWin.mode === "run" ? "\udb80\udd8d" : "\udb80\udf49")
                            color: Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 16
                            scale: launchWin.query.length > 0 ? 1.1 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            color: Theme.fg
                            selectionColor: Theme.accentSoft
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            clip: true
                            onTextChanged: launchWin.query = text

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: {
                                    if (launchWin.mode === "clip") return "Filter clipboard history..."
                                    if (launchWin.mode === "run") return "Execute shell command..."
                                    return "Search apps, calculate (= 2+2), or Tab for Clip / Run..."
                                }
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                                visible: searchInput.text.length === 0
                            }

                            Keys.onEscapePressed: ShellState.launcherOpen = false
                            Keys.onTabPressed: event => {
                                launchWin.cycleMode()
                                event.accepted = true
                            }
                            Keys.onDownPressed: {
                                launchWin.moveSelection(launchWin.mode === "apps" && launchWin.gridView ? launchWin.gridCols : 1)
                            }
                            Keys.onUpPressed: {
                                launchWin.moveSelection(launchWin.mode === "apps" && launchWin.gridView ? -launchWin.gridCols : -1)
                            }
                            Keys.onRightPressed: event => {
                                if (launchWin.mode === "apps" && launchWin.gridView && searchInput.cursorPosition === searchInput.text.length) {
                                    launchWin.moveSelection(1)
                                    event.accepted = true
                                }
                            }
                            Keys.onLeftPressed: event => {
                                if (launchWin.mode === "apps" && launchWin.gridView && searchInput.cursorPosition === 0) {
                                    launchWin.moveSelection(-1)
                                    event.accepted = true
                                }
                            }
                            Keys.onReturnPressed: launchWin.activateSelected()
                            Keys.onEnterPressed: launchWin.activateSelected()
                        }

                        // Mode pills (APPS | CLIP | RUN)
                        Row {
                            spacing: 4
                            Repeater {
                                model: [
                                    { id: "apps", icon: "\udb80\udc3b", label: "APPS" },
                                    { id: "clip", icon: "\udb80\udd4c", label: "CLIP" },
                                    { id: "run",  icon: "\udb80\udd8d", label: "RUN"  }
                                ]
                                delegate: Rectangle {
                                    id: tabPill
                                    required property var modelData
                                    readonly property bool active: launchWin.mode === modelData.id
                                    width: tabRow.implicitWidth + 14
                                    height: 28
                                    radius: 6
                                    color: active ? Theme.accentBg : (tabMa.containsMouse ? Theme.surfaceHover : "transparent")
                                    border.color: active ? Theme.accentHi : (tabMa.containsMouse ? Theme.borderSubtle : "transparent")
                                    border.width: 1
                                    scale: tabMa.pressed ? 0.93 : (tabMa.containsMouse ? 1.05 : 1.0)

                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Behavior on border.color { ColorAnimation { duration: 140 } }
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                                    Row {
                                        id: tabRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        Text {
                                            text: tabPill.modelData.icon
                                            color: tabPill.active ? Theme.accentHi : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                            Behavior on color { ColorAnimation { duration: 130 } }
                                        }
                                        Text {
                                            text: tabPill.modelData.label
                                            color: tabPill.active ? Theme.fg : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            font.bold: tabPill.active
                                            Behavior on color { ColorAnimation { duration: 130 } }
                                        }
                                    }

                                    MouseArea {
                                        id: tabMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: launchWin.setMode(tabPill.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== INLINE INSTANT CALCULATOR BANNER (SMOOTH UNFOLD) ====================
                Rectangle {
                    readonly property bool hasCalc: launchWin.calcResult.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: hasCalc ? 38 : 0
                    radius: Theme.radiusSm
                    color: calcMa.containsMouse ? Theme.accent : Theme.accentBg
                    border.color: Theme.accentHi
                    border.width: hasCalc ? 1 : 0
                    opacity: hasCalc ? 1.0 : 0.0
                    visible: Layout.preferredHeight > 1
                    clip: true
                    scale: calcMa.pressed ? 0.98 : 1.0

                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    Behavior on color { ColorAnimation { duration: 110 } }
                    Behavior on scale { NumberAnimation { duration: 90 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Text {
                            text: "\udb82\ude9a"
                            color: calcMa.containsMouse ? Theme.bg : Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 15
                        }
                        Text {
                            text: "= " + launchWin.calcResult
                            color: calcMa.containsMouse ? Theme.bg : Theme.fg
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        Text {
                            text: "CLICK OR ENTER TO COPY"
                            color: calcMa.containsMouse ? Theme.bg : Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    MouseArea {
                        id: calcMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: launchWin.copyCalc()
                    }
                }

                // ==================== MAIN CONTENT STAGE (MODE TRANSITION ANIMATED) ====================
                Item {
                    id: contentStage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    property real swapX: 0
                    transform: Translate { x: contentStage.swapX }

                    ParallelAnimation {
                        id: modeSwapAnim
                        NumberAnimation { target: contentStage; property: "swapX";   from: 16;   to: 0;   duration: 180; easing.type: Easing.OutCubic }
                        NumberAnimation { target: contentStage; property: "opacity"; from: 0.25; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                    }

                    // ---------- APPS: 3-COLUMN VISUAL CARD GRID ----------
                    GridView {
                        id: appGrid
                        visible: launchWin.mode === "apps" && launchWin.gridView
                        anchors.fill: parent
                        cellWidth: Math.floor(width / launchWin.gridCols)
                        cellHeight: 74
                        clip: true
                        model: launchWin.filteredApps
                        currentIndex: launchWin.selectedIndex

                        delegate: Item {
                            id: cardWrap
                            required property var modelData
                            required property int index
                            readonly property bool isSel: index === launchWin.selectedIndex

                            width: appGrid.cellWidth
                            height: appGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: Theme.radiusSm
                                color: cardWrap.isSel ? Theme.accentBg : (cardMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                                border.color: cardWrap.isSel ? Theme.accentHi : (cardMa.containsMouse ? Theme.border : Theme.borderSubtle)
                                border.width: 1
                                scale: cardMa.pressed ? 0.95 : (cardWrap.isSel ? 1.02 : 1.0)

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }

                                // Animated top-right active dot
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 7
                                    width: 5
                                    height: 5
                                    radius: 3
                                    color: Theme.accentHi
                                    scale: cardWrap.isSel ? 1.0 : 0.0
                                    opacity: cardWrap.isSel ? 1.0 : 0.0
                                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 42
                                        Layout.preferredHeight: 42
                                        radius: 8
                                        color: Theme.bg
                                        border.color: cardWrap.isSel ? Theme.accentSoft : Theme.borderSubtle
                                        border.width: 1
                                        Behavior on border.color { ColorAnimation { duration: 120 } }

                                        Image {
                                            id: gridIcon
                                            anchors.centerIn: parent
                                            width: 26
                                            height: 26
                                            source: cardWrap.modelData.icon ? Quickshell.iconPath(cardWrap.modelData.icon, true) : ""
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            smooth: true
                                            visible: status === Image.Ready
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: gridIcon.status !== Image.Ready
                                            text: (cardWrap.modelData.name || "?").slice(0, 1).toUpperCase()
                                            color: Theme.accentHi
                                            font.family: Theme.fontMono
                                            font.pixelSize: 16
                                            font.bold: true
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: cardWrap.modelData.name || ""
                                            color: cardWrap.isSel ? Theme.fg : Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                            font.bold: cardWrap.isSel
                                            elide: Text.ElideRight
                                            Behavior on color { ColorAnimation { duration: 110 } }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: cardWrap.modelData.genericName || cardWrap.modelData.comment || "Application"
                                            color: cardWrap.isSel ? Theme.accentHi : Theme.fgDim
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                            Behavior on color { ColorAnimation { duration: 110 } }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: cardMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: launchWin.selectedIndex = cardWrap.index
                                    onClicked: {
                                        launchWin.selectedIndex = cardWrap.index
                                        launchWin.activateSelected()
                                    }
                                }
                            }
                        }
                    }

                    // ---------- APPS: COMPACT LIST VIEW ----------
                    ListView {
                        id: appList
                        visible: launchWin.mode === "apps" && !launchWin.gridView
                        anchors.fill: parent
                        spacing: 4
                        clip: true
                        model: launchWin.filteredApps
                        currentIndex: launchWin.selectedIndex

                        delegate: Rectangle {
                            id: listRow
                            required property var modelData
                            required property int index
                            readonly property bool isSel: index === launchWin.selectedIndex

                            width: appList.width
                            height: 42
                            radius: Theme.radiusSm
                            color: isSel ? Theme.accentBg : (lrMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                            border.color: isSel ? Theme.accentHi : Theme.borderSubtle
                            border.width: 1
                            scale: lrMa.pressed ? 0.98 : 1.0

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }
                            Behavior on scale { NumberAnimation { duration: 90 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 12

                                Image {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    source: listRow.modelData.icon ? Quickshell.iconPath(listRow.modelData.icon, true) : ""
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                }
                                Text {
                                    text: listRow.modelData.name || ""
                                    color: listRow.isSel ? Theme.fg : Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                    font.bold: listRow.isSel
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: listRow.modelData.genericName || listRow.modelData.comment || ""
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: lrMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: launchWin.selectedIndex = listRow.index
                                onClicked: {
                                    launchWin.selectedIndex = listRow.index
                                    launchWin.activateSelected()
                                }
                            }
                        }
                    }

                    // ---------- CLIPBOARD HISTORY (CLIPHIST) ----------
                    ListView {
                        id: clipList
                        visible: launchWin.mode === "clip"
                        anchors.fill: parent
                        spacing: 5
                        clip: true
                        model: launchWin.filteredClips
                        currentIndex: launchWin.selectedIndex

                        delegate: Rectangle {
                            id: clipRow
                            required property var modelData
                            required property int index
                            readonly property bool isSel: index === launchWin.selectedIndex

                            width: clipList.width
                            height: 42
                            radius: Theme.radiusSm
                            color: isSel ? Theme.accentBg : (clMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt)
                            border.color: isSel ? Theme.accentHi : Theme.borderSubtle
                            border.width: 1
                            scale: clMa.pressed ? 0.98 : 1.0

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }
                            Behavior on scale { NumberAnimation { duration: 90 } }

                            // Left dusty-rose active indicator bar
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: clipRow.isSel ? (parent.height - 14) : 0
                                radius: 2
                                color: Theme.accentHi
                                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Text {
                                    text: String(clipRow.index + 1).padStart(2, "0")
                                    color: clipRow.isSel ? Theme.accentHi : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: clipRow.modelData.preview
                                    color: clipRow.isSel ? Theme.fg : Theme.fgMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }
                            }

                            MouseArea {
                                id: clMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: launchWin.selectedIndex = clipRow.index
                                onClicked: {
                                    launchWin.selectedIndex = clipRow.index
                                    launchWin.activateSelected()
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: launchWin.mode === "clip" && launchWin.filteredClips.length === 0
                            text: launchWin.clipLoaded ? "Clipboard history empty" : "Loading cliphist..."
                            color: Theme.fgDim
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                        }
                    }

                    // ---------- QUICK SHELL RUNNER ----------
                    Rectangle {
                        visible: launchWin.mode === "run"
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 68
                        radius: Theme.radiusSm
                        color: runMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                        border.color: launchWin.query.trim().length > 0 ? Theme.accentHi : Theme.borderSubtle
                        border.width: 1
                        scale: runMa.pressed ? 0.98 : 1.0

                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on border.color { ColorAnimation { duration: 130 } }
                        Behavior on scale { NumberAnimation { duration: 90 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 12

                            Text {
                                text: ">"
                                color: Theme.accentHi
                                font.family: Theme.fontMono
                                font.pixelSize: 18
                                font.bold: true
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: launchWin.query.trim().length > 0 ? launchWin.query.trim() : "Type any shell command and press Enter"
                                    color: launchWin.query.trim().length > 0 ? Theme.fg : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: "Runs detached in sh -c"
                                    color: Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                }
                            }
                        }

                        MouseArea {
                            id: runMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: launchWin.activateSelected()
                        }
                    }
                }

                // ==================== BOTTOM HUD FOOTER ====================
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.borderSubtle
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: {
                            if (launchWin.mode === "apps") return launchWin.filteredApps.length + " APPS"
                            if (launchWin.mode === "clip") return launchWin.filteredClips.length + " ENTRIES"
                            return "SHELL EXEC"
                        }
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                    }

                    Text {
                        text: "↑↓←→ NAV   ↵ OPEN   TAB MODE   ESC CLOSE"
                        color: Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        visible: launchWin.mode === "apps"
                        Layout.preferredWidth: 58
                        Layout.preferredHeight: 22
                        radius: 5
                        color: glMa.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
                        border.color: glMa.containsMouse ? Theme.accentSoft : Theme.borderSubtle
                        border.width: 1
                        scale: glMa.pressed ? 0.92 : (glMa.containsMouse ? 1.06 : 1.0)

                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on border.color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }

                        Text {
                            anchors.centerIn: parent
                            text: launchWin.gridView ? "\udb81\udd70 GRID" : "\udb80\ude79 LIST"
                            color: Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }

                        MouseArea {
                            id: glMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                launchWin.gridView = !launchWin.gridView
                                modeSwapAnim.restart()
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
