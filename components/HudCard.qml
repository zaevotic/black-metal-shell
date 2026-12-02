import QtQuick
import qs.services

Rectangle {
    id: card
    property bool showCorners: true
    property int cornerLen: 14
    property color cornerColor: Theme.accentHi
    property real surfaceOpacity: 0.95
    property bool showCrest: showCorners
    property int crestWidth: Math.min(72, Math.max(28, width * 0.14))

    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, surfaceOpacity)
    border.color: Theme.borderSubtle
    border.width: 1
    radius: Theme.radiusMd

    // Subtle matte obsidian vertical sheen (matches Left Rail & Top Notch)
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, card.radius - 1)
        z: 0
        gradient: Gradient {
            GradientStop { position: 0.0;  color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.05) }
            GradientStop { position: 0.28; color: "transparent" }
            GradientStop { position: 0.85; color: "transparent" }
            GradientStop { position: 1.0;  color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.03) }
        }
    }

    // Unified centered dusty-rose hairline top crest
    Rectangle {
        visible: card.showCrest
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: card.crestWidth
        height: 2
        radius: 1
        color: card.cornerColor
        opacity: 0.85
        z: 10
    }
}
