import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.components

PanelWindow {
    id: toastWin

    required property var modelData
    screen: modelData

    anchors {
        top: true
        right: true
    }

    implicitWidth: 380
    implicitHeight: Math.min(480, toastCol.implicitHeight + 56)
    color: "transparent"
    visible: NotificationService.popups.length > 0

    WlrLayershell.namespace: "black-metal-toasts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    mask: Region {
        x: toastCol.x
        y: toastCol.y
        width: toastCol.width
        height: toastCol.height
    }

    // Top-right HUD Notification Stack (clear of both left rail and top-center notch)
    Column {
        id: toastCol
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Config.showMediaInBar ? 36 : Config.barMargin
        anchors.rightMargin: Config.barMargin
        width: 364
        spacing: 8

        Repeater {
            model: NotificationService.popups
            delegate: Rectangle {
                id: toastCard
                required property var modelData
                readonly property bool isCritical: modelData.urgency === 2

                width: toastCol.width
                height: tRow.implicitHeight + 22
                radius: Theme.radiusMd
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96)
                border.color: isCritical ? Theme.urgent : (tMa.containsMouse ? Theme.accentSoft : Theme.border)
                border.width: 1
                clip: true

                x: 24
                opacity: 0.0

                Component.onCompleted: {
                    enterAnim.start()
                    lifeAnim.start()
                }

                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: toastCard; property: "x"; from: 24; to: 0; duration: 180; easing.type: Easing.OutCubic }
                    NumberAnimation { target: toastCard; property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
                }

                // Left urgency accent strip
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 3
                    color: toastCard.isCritical ? Theme.urgent : (toastCard.modelData.urgency === 0 ? Theme.border : Theme.accentHi)
                }

                // Animated auto-dismiss countdown hairline along bottom edge
                Rectangle {
                    id: lifeBar
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 2
                    width: parent.width
                    color: toastCard.isCritical ? Theme.urgent : Theme.accentHi
                    opacity: 0.75

                    NumberAnimation {
                        id: lifeAnim
                        target: lifeBar
                        property: "width"
                        from: toastCard.width
                        to: 0
                        duration: 5500
                    }
                }

                MouseArea {
                    id: tMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) NotificationService.removeNotification(toastCard.modelData.id)
                        else NotificationService.dismissPopup(toastCard.modelData.id)
                    }
                }

                RowLayout {
                    id: tRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 13
                    anchors.rightMargin: 11
                    anchors.topMargin: 10
                    spacing: 11

                    // Recessed obsidian app-icon squircle
                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 8
                        color: Theme.surfaceAlt
                        border.color: toastCard.isCritical ? Theme.urgent : Theme.borderSubtle
                        border.width: 1
                        clip: true

                        Image {
                            id: tIcon
                            anchors.centerIn: parent
                            width: toastCard.modelData.image ? 34 : 20
                            height: toastCard.modelData.image ? 34 : 20
                            source: {
                                if (toastCard.modelData.image) return toastCard.modelData.image
                                if (toastCard.modelData.appIcon) return Quickshell.iconPath(toastCard.modelData.appIcon, true)
                                return ""
                            }
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: tIcon.status !== Image.Ready
                            text: "\udb80\udc9a"
                            color: toastCard.isCritical ? Theme.urgent : Theme.accentHi
                            font.family: Theme.fontMono
                            font.pixelSize: 15
                        }
                    }

                    // Content
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: (toastCard.modelData.appName || "SYSTEM").toUpperCase()
                                color: toastCard.isCritical ? Theme.urgent : Theme.accentHi
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: 0.7
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: toastCard.modelData.timeStr
                                color: Theme.fgDim
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                            }

                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: 4
                                color: txMa.containsMouse ? Theme.accentBg : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: "\udb80\udd56"
                                    color: txMa.containsMouse ? Theme.accentHi : Theme.fgDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    id: txMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NotificationService.dismissPopup(toastCard.modelData.id)
                                }
                            }
                        }

                        Text {
                            visible: (toastCard.modelData.summary || "").length > 0
                            Layout.fillWidth: true
                            text: toastCard.modelData.summary
                            color: Theme.fg
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            font.bold: true
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: (toastCard.modelData.body || "").length > 0
                            Layout.fillWidth: true
                            text: toastCard.modelData.body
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
