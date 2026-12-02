import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Renders on WlrLayer.Top: sits ABOVE all desktop/app windows and STRICTLY BELOW
// every Quickshell surface (Left Rail, Top Notch, Command Dock, Launcher, ControlCenter,
// Wallpaper Studio, Settings, Power Menu, OSD, Toasts), which all live on WlrLayer.Overlay.
PanelWindow {
    id: scrimWin

    required property var modelData
    screen: modelData

    readonly property bool active: ShellState.anyPopupOpen
    property real dimP: active ? 1.0 : 0.0
    Behavior on dimP { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: active || dimP > 0.01

    WlrLayershell.namespace: "black-metal-backdrop"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    // Purely visual dimmer; outside-click dismissal is handled by each active Overlay popup
    mask: Region {}

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.02, 0.03, 0.56 * scrimWin.dimP)
    }
}
