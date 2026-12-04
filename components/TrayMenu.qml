import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services

PanelWindow {
    id: trayMenuWin

    property bool open: false
    property var menuHandle: null
    property var activeSubmenu: null
    property real anchorX: 60
    property real anchorY: 400
    property real anchorHeight: 40
    property real subAnchorY: 400

    property real animP: open ? 1.0 : 0.0
    Behavior on animP { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: open || animP > 0.01

    WlrLayershell.namespace: "black-metal-traymenu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    function openMenu(handle, px, py, avoidH) {
        if (!handle) return
        menuHandle = handle
        activeSubmenu = null
        anchorX = px
        anchorY = py
        anchorHeight = avoidH || 40
        open = true
        keyTrap.forceActiveFocus()
    }

    function closeMenu() {
        open = false
        activeSubmenu = null
        menuHandle = null
    }

    Item {
        id: keyTrap
        anchors.fill: parent
        focus: trayMenuWin.open
        Keys.onEscapePressed: trayMenuWin.closeMenu()
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: trayMenuWin.closeMenu()
    }

    QsMenuOpener {
        id: rootOpener
        menu: trayMenuWin.open ? trayMenuWin.menuHandle : null
    }

    QsMenuOpener {
        id: subOpener
        menu: trayMenuWin.open ? trayMenuWin.activeSubmenu : null
    }

    Component {
        id: entryDelegate

        Item {
            id: entry
            required property var modelData
            readonly property bool isSep: !!(modelData && modelData.isSeparator)
            readonly property bool isEnabled: !!(modelData && modelData.enabled)
            readonly property bool hasKids: !!(modelData && modelData.hasChildren)
            readonly property bool isSubItem: parent === subCol
            readonly property bool isSubActive: hasKids && trayMenuWin.activeSubmenu === modelData
            readonly property bool isHovered: !isSep && isEnabled && (itemMa.containsMouse || isSubActive)

            Layout.fillWidth: true
            implicitHeight: isSep ? 9 : 28
            implicitWidth: isSep ? 40 : (rowInner.implicitWidth + 20)

            // Separator
            Rectangle {
                visible: entry.isSep
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                height: 1
                color: Theme.borderSubtle
                opacity: 0.7
            }

            // Menu entry
            Rectangle {
                visible: !entry.isSep
                anchors.fill: parent
                radius: Theme.radiusSm
                color: entry.isSubActive
                       ? Theme.accentBg
                       : (entry.isHovered ? Theme.surfaceHover : "transparent")
                border.width: entry.isHovered ? 1 : 0
                border.color: entry.isHovered ? Theme.accentSoft : "transparent"

                Behavior on color { ColorAnimation { duration: 90 } }

                RowLayout {
                    id: rowInner
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    // Fixed 18px indicator / icon slot for clean label alignment
                    Item {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        Layout.alignment: Qt.AlignVCenter

                        readonly property int btnType: entry.modelData ? entry.modelData.buttonType : QsMenuButtonType.None
                        readonly property bool isChecked: entry.modelData ? (entry.modelData.checkState === Qt.Checked) : false
                        readonly property string iconSrc: (entry.modelData && entry.modelData.icon) ? entry.modelData.icon : ""

                        // CheckBox indicator
                        Rectangle {
                            visible: parent.btnType === QsMenuButtonType.CheckBox
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            radius: 4
                            color: parent.isChecked ? Theme.accent : "transparent"
                            border.width: 1
                            border.color: parent.isChecked ? Theme.accentHi : Theme.border

                            Text {
                                visible: parent.parent.isChecked
                                anchors.centerIn: parent
                                text: "✓"
                                color: Theme.bg
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        // RadioButton indicator
                        Rectangle {
                            visible: parent.btnType === QsMenuButtonType.RadioButton
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            radius: 7
                            color: "transparent"
                            border.width: 1
                            border.color: parent.isChecked ? Theme.accentHi : Theme.border

                            Rectangle {
                                visible: parent.parent.isChecked
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: 3
                                color: Theme.accentHi
                            }
                        }

                        // Entry icon (when not a check/radio item)
                        Image {
                            visible: parent.btnType === QsMenuButtonType.None && parent.iconSrc !== ""
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            source: parent.iconSrc
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: entry.isEnabled ? 1.0 : 0.45
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: entry.modelData ? (entry.modelData.text || "") : ""
                        color: entry.isEnabled ? Theme.fg : Theme.fgDim
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: entry.hasKids
                        Layout.alignment: Qt.AlignVCenter
                        text: "▸"
                        color: entry.isEnabled ? Theme.accentHi : Theme.fgDim
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    id: itemMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: entry.isEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onEntered: {
                        if (entry.isSep) return
                        if (entry.isEnabled && entry.hasKids) {
                            if (!entry.isSubItem) {
                                trayMenuWin.activeSubmenu = entry.modelData
                                trayMenuWin.subAnchorY = mainCard.y + entry.mapToItem(mainCard, 0, 0).y
                            }
                        } else if (!entry.isSubItem) {
                            trayMenuWin.activeSubmenu = null
                        }
                    }
                    onClicked: {
                        if (entry.isSep || !entry.isEnabled) return
                        if (entry.hasKids) {
                            trayMenuWin.activeSubmenu = entry.modelData
                            if (!entry.isSubItem) {
                                trayMenuWin.subAnchorY = mainCard.y + entry.mapToItem(mainCard, 0, 0).y
                            }
                        } else {
                            entry.modelData.triggered()
                            trayMenuWin.closeMenu()
                        }
                    }
                }
            }
        }
    }

    // Main Menu Card
    HudCard {
        id: mainCard
        radius: Theme.radiusMd
        showCorners: false
        surfaceOpacity: 0.96
        clip: true
        opacity: trayMenuWin.animP
        scale: 0.96 + 0.04 * trayMenuWin.animP

        width: Math.max(220, Math.min(340, mainCol.implicitWidth + 12))
        height: Math.max(36, Math.min(trayMenuWin.height - 24, mainCol.implicitHeight + 12))
        x: Math.max(12, Math.min(trayMenuWin.width - width - 12, trayMenuWin.anchorX))
        y: (trayMenuWin.anchorY + trayMenuWin.anchorHeight + 8 + height <= trayMenuWin.height - 12)
           ? (trayMenuWin.anchorY + trayMenuWin.anchorHeight + 8)
           : Math.max(12, trayMenuWin.anchorY - height - 8)

        Flickable {
            id: mainFlick
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            contentWidth: width
            contentHeight: mainCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: mainCol
                width: mainFlick.width
                spacing: 2

                Repeater {
                    model: rootOpener.children
                    delegate: entryDelegate
                }
            }
        }
    }

    // Submenu Card
    HudCard {
        id: subCard
        readonly property bool hasItems: !!(subOpener.children && subOpener.children.values && subOpener.children.values.length > 0)
        visible: trayMenuWin.open && trayMenuWin.activeSubmenu !== null && hasItems
        radius: Theme.radiusMd
        showCorners: false
        surfaceOpacity: 0.96
        clip: true
        opacity: trayMenuWin.animP
        scale: 0.96 + 0.04 * trayMenuWin.animP

        width: Math.max(200, Math.min(340, subCol.implicitWidth + 12))
        height: Math.max(36, Math.min(trayMenuWin.height - 24, subCol.implicitHeight + 12))
        x: (mainCard.x + mainCard.width + 6 + width <= trayMenuWin.width - 12)
           ? (mainCard.x + mainCard.width + 6)
           : Math.max(12, mainCard.x - width - 6)
        y: Math.max(12, Math.min(trayMenuWin.height - height - 12, trayMenuWin.subAnchorY - 6))

        Flickable {
            id: subFlick
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            contentWidth: width
            contentHeight: subCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: subCol
                width: subFlick.width
                spacing: 2

                Repeater {
                    model: subOpener.children
                    delegate: entryDelegate
                }
            }
        }
    }
}
