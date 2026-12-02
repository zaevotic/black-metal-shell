pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property int bandCount: 14
    property var bars: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property bool active: false

    Process {
        id: specProc
        running: Config.showVisualizer
        command: ["python3", "-u", Config.shellDir + "/scripts/audio-spectrum.py"]
        stdout: SplitParser {
            onRead: line => {
                if (!line) return
                const parts = line.split(",")
                if (parts.length !== root.bandCount) return
                const vals = []
                let any = false
                for (let i = 0; i < parts.length; i++) {
                    const v = parseFloat(parts[i]) || 0.0
                    vals.push(v)
                    if (v > 0.02) any = true
                }
                root.bars = vals
                root.active = any
            }
        }
        onExited: {
            root.active = false
            root.bars = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
            if (Config.showVisualizer) restartTimer.start()
        }
    }

    Timer {
        id: restartTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (Config.showVisualizer && !specProc.running) specProc.running = true
        }
    }
}
