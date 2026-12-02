import QtQuick
import qs.services

Rectangle {
    id: pill

    property string text: ""
    property string prefix: ""
    property bool active: false
    property bool accentStyle: false
    property int pixelSize: 12
    property int padX: 10
    property int padY: 4

    signal clicked(var mouse)
    signal wheelDelta(int angleY)

    implicitWidth: row.implicitWidth + padX * 2
    implicitHeight: Math.max(24, row.implicitHeight + padY * 2)
    radius: Theme.radiusSm

    color: {
        if (active || accentStyle) return ma.containsMouse ? Theme.accent : Theme.accentBg
        return ma.containsMouse ? Theme.surfaceHover : Theme.surfaceAlt
    }
    border.color: {
        if (active || accentStyle) return ma.containsMouse ? Theme.accentHi : Theme.accentSoft
        return ma.containsMouse ? Theme.border : Theme.borderSubtle
    }
    border.width: 1
    scale: ma.pressed ? 0.94 : (ma.containsMouse ? 1.04 : 1.0)

    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: pill.prefix.length > 0
            text: pill.prefix
            color: (pill.active || pill.accentStyle) ? Theme.accentHi : Theme.accent
            font.family: Theme.fontMono
            font.pixelSize: pill.pixelSize
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: pill.text.length > 0
            text: pill.text
            color: (pill.active || pill.accentStyle) ? Theme.fg : (ma.containsMouse ? Theme.fg : Theme.fgMuted)
            font.family: Theme.fontMono
            font.pixelSize: pill.pixelSize
            font.bold: pill.active
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => pill.clicked(mouse)
        onWheel: wheel => pill.wheelDelta(wheel.angleDelta.y)
    }
}
