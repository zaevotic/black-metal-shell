import QtQuick
import qs.services

Item {
    id: slider

    property real value: 0.5          // 0.0 .. 1.0
    property bool muted: false
    signal moved(real newValue)

    implicitWidth: 180
    implicitHeight: 18

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Theme.surfaceAlt
        border.color: Theme.border
        border.width: 1

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.margins: 1
            radius: 2
            width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(1, slider.value)))
            color: slider.muted ? Theme.fgDim : Theme.accentHi
            Behavior on width { NumberAnimation { duration: 60 } }
        }
    }

    Rectangle {
        width: 12
        height: 12
        radius: 6
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(parent.width - width, (parent.width - width) * Math.max(0, Math.min(1, slider.value))))
        color: slider.muted ? Theme.fgDim : Theme.fg
        border.color: slider.muted ? Theme.border : Theme.accentHi
        border.width: 2
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function updateFromX(mx) {
            const v = Math.max(0, Math.min(1, mx / width))
            slider.moved(v)
        }
        onPressed: mouse => updateFromX(mouse.x)
        onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x) }
        onWheel: wheel => {
            const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05
            slider.moved(Math.max(0, Math.min(1, slider.value + delta)))
        }
    }
}
