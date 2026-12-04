pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Pam
import qs.services

Item {
    id: root

    // Shared lock state across all monitor surfaces
    QtObject {
        id: lockState

        property string password: ""
        property bool   authenticating: false
        property string errorMsg: ""
        property int    shakeTrigger: 0
        property int    focusTrigger: 0
        property bool   capsLockOn: false
        property string snapshotUrl: ""
        property int    snapshotSlot: 0
        readonly property bool isPreview: ShellState.lockPreviewOpen && !ShellState.lockScreenOpen

        readonly property string resolvedAvatar: {
            if (Config.profileAvatar && Config.profileAvatar.length > 0) {
                return Config.profileAvatar.startsWith("file://")
                    ? Config.profileAvatar
                    : ("file://" + Config.profileAvatar)
            }
            if (SystemInfoService.hasFaceAvatar) {
                return "file://" + Config.homeDir + "/.face"
            }
            return ""
        }

        readonly property string displayUser: (Config.profileName || SystemInfoService.username || "user").trim()
        readonly property string avatarInitial: displayUser.length > 0 ? displayUser.charAt(0).toUpperCase() : "Z"

        readonly property string shortUptime: {
            const raw = (SystemStatsService.uptimeStr || "").trim()
            if (!raw) return "--"
            let h = 0
            let m = 0
            let d = 0
            const dm = /(\d+)\s*day/.exec(raw)
            const hm = /(\d+)\s*hour/.exec(raw)
            const mm = /(\d+)\s*min/.exec(raw)
            if (dm) d = parseInt(dm[1], 10)
            if (hm) h = parseInt(hm[1], 10)
            if (mm) m = parseInt(mm[1], 10)
            if (d > 0) return d + "d " + h + "h"
            if (h > 0) return h + "h " + m + "m"
            return m + "m"
        }

        function clearPassword() {
            password = ""
            errorMsg = ""
        }

        function submitPassword() {
            if (lockState.isPreview) {
                clearPassword()
                ShellState.closeLockPreview()
                return
            }
            if (authenticating || password.length === 0) return
            authenticating = true
            errorMsg = ""
            if (!pam.start()) {
                authenticating = false
                errorMsg = "Could not start PAM session"
                shakeTrigger++
            }
        }

        function captureAndEngageLock() {
            if (Config.lockBackdrop === "screen") {
                snapshotSlot = (snapshotSlot + 1) % 2
                const dst = Config.stateDir + "/lock-bg-" + snapshotSlot + ".jpg"
                grimProc._targetPath = dst
                if (grimProc.running) grimProc.running = false
                grimProc.command = ["sh", "-c", "mkdir -p \"$1\" && grim -t jpeg -q 82 \"$2\"", "sh", Config.stateDir, dst]
                grimProc.running = true
                grimFallbackTimer.restart()
            } else {
                snapshotUrl = ""
                ShellState.lockPending = false
                ShellState.lockScreenOpen = true
            }
        }

        function refreshCapsLock() {
            if (!capsProc.running) capsProc.running = true
        }
    }

    Timer {
        id: focusDelayTimer
        interval: 90
        repeat: false
        onTriggered: lockState.focusTrigger++
    }

    Timer {
        id: grimFallbackTimer
        interval: 450
        repeat: false
        onTriggered: {
            if (grimProc.running) grimProc.running = false
            lockState.snapshotUrl = ""
            if (ShellState.lockPending) {
                ShellState.lockPending = false
                ShellState.lockScreenOpen = true
            }
        }
    }

    Process {
        id: grimProc
        property string _targetPath: ""
        running: false
        onExited: code => {
            grimFallbackTimer.stop()
            lockState.snapshotUrl = (code === 0 && _targetPath.length > 0) ? ("file://" + _targetPath) : ""
            if (ShellState.lockPending) {
                ShellState.lockPending = false
                ShellState.lockScreenOpen = true
            }
        }
    }

    Connections {
        target: ShellState
        function onBeginLockCapture() {
            lockState.captureAndEngageLock()
        }
        function onLockScreenOpenChanged() {
            if (ShellState.lockScreenOpen) {
                lockState.password = ""
                lockState.errorMsg = ""
                lockState.authenticating = false
                lockState.refreshCapsLock()
                focusDelayTimer.restart()
            } else {
                focusDelayTimer.stop()
                lockState.password = ""
                lockState.errorMsg = ""
                lockState.authenticating = false
            }
        }
        function onLockPreviewOpenChanged() {
            if (ShellState.lockPreviewOpen && !ShellState.lockScreenOpen) {
                lockState.password = ""
                lockState.errorMsg = ""
                lockState.authenticating = false
                lockState.refreshCapsLock()
                focusDelayTimer.restart()
            } else if (!ShellState.lockScreenOpen) {
                lockState.password = ""
                lockState.errorMsg = ""
                lockState.authenticating = false
            }
        }
    }

    Process {
        id: capsProc
        running: false
        command: ["sh", "-c", "grep -q 1 /sys/class/leds/input*::capslock/brightness 2>/dev/null"]
        onExited: code => {
            lockState.capsLockOn = (code === 0)
        }
    }

    Timer {
        id: mediaPosTimer
        interval: 1000
        repeat: true
        running: (ShellState.lockScreenOpen || ShellState.lockPreviewOpen) && Config.lockShowMedia && MediaService.isPlaying && MediaService.length > 0
        onTriggered: MediaService.refreshPosition()
    }

    PamContext {
        id: pam
        config: "system-auth"
        user: SystemInfoService.username

        onPamMessage: {
            if (pam.responseRequired) {
                pam.respond(lockState.password)
            }
        }

        onCompleted: result => {
            lockState.authenticating = false
            if (result === PamResult.Success) {
                lockState.password = ""
                lockState.errorMsg = ""
                ShellState.unlockScreen()
            } else {
                lockState.password = ""
                lockState.errorMsg = result === PamResult.MaxTries
                    ? "Too many failed attempts"
                    : "Incorrect password"
                lockState.shakeTrigger++
                lockState.focusTrigger++
            }
        }

        onError: err => {
            lockState.authenticating = false
            lockState.password = ""
            lockState.errorMsg = "Auth error (" + PamError.toString(err) + ")"
            lockState.shakeTrigger++
            lockState.focusTrigger++
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: ShellState.lockScreenOpen

        WlSessionLockSurface {
            id: lockSurface
            color: "#09090d"

            property real enterP: 0.0
            Component.onCompleted: {
                enterP = 1.0
                focusDelayTimer.restart()
            }

            Behavior on enterP {
                NumberAnimation { duration: 340; easing.type: Easing.OutCubic }
            }

            // 1. Pre-lock snapshot + wallpaper fallback, blurred & dimmed cleanly (no ScreencopyView)
            LockBackdrop {
                anchors.fill: parent
            }

            // Click anywhere outside interactive controls to focus password input
            MouseArea {
                anchors.fill: parent
                onClicked: lockState.focusTrigger++
            }

            // 2. Active Selectable Lock Layout
            Loader {
                id: layoutLoader
                anchors.fill: parent
                active: ShellState.lockScreenOpen
                opacity: lockSurface.enterP
                scale: 0.97 + 0.03 * lockSurface.enterP
                sourceComponent: {
                    if (Config.lockLayout === "rail") return railLayout
                    if (Config.lockLayout === "landscape") return landscapeLayout
                    if (Config.lockLayout === "hud") return hudLayout
                    return swissLayout
                }
            }

            // 3. Screen-Edge Footer: Bottom-Left Caps Lock
            Row {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 28
                anchors.bottomMargin: 24
                spacing: 8
                opacity: lockSurface.enterP

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: lockState.capsLockOn ? Theme.accentHi : Theme.fgDim
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: lockState.capsLockOn ? "CAPS ON" : "CAPS OFF"
                    color: lockState.capsLockOn ? Theme.accentHi : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: lockState.capsLockOn
                    font.letterSpacing: 1.4
                }
            }

            // 4. Screen-Edge Footer: Bottom-Right Power Actions
            Row {
                visible: Config.lockShowPower
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 28
                anchors.bottomMargin: 20
                spacing: 8
                opacity: lockSurface.enterP

                LockPowerBtn {
                    glyph: "\udb82\udd04"
                    tip: "Suspend"
                    onClicked: Quickshell.execDetached(["systemctl", "suspend"])
                }
                LockPowerBtn {
                    glyph: "\udb81\udc50"
                    tip: "Reboot"
                    onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                }
                LockPowerBtn {
                    glyph: "\udb81\udc25"
                    tip: "Power Off"
                    danger: true
                    onClicked: Quickshell.execDetached(["systemctl", "poweroff"])
                }
            }
        }
    }

    // Safe Non-Locking Preview Window (never engages ext-session-lock-v1)
    PanelWindow {
        id: previewWin

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        color: "#09090d"
        visible: ShellState.lockPreviewOpen && !ShellState.lockScreenOpen

        WlrLayershell.namespace: "black-metal-lock-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        property real enterP: visible ? 1.0 : 0.0
        Behavior on enterP { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        Shortcut {
            enabled: previewWin.visible
            sequence: "Escape"
            onActivated: ShellState.closeLockPreview()
        }

        LockBackdrop {
            anchors.fill: parent
        }

        MouseArea {
            anchors.fill: parent
            onClicked: lockState.focusTrigger++
        }

        Loader {
            anchors.fill: parent
            active: previewWin.visible
            opacity: previewWin.enterP
            scale: 0.97 + 0.03 * previewWin.enterP
            sourceComponent: {
                if (Config.lockLayout === "rail") return railLayout
                if (Config.lockLayout === "landscape") return landscapeLayout
                if (Config.lockLayout === "hud") return hudLayout
                return swissLayout
            }
        }

        // Top preview indicator + quick Exit pill
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 14
            anchors.horizontalCenter: parent.horizontalCenter
            width: previewPillRow.implicitWidth + 24
            height: 30
            radius: 15
            color: Qt.rgba(14 / 255, 14 / 255, 18 / 255, 0.90)
            border.color: Theme.accentHi
            border.width: 1
            opacity: previewWin.enterP
            z: 50

            Row {
                id: previewPillRow
                anchors.centerIn: parent
                spacing: 10

                Rectangle {
                    width: 6; height: 6; radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.accentHi
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "PREVIEW MODE · ESC TO EXIT"
                    color: Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 1.2
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: exitPreviewTxt.implicitWidth + 14
                    height: 20
                    radius: 10
                    color: exitPrevMa.containsMouse ? Theme.accentHi : Theme.accentBg
                    border.color: Theme.accentSoft
                    border.width: 1

                    Text {
                        id: exitPreviewTxt
                        anchors.centerIn: parent
                        text: "Exit"
                        color: exitPrevMa.containsMouse ? Theme.bg : Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                    }

                    MouseArea {
                        id: exitPrevMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.closeLockPreview()
                    }
                }
            }
        }

        Row {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 28
            anchors.bottomMargin: 24
            spacing: 8
            opacity: previewWin.enterP

            Rectangle {
                width: 6; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: lockState.capsLockOn ? Theme.accentHi : Theme.fgDim
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: lockState.capsLockOn ? "CAPS ON" : "CAPS OFF"
                color: lockState.capsLockOn ? Theme.accentHi : Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: lockState.capsLockOn
                font.letterSpacing: 1.4
            }
        }

        Row {
            visible: Config.lockShowPower
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 28
            anchors.bottomMargin: 20
            spacing: 8
            opacity: previewWin.enterP

            LockPowerBtn { glyph: "\udb82\udd04"; tip: "Suspend (preview)"; onClicked: ShellState.closeLockPreview() }
            LockPowerBtn { glyph: "\udb81\udc50"; tip: "Reboot (preview)";  onClicked: ShellState.closeLockPreview() }
            LockPowerBtn { glyph: "\udb81\udc25"; tip: "Power Off (preview)"; danger: true; onClicked: ShellState.closeLockPreview() }
        }
    }

    component LockBackdrop: Item {
        id: bdRoot

        Item {
            id: bgSource
            anchors.fill: parent

            Image {
                anchors.fill: parent
                source: Config.currentWallpaper ? ("file://" + Config.currentWallpaper) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
            }

            Image {
                anchors.fill: parent
                source: Config.lockBackdrop === "screen" ? lockState.snapshotUrl : ""
                fillMode: Image.PreserveAspectCrop
                cache: false
                asynchronous: true
                visible: Config.lockBackdrop === "screen" && lockState.snapshotUrl.length > 0 && status === Image.Ready
            }
        }

        MultiEffect {
            anchors.fill: parent
            source: bgSource
            blurEnabled: Config.lockBlur > 0.005
            blurMax: 64
            blur: Config.lockBlur
            brightness: -0.18
            saturation: 0.12
        }

        Rectangle {
            anchors.fill: parent
            visible: Config.lockDim > 0.005
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.03, 0.03, 0.05, Math.min(0.92, Config.lockDim * 0.95)) }
                GradientStop { position: 0.5; color: Qt.rgba(0.04, 0.04, 0.06, Math.min(0.88, Config.lockDim * 0.78)) }
                GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.02, 0.04, Math.min(0.95, Config.lockDim * 1.15)) }
            }
        }
    }

    // =========================================================================
    // LAYOUT 1: SWISS ARCHITECTURAL HAIRLINE GRID
    // =========================================================================
    Component {
        id: swissLayout

        Item {
            anchors.fill: parent

            ClippingRectangle {
                id: swissMonolith
                anchors.centerIn: parent
                width: Math.min(parent.width - 72, 1080)
                height: Math.min(parent.height - 96, 620)
                radius: 16
                color: Qt.rgba(14 / 255, 14 / 255, 18 / 255, 0.86)
                border.color: Theme.borderSubtle
                border.width: 1

                // Top-left dusty-rose notch accent
                Rectangle {
                    x: 24
                    y: 0
                    width: 44
                    height: 3
                    radius: 1.5
                    color: Theme.accentHi
                    z: 20
                }

                // Header bar (48px)
                Item {
                    id: swissHdr
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 48

                    LockHeaderBrand {
                        anchors.left: parent.left
                        anchors.leftMargin: 24
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    LockStatusStrip {
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Horizontal 1px rule below header
                Rectangle {
                    id: swissTopRule
                    anchors.top: swissHdr.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Theme.borderSubtle
                }

                // Body area
                Item {
                    anchors.top: swissTopRule.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right

                    // Left Stage (58% width): Clock + Avatar + Password
                    Item {
                        id: swissLeftStage
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        width: Math.round(parent.width * 0.58)

                        Column {
                            anchors.centerIn: parent
                            spacing: 28

                            LockClockBlock {
                                anchors.horizontalCenter: parent.horizontalCenter
                                timeSize: 78
                                align: Qt.AlignHCenter
                            }

                            LockAvatarAuth {
                                anchors.horizontalCenter: parent.horizontalCenter
                                avatarSize: 140
                                inputWidth: 326
                            }
                        }
                    }

                    // Vertical 1px divider
                    Rectangle {
                        id: swissVertRule
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: swissLeftStage.right
                        width: 1
                        color: Theme.borderSubtle
                    }

                    // Right Grid Rail (42% width)
                    Item {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: swissVertRule.right
                        anchors.right: parent.right

                        readonly property real topH: Math.round(height * 0.39)
                        readonly property real midH: Math.round(height * 0.31)

                        // Top cell: Full-bleed Now Playing
                        LockNowPlayingCard {
                            id: swissMedia
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: parent.topH
                            bordered: false
                            cardRadius: 0
                        }

                        // Horizontal 1px rule 1
                        Rectangle {
                            id: swissMidRule1
                            anchors.top: swissMedia.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.borderSubtle
                        }

                        // Middle 50/50 split: Weather | Time Left
                        Item {
                            id: swissMidRow
                            anchors.top: swissMidRule1.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: parent.midH

                            LockWeatherCard {
                                id: swissWeather
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                width: Math.floor((parent.width - 1) / 2)
                                bordered: false
                                cardRadius: 0
                            }

                            Rectangle {
                                id: swissMidVert
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: swissWeather.right
                                width: 1
                                color: Theme.borderSubtle
                            }

                            LockTimeLeftCard {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: swissMidVert.right
                                anchors.right: parent.right
                                bordered: false
                                cardRadius: 0
                            }
                        }

                        // Horizontal 1px rule 2
                        Rectangle {
                            id: swissMidRule2
                            anchors.top: swissMidRow.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.borderSubtle
                        }

                        // Bottom cell: Notifications
                        LockNotificationsCard {
                            anchors.top: swissMidRule2.bottom
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            bordered: false
                            cardRadius: 0
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // LAYOUT 2: OPEN STAGE + DOCKED RIGHT RAIL
    // =========================================================================
    Component {
        id: railLayout

        Item {
            anchors.fill: parent

            readonly property real railW: Math.min(396, Math.max(330, Math.round(width * 0.31)))

            // Top-left floating status pill
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.topMargin: 24
                anchors.leftMargin: 28
                width: railTopRow.implicitWidth + 32
                height: 36
                radius: 18
                color: Qt.rgba(14 / 255, 14 / 255, 18 / 255, 0.80)
                border.color: Theme.borderSubtle
                border.width: 1

                Row {
                    id: railTopRow
                    anchors.centerIn: parent
                    spacing: 18

                    LockHeaderBrand {}

                    Rectangle {
                        width: 1
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.borderSubtle
                    }

                    LockStatusStrip {}
                }
            }

            // Open Stage (Left/Center)
            Item {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: rightRail.left
                anchors.margins: 28

                Column {
                    anchors.centerIn: parent
                    spacing: 30

                    LockClockBlock {
                        anchors.horizontalCenter: parent.horizontalCenter
                        timeSize: 84
                        align: Qt.AlignHCenter
                    }

                    LockAvatarAuth {
                        anchors.horizontalCenter: parent.horizontalCenter
                        avatarSize: 146
                        inputWidth: 336
                    }
                }
            }

            // Docked Right Vertical Grid Rail
            Column {
                id: rightRail
                anchors.right: parent.right
                anchors.rightMargin: 28
                anchors.verticalCenter: parent.verticalCenter
                width: parent.railW
                spacing: 12

                LockNowPlayingCard {
                    width: parent.width
                    height: 196
                    bordered: true
                    cardRadius: 14
                }

                Row {
                    width: parent.width
                    height: 164
                    spacing: 12

                    LockWeatherCard {
                        width: (parent.width - 12) / 2
                        height: parent.height
                        bordered: true
                        cardRadius: 14
                    }

                    LockTimeLeftCard {
                        width: (parent.width - 12) / 2
                        height: parent.height
                        bordered: true
                        cardRadius: 14
                    }
                }

                LockNotificationsCard {
                    width: parent.width
                    height: 164
                    bordered: true
                    cardRadius: 14
                }
            }
        }
    }

    // =========================================================================
    // LAYOUT 3: LANDSCAPE 12-COLUMN SPLIT
    // =========================================================================
    Component {
        id: landscapeLayout

        Item {
            anchors.fill: parent

            Rectangle {
                id: landFrame
                anchors.centerIn: parent
                width: Math.min(parent.width - 72, 1120)
                height: Math.min(parent.height - 96, 590)
                radius: 16
                color: Qt.rgba(14 / 255, 14 / 255, 18 / 255, 0.86)
                border.color: Theme.borderSubtle
                border.width: 1

                // Subtle top-left accent notch
                Rectangle {
                    x: 24
                    y: -1
                    width: 44
                    height: 3
                    radius: 1.5
                    color: Theme.accentHi
                }

                // Header
                Item {
                    id: landHdr
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 16
                    anchors.leftMargin: 24
                    anchors.rightMargin: 24
                    height: 22

                    LockHeaderBrand {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    LockStatusStrip {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Upper Hero Zone (Horizontal 2-column split)
                Item {
                    id: landHero
                    anchors.top: landHdr.bottom
                    anchors.topMargin: 14
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 28
                    anchors.rightMargin: 28
                    height: Math.round((parent.height - 76) * 0.54)

                    // Left: Left-aligned giant clock + date
                    Item {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        width: Math.round(parent.width * 0.48)

                        LockClockBlock {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            timeSize: 82
                            align: Qt.AlignLeft
                        }
                    }

                    // Vertical subtle divider
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: parent.height * 0.68
                        color: Theme.borderSubtle
                        opacity: 0.8
                    }

                    // Right: Avatar + Pill Password
                    Item {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        width: Math.round(parent.width * 0.48)

                        LockAvatarAuth {
                            anchors.centerIn: parent
                            avatarSize: 126
                            inputWidth: 316
                        }
                    }
                }

                // Lower 12-Col Deck
                Row {
                    id: landDeck
                    anchors.top: landHero.bottom
                    anchors.topMargin: 16
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 22
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 24
                    anchors.rightMargin: 24
                    spacing: 12

                    readonly property real availW: width - spacing * 3

                    LockNowPlayingCard {
                        width: Math.round(landDeck.availW * 0.37)
                        height: parent.height
                        bordered: true
                        cardRadius: 12
                    }

                    LockWeatherCard {
                        width: Math.round(landDeck.availW * 0.21)
                        height: parent.height
                        bordered: true
                        cardRadius: 12
                    }

                    LockTimeLeftCard {
                        width: Math.round(landDeck.availW * 0.21)
                        height: parent.height
                        bordered: true
                        cardRadius: 12
                    }

                    LockNotificationsCard {
                        width: landDeck.availW - Math.round(landDeck.availW * 0.37) - Math.round(landDeck.availW * 0.21) * 2
                        height: parent.height
                        bordered: true
                        cardRadius: 12
                    }
                }
            }
        }
    }

    // =========================================================================
    // LAYOUT 4: OPEN-CENTER HUD PERIMETER GRID
    // =========================================================================
    Component {
        id: hudLayout

        Item {
            anchors.fill: parent

            // Floating Center Stage
            Column {
                anchors.centerIn: parent
                spacing: 28

                LockClockBlock {
                    anchors.horizontalCenter: parent.horizontalCenter
                    timeSize: 84
                    align: Qt.AlignHCenter
                }

                LockAvatarAuth {
                    anchors.horizontalCenter: parent.horizontalCenter
                    avatarSize: 148
                    inputWidth: 336
                }
            }

            // Top-Left Corner: Status Bar + Weather
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.topMargin: 24
                anchors.leftMargin: 28
                width: 310
                height: 204
                radius: 14
                color: Qt.rgba(14 / 255, 14 / 255, 18 / 255, 0.80)
                border.color: Theme.borderSubtle
                border.width: 1

                Item {
                    id: hudTlHdr
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 12
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    height: 20

                    LockHeaderBrand {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    LockStatusStrip {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    id: hudTlRule
                    anchors.top: hudTlHdr.bottom
                    anchors.topMargin: 10
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Theme.borderSubtle
                }

                LockWeatherCard {
                    anchors.top: hudTlRule.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    bordered: false
                    cardRadius: 0
                }
            }

            // Top-Right Corner: Notifications
            LockNotificationsCard {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 24
                anchors.rightMargin: 28
                width: 290
                height: 170
                bordered: true
                cardRadius: 14
            }

            // Bottom-Left Corner: Now Playing (above Caps Lock footer)
            LockNowPlayingCard {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 28
                anchors.bottomMargin: 60
                width: 340
                height: 192
                bordered: true
                cardRadius: 14
            }

            // Bottom-Right Corner: Time Left (above Power buttons)
            LockTimeLeftCard {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 28
                anchors.bottomMargin: 68
                width: 290
                height: 162
                bordered: true
                cardRadius: 14
            }
        }
    }

    // =========================================================================
    // REUSABLE MODULAR COMPONENTS
    // =========================================================================

    component LockHeaderBrand: Row {
        spacing: 8

        Rectangle {
            width: 6
            height: 6
            radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.accentHi

            SequentialAnimation on opacity {
                running: ShellState.lockScreenOpen
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.35; duration: 1400; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.35; to: 1.0; duration: 1400; easing.type: Easing.InOutSine }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: SystemInfoService.hostname.toUpperCase() + " // LOCKED"
            color: Theme.accentHi
            font.family: Theme.fontMono
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 1.3
        }
    }

    component LockStatusStrip: Row {
        spacing: 12

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: SystemInfoService.wifiEnabled ? "\udb81\udda9" : "\udb81\uddaa"
            color: SystemInfoService.wifiEnabled ? Theme.fgMuted : Theme.fgDim
            font.family: Theme.fontMono
            font.pixelSize: 13
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: SystemInfoService.btEnabled ? "\udb80\udcaf" : "\udb80\udcb2"
            color: SystemInfoService.btEnabled ? Theme.fgMuted : Theme.fgDim
            font.family: Theme.fontMono
            font.pixelSize: 13
        }

        Row {
            visible: SystemInfoService.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: SystemInfoService.batteryCharging ? "\udb80\udc84" : "\udb80\udc79"
                color: SystemInfoService.batteryPercent <= 20 ? Theme.urgent : Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: SystemInfoService.batteryPercent + "%"
                color: SystemInfoService.batteryPercent <= 20 ? Theme.urgent : Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 11
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "up " + lockState.shortUptime
            color: Theme.fgMuted
            font.family: Theme.fontMono
            font.pixelSize: 11
        }
    }

    component LockClockBlock: Column {
        id: clkBlock
        property int timeSize: 74
        property int align: Qt.AlignHCenter

        spacing: 4

        Row {
            anchors.horizontalCenter: clkBlock.align === Qt.AlignHCenter ? parent.horizontalCenter : undefined
            anchors.left: clkBlock.align === Qt.AlignLeft ? parent.left : undefined
            spacing: 10

            Text {
                id: mainTimeText
                text: Qt.formatTime(SystemInfoService.now, Config.clock24h ? "HH:mm" : "hh:mm")
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: clkBlock.timeSize
                font.bold: true
                font.letterSpacing: 3
            }

            Column {
                anchors.bottom: mainTimeText.bottom
                anchors.bottomMargin: 13
                spacing: 2

                Text {
                    visible: !Config.clock24h
                    text: Qt.formatTime(SystemInfoService.now, "AP")
                    color: Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    font.bold: true
                }

                Text {
                    text: Qt.formatTime(SystemInfoService.now, "ss")
                    color: Theme.accentHi
                    font.family: Theme.fontMono
                    font.pixelSize: 22
                    font.bold: true
                }
            }
        }

        Text {
            anchors.horizontalCenter: clkBlock.align === Qt.AlignHCenter ? parent.horizontalCenter : undefined
            anchors.left: clkBlock.align === Qt.AlignLeft ? parent.left : undefined
            text: Qt.formatDate(SystemInfoService.now, "dddd, d MMMM yyyy")
            color: Theme.fgMuted
            font.family: Theme.fontMono
            font.pixelSize: 13
            font.letterSpacing: 0.4
        }
    }

    component LockAvatarAuth: Column {
        id: authBlock
        property int avatarSize: 140
        property int inputWidth: 320

        spacing: 11

        // Circular Avatar with dusty-rose halo + accent ring
        Item {
            width: authBlock.avatarSize + 14
            height: authBlock.avatarSize + 14
            anchors.horizontalCenter: parent.horizontalCenter

            // Soft dusty-rose halo glow
            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                radius: width / 2
                color: "transparent"
                border.color: lockState.errorMsg.length > 0 ? Theme.urgent : Theme.accentHi
                border.width: 2
                opacity: 0.20
            }

            ClippingRectangle {
                anchors.centerIn: parent
                width: authBlock.avatarSize
                height: authBlock.avatarSize
                radius: width / 2
                color: Qt.rgba(26 / 255, 26 / 255, 32 / 255, 0.94)
                border.color: lockState.errorMsg.length > 0 ? Theme.urgent : Theme.accentHi
                border.width: 2

                Image {
                    anchors.fill: parent
                    source: lockState.resolvedAvatar
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: lockState.resolvedAvatar.length > 0 && status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: lockState.resolvedAvatar.length === 0
                    text: lockState.avatarInitial
                    color: Theme.accentHi
                    font.family: Theme.fontMono
                    font.pixelSize: Math.round(authBlock.avatarSize * 0.34)
                    font.bold: true
                }
            }
        }

        // Username + optional bio
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lockState.displayUser
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 14
                font.bold: true
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Config.profileBio.trim().length > 0
                text: Config.profileBio.trim()
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 10
            }
        }

        // Full Pill Password Input (shakes on failed auth)
        Item {
            width: authBlock.inputWidth
            height: 46
            anchors.horizontalCenter: parent.horizontalCenter

            Rectangle {
                id: passBox
                width: parent.width
                height: parent.height
                radius: 23
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.92)
                border.width: 1
                border.color: lockState.errorMsg.length > 0
                    ? Theme.urgent
                    : (passInput.activeFocus ? Theme.accentHi : Theme.borderSubtle)

                property real shakeX: 0
                x: shakeX

                Connections {
                    target: lockState
                    function onShakeTriggerChanged() {
                        shakeAnim.restart()
                    }
                }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: passBox; property: "shakeX"; to: -10; duration: 45 }
                    NumberAnimation { target: passBox; property: "shakeX"; to: 10; duration: 55 }
                    NumberAnimation { target: passBox; property: "shakeX"; to: -7; duration: 50 }
                    NumberAnimation { target: passBox; property: "shakeX"; to: 7; duration: 50 }
                    NumberAnimation { target: passBox; property: "shakeX"; to: 0; duration: 45 }
                }

                // Left lock icon
                Text {
                    id: lockGlyph
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\udb80\udf3e"
                    color: lockState.errorMsg.length > 0
                        ? Theme.urgent
                        : (passInput.activeFocus ? Theme.accentHi : Theme.fgDim)
                    font.family: Theme.fontMono
                    font.pixelSize: 14
                }

                Text {
                    anchors.left: lockGlyph.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: passInput.text.length === 0
                    text: lockState.authenticating ? "Verifying..." : "Enter your password"
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                }

                TextInput {
                    id: passInput
                    anchors.left: lockGlyph.right
                    anchors.right: submitBtn.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    color: Theme.fg
                    selectionColor: Theme.accentBg
                    selectedTextColor: Theme.accentHi
                    font.family: Theme.fontMono
                    font.pixelSize: 15
                    enabled: !lockState.authenticating
                    clip: true

                    Component.onCompleted: {
                        text = lockState.password
                    }

                    Connections {
                        target: lockState
                        function onFocusTriggerChanged() {
                            passInput.forceActiveFocus()
                        }
                        function onPasswordChanged() {
                            if (passInput.text !== lockState.password) {
                                passInput.text = lockState.password
                            }
                        }
                    }

                    onTextEdited: {
                        lockState.password = text
                        if (lockState.errorMsg.length > 0) lockState.errorMsg = ""
                        lockState.refreshCapsLock()
                    }

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            if (lockState.isPreview) {
                                ShellState.closeLockPreview()
                            } else {
                                lockState.clearPassword()
                            }
                            event.accepted = true
                        } else if (event.key === Qt.Key_CapsLock) {
                            lockState.refreshCapsLock()
                        }
                    }

                    onAccepted: lockState.submitPassword()
                }

                Rectangle {
                    id: submitBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    radius: 17
                    color: lockState.authenticating
                        ? Theme.surfaceAlt
                        : (submitMa.containsMouse ? Theme.accent : Theme.accentHi)

                    Text {
                        anchors.centerIn: parent
                        text: lockState.authenticating ? "···" : "→"
                        color: lockState.authenticating ? Theme.fgMuted : "#09090d"
                        font.family: Theme.fontMono
                        font.pixelSize: 14
                        font.bold: true
                    }

                    MouseArea {
                        id: submitMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lockState.submitPassword()
                    }
                }
            }
        }

        // Calm status / error message
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: lockState.errorMsg.length > 0
                ? lockState.errorMsg
                : "Press Enter to unlock · Esc to clear"
            color: lockState.errorMsg.length > 0 ? Theme.urgent : Theme.fgDim
            font.family: Theme.fontMono
            font.pixelSize: 10
        }
    }

    component LockNowPlayingCard: ClippingRectangle {
        id: mediaCard
        property bool bordered: true
        property int cardRadius: 12
        readonly property bool activeMedia: Config.lockShowMedia && MediaService.hasPlayer

        radius: cardRadius
        color: bordered ? Qt.rgba(22 / 255, 22 / 255, 28 / 255, 0.78) : "transparent"
        border.color: Theme.borderSubtle
        border.width: bordered ? 1 : 0

        // Full-bleed blurred album art background
        Image {
            id: artBgImg
            anchors.fill: parent
            source: mediaCard.activeMedia ? MediaService.artUrl : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: mediaCard.activeMedia && MediaService.artUrl.length > 0
        }

        MultiEffect {
            anchors.fill: parent
            source: artBgImg
            visible: artBgImg.visible && artBgImg.status === Image.Ready
            blurEnabled: true
            blurMax: 32
            blur: 0.42
            brightness: -0.25
            saturation: 0.15
        }

        // Dark vertical scrim so text & controls stay crisp over any album art
        Rectangle {
            anchors.fill: parent
            visible: artBgImg.visible && artBgImg.status === Image.Ready
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(10 / 255, 10 / 255, 14 / 255, 0.48) }
                GradientStop { position: 0.55; color: Qt.rgba(10 / 255, 10 / 255, 14 / 255, 0.72) }
                GradientStop { position: 1.0; color: Qt.rgba(10 / 255, 10 / 255, 14 / 255, 0.88) }
            }
        }

        Item {
            anchors.fill: parent
            anchors.margins: 16

            // Subtle top-left status label
            Row {
                id: mediaBadge
                anchors.top: parent.top
                anchors.left: parent.left
                spacing: 6

                Rectangle {
                    visible: mediaCard.activeMedia && MediaService.isPlaying
                    width: 6
                    height: 6
                    radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.accentHi
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: mediaCard.activeMedia
                        ? (MediaService.isPlaying ? "Now playing" : "Paused")
                        : "Media"
                    color: mediaCard.activeMedia ? Theme.accentHi : Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: true
                }
            }

            // Centered track title + artist + large pill controls
            Column {
                visible: mediaCard.activeMedia
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -4
                width: parent.width
                spacing: 10

                Column {
                    width: parent.width
                    spacing: 2

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: MediaService.title || "Unknown Track"
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: MediaService.artist || MediaService.identity || ""
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    LockMediaBtn {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "\udb81\udcae"
                        btnWidth: 30
                        btnHeight: 30
                        onClicked: MediaService.previous()
                    }
                    LockMediaBtn {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: MediaService.isPlaying ? "\udb80\udfe4" : "\udb81\udc0a"
                        accent: true
                        btnWidth: 48
                        btnHeight: 32
                        glyphSize: 14
                        onClicked: MediaService.playPause()
                    }
                    LockMediaBtn {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "\udb81\udcad"
                        btnWidth: 30
                        btnHeight: 30
                        onClicked: MediaService.next()
                    }
                }
            }

            // Idle state
            Text {
                anchors.centerIn: parent
                visible: !mediaCard.activeMedia
                text: Config.lockShowMedia ? "No active player" : "Media hidden"
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 11
            }

            // Thin progress bar + timestamps along bottom edge
            Column {
                visible: mediaCard.activeMedia
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 4

                Item {
                    width: parent.width
                    height: 12
                    Text {
                        anchors.left: parent.left
                        text: MediaService.formatTime(MediaService.position)
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                    }
                    Text {
                        anchors.right: parent.right
                        text: MediaService.length > 0 ? MediaService.formatTime(MediaService.length) : "--:--"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 3
                    radius: 1.5
                    color: Qt.rgba(1, 1, 1, 0.14)

                    Rectangle {
                        readonly property real frac: MediaService.length > 0
                            ? Math.max(0, Math.min(1, MediaService.position / MediaService.length))
                            : 0
                        width: parent.width * frac
                        height: parent.height
                        radius: 1.5
                        color: Theme.accentHi
                    }
                }
            }
        }
    }

    component LockWeatherCard: Rectangle {
        property bool bordered: true
        property int cardRadius: 12

        radius: cardRadius
        color: bordered ? Qt.rgba(22 / 255, 22 / 255, 28 / 255, 0.78) : "transparent"
        border.color: Theme.borderSubtle
        border.width: bordered ? 1 : 0

        Item {
            anchors.fill: parent
            anchors.margins: 14

            Item {
                id: wHdr
                width: parent.width
                height: 16

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Weather"
                    color: Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.56
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: WeatherService.location || "Auto"
                    color: Theme.accentHi
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 8
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 8

                Row {
                    spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WeatherService.icon
                        color: Theme.accentHi
                        font.family: Theme.fontMono
                        font.pixelSize: 28
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WeatherService.ready ? WeatherService.tempDisplay : "--°"
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 26
                        font.bold: true
                    }
                }

                Column {
                    width: parent.width
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: WeatherService.ready ? (WeatherService.condition || "Clear") : "Offline"
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: WeatherService.ready
                            ? ("Feels like " + WeatherService.feelsLikeDisplay + " · Humidity " + WeatherService.humidity + "%")
                            : "Weather unavailable"
                        color: Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                    }
                }
            }
        }
    }

    component LockTimeLeftCard: Rectangle {
        id: timeLeftCard
        property bool bordered: true
        property int cardRadius: 12

        radius: cardRadius
        color: bordered ? Qt.rgba(22 / 255, 22 / 255, 28 / 255, 0.78) : "transparent"
        border.color: Theme.borderSubtle
        border.width: bordered ? 1 : 0

        readonly property date now: SystemInfoService.now
        readonly property int dayMins: now.getHours() * 60 + now.getMinutes()
        readonly property real dayFrac: dayMins / 1440.0
        readonly property int dayRemMins: Math.max(0, 1440 - dayMins)

        readonly property var bdayInfo: {
            const raw = (Config.widgetBirthday || "").trim()
            const m = /^(\d{1,2})[-/](\d{1,2})$/.exec(raw)
            if (!m) return { valid: false, days: 0, frac: 0 }
            const bm = parseInt(m[1], 10)
            const bd = parseInt(m[2], 10)
            if (bm < 1 || bm > 12 || bd < 1 || bd > 31) return { valid: false, days: 0, frac: 0 }
            const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
            let nextB = new Date(now.getFullYear(), bm - 1, bd)
            if (nextB < today) nextB = new Date(now.getFullYear() + 1, bm - 1, bd)
            const diffDays = Math.round((nextB - today) / 86400000)
            const frac = Math.max(0, Math.min(1, (365 - diffDays) / 365.0))
            return { valid: true, days: diffDays, frac: frac }
        }

        Item {
            anchors.fill: parent
            anchors.margins: 14

            Text {
                id: tlHdr
                anchors.top: parent.top
                anchors.left: parent.left
                text: "Time Left"
                color: Theme.fgMuted
                font.family: Theme.fontMono
                font.pixelSize: 11
                font.bold: true
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 8
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 12

                LockRingRow {
                    frac: timeLeftCard.dayFrac
                    ringLabel: Math.round(timeLeftCard.dayFrac * 100) + "%"
                    title: "End of Day"
                    value: Math.floor(timeLeftCard.dayRemMins / 60) + "h "
                        + String(timeLeftCard.dayRemMins % 60).padStart(2, "0") + "m left"
                }

                LockRingRow {
                    frac: timeLeftCard.bdayInfo.valid ? timeLeftCard.bdayInfo.frac : 0.0
                    ringLabel: timeLeftCard.bdayInfo.valid ? (timeLeftCard.bdayInfo.days + "d") : "—"
                    title: "Birthday"
                    value: timeLeftCard.bdayInfo.valid
                        ? (timeLeftCard.bdayInfo.days === 0 ? "Today!" : (timeLeftCard.bdayInfo.days + " days"))
                        : "Not set"
                }
            }
        }
    }

    component LockNotificationsCard: Rectangle {
        id: notifCard
        property bool bordered: true
        property int cardRadius: 12
        readonly property int shownCount: Config.lockShowNotifications ? NotificationService.count : 0

        radius: cardRadius
        color: bordered ? Qt.rgba(22 / 255, 22 / 255, 28 / 255, 0.78) : "transparent"
        border.color: Theme.borderSubtle
        border.width: bordered ? 1 : 0

        Item {
            anchors.fill: parent
            anchors.margins: 14

            Item {
                id: notifHdr
                width: parent.width
                height: 20

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Notifications"
                    color: Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                    font.bold: true
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: notifBadgeTxt.implicitWidth + 14
                    height: 18
                    radius: 9
                    color: notifCard.shownCount > 0 ? Theme.accentBg : Theme.surfaceAlt
                    border.color: notifCard.shownCount > 0 ? Theme.accentSoft : Theme.borderSubtle
                    border.width: 1

                    Text {
                        id: notifBadgeTxt
                        anchors.centerIn: parent
                        text: !Config.lockShowNotifications
                            ? "Hidden"
                            : (notifCard.shownCount > 0 ? (notifCard.shownCount + " new") : "Clear")
                        color: notifCard.shownCount > 0 ? Theme.accentHi : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                        font.bold: true
                    }
                }
            }

            // Empty / Hidden state
            Column {
                visible: notifCard.shownCount === 0
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "\udb80\udc9a"
                    color: Theme.fgDim
                    font.family: Theme.fontMono
                    font.pixelSize: 22
                    opacity: 0.75
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Config.lockShowNotifications ? "All caught up" : "Notifications hidden"
                    color: Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 11
                }
            }

            // Grouped app summary rows (privacy-safe)
            Column {
                visible: notifCard.shownCount > 0
                anchors.top: notifHdr.bottom
                anchors.topMargin: 10
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 6

                Repeater {
                    model: NotificationService.groupedNotifications.slice(0, 4)
                    delegate: Item {
                        required property var modelData
                        width: parent.width
                        height: 17

                        Row {
                            anchors.left: parent.left
                            anchors.right: countBadge.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 7

                            Rectangle {
                                width: 5
                                height: 5
                                radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.accentHi
                            }

                            Text {
                                width: parent.width - 12
                                elide: Text.ElideRight
                                text: modelData.label || "system"
                                color: Theme.fg
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                            }
                        }

                        Text {
                            id: countBadge
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(modelData.count || 1)
                            color: Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                        }
                    }
                }
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                elide: Text.ElideRight
                text: "Content hidden while locked"
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 9
            }
        }
    }

    component LockMediaBtn: Rectangle {
        id: mBtn
        property string glyph: ""
        property bool accent: false
        property int btnWidth: 28
        property int btnHeight: 28
        property int glyphSize: 12
        signal clicked()

        width: btnWidth
        height: btnHeight
        radius: Math.round(btnHeight / 2)
        color: mMa.containsMouse
            ? (accent ? Theme.accent : Qt.rgba(1, 1, 1, 0.16))
            : (accent ? Theme.accentHi : Qt.rgba(1, 1, 1, 0.08))
        border.color: accent ? Theme.accentHi : (mMa.containsMouse ? Theme.border : "transparent")
        border.width: 1

        Text {
            anchors.centerIn: parent
            text: mBtn.glyph
            color: mBtn.accent ? "#09090d" : Theme.fg
            font.family: Theme.fontMono
            font.pixelSize: mBtn.glyphSize
        }

        MouseArea {
            id: mMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mBtn.clicked()
        }
    }

    component LockRingRow: Row {
        id: rRow
        property real   frac: 0.0
        property string ringLabel: ""
        property string title: ""
        property string value: ""

        width: parent ? parent.width : 180
        spacing: 12

        Canvas {
            id: ringCanvas
            width: 44
            height: 44
            anchors.verticalCenter: parent.verticalCenter
            onFracChanged: requestPaint()
            property real frac: rRow.frac

            Component.onCompleted: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const r = 17
                ctx.lineWidth = 3.2
                ctx.lineCap = "round"

                ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.12)
                ctx.beginPath()
                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                ctx.stroke()

                if (frac > 0.005) {
                    ctx.strokeStyle = Theme.accentHi
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, frac))
                    ctx.stroke()
                }
            }

            Text {
                anchors.centerIn: parent
                text: rRow.ringLabel
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 10
                font.bold: true
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                text: rRow.title
                color: Theme.fgDim
                font.family: Theme.fontMono
                font.pixelSize: 10
            }
            Text {
                text: rRow.value
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 12
                font.bold: true
            }
        }
    }

    component LockPowerBtn: Rectangle {
        id: pBtn
        property string glyph: ""
        property string tip: ""
        property bool   danger: false
        signal clicked()

        width: 36
        height: 36
        radius: 9
        color: pMa.containsMouse
            ? (danger ? Qt.rgba(0.88, 0.25, 0.30, 0.22) : Theme.surfaceAlt)
            : Qt.rgba(20 / 255, 20 / 255, 26 / 255, 0.82)
        border.color: pMa.containsMouse
            ? (danger ? Theme.urgent : Theme.accentHi)
            : Theme.borderSubtle
        border.width: 1

        // Hover tooltip pill
        Rectangle {
            visible: pBtn.tip.length > 0 && opacity > 0.01
            opacity: pMa.containsMouse ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 120 } }

            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: tipLabel.implicitWidth + 16
            height: 24
            radius: 6
            color: Qt.rgba(14 / 255, 14 / 255, 18 / 255, 0.94)
            border.color: pBtn.danger ? Theme.urgent : Theme.borderSubtle
            border.width: 1

            Text {
                id: tipLabel
                anchors.centerIn: parent
                text: pBtn.tip
                color: pBtn.danger ? Theme.urgent : Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: 10
            }
        }

        Text {
            anchors.centerIn: parent
            text: pBtn.glyph
            color: pMa.containsMouse ? (pBtn.danger ? Theme.urgent : Theme.accentHi) : Theme.fgMuted
            font.family: Theme.fontMono
            font.pixelSize: 15
        }

        MouseArea {
            id: pMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pBtn.clicked()
        }
    }
}
