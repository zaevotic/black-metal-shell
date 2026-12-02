pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property real level: 0.7            // 0.0 .. 1.0
    readonly property int percent: Math.round(level * 100)
    property bool available: false

    Component.onCompleted: refresh()

    function refresh() {
        if (!readProc.running) readProc.running = true
    }

    function setPercent(pct) {
        const clamped = Math.max(2, Math.min(100, Math.round(pct)))
        root.level = clamped / 100.0
        Quickshell.execDetached(["brightnessctl", "set", clamped + "%"])
        ShellState.showOsd("brightness", root.level, false)
    }

    function step(deltaPct) {
        setPercent(root.percent + deltaPct)
    }

    Process {
        id: readProc
        command: ["sh", "-c", "cur=$(brightnessctl g 2>/dev/null) && max=$(brightnessctl m 2>/dev/null) && [ -n \"$max\" ] && [ \"$max\" -gt 0 ] && echo \"$cur $max\""]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(/\s+/)
                if (parts.length === 2) {
                    const cur = parseFloat(parts[0])
                    const max = parseFloat(parts[1])
                    if (max > 0) {
                        const next = cur / max
                        const changed = root.available && Math.abs(next - root.level) > 0.008
                        root.available = true
                        root.level = next
                        if (changed) ShellState.showOsd("brightness", root.level, false)
                    }
                }
            }
        }
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        onTriggered: root.refresh()
    }
}
