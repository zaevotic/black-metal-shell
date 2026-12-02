pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int cpuPercent: 0
    property int cpuTemp: 0
    property int ramPercent: 0
    property real ramUsedGiB: 0.0
    property real ramTotalGiB: 0.0
    property int diskPercent: 0
    property real diskUsedGiB: 0.0
    property real diskTotalGiB: 0.0
    property int gpuPercent: 0
    property int gpuTemp: 0
    property string uptimeStr: ""

    // 60-second rolling history (30 samples at 2s interval) for Desktop System Graph
    property var cpuHistory: []
    property var ramHistory: []
    property var tempHistory: []

    property real _prevIdle: 0
    property real _prevTotal: 0

    function refresh() {
        if (!statsProc.running) statsProc.running = true
    }

    Process {
        id: statsProc
        command: [
            "sh", "-c",
            "cpu=$(head -n1 /proc/stat); " +
            "ct=0; for z in /sys/class/thermal/thermal_zone*; do t=$(cat \"$z/type\" 2>/dev/null); if [ \"$t\" = \"x86_pkg_temp\" ] || [ \"$t\" = \"TCPU\" ]; then ct=$(cat \"$z/temp\" 2>/dev/null); break; fi; done; " +
            "if [ \"$ct\" = \"0\" ]; then for h in /sys/class/hwmon/hwmon*; do n=$(cat \"$h/name\" 2>/dev/null); if [ \"$n\" = \"k10temp\" ] || [ \"$n\" = \"zenpower\" ] || [ \"$n\" = \"coretemp\" ]; then ct=$(cat \"$h/temp1_input\" 2>/dev/null); break; fi; done; fi; " +
            "mem=$(free -b | awk '/Mem:/ {printf \"%d,%.2f,%.2f\", ($3/$2)*100, $3/1073741824, $2/1073741824}'); " +
            "dsk=$(df -B1 / | awk 'NR==2 {printf \"%d,%.1f,%.1f\", ($3/$2)*100, $3/1073741824, $2/1073741824}'); " +
            "up=$(uptime -p | sed 's/^up //'); " +
            "gpu=$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1 | tr -d ' '); " +
            "if [ -z \"$gpu\" ]; then for c in /sys/class/drm/card*/device; do if [ -f \"$c/gpu_busy_percent\" ]; then gu=$(cat \"$c/gpu_busy_percent\" 2>/dev/null); gt=0; for hw in \"$c\"/hwmon/hwmon*; do if [ -f \"$hw/temp1_input\" ]; then gt=$(( $(cat \"$hw/temp1_input\" 2>/dev/null || echo 0) / 1000 )); break; fi; done; gpu=\"${gu:-0},${gt:-0}\"; break; fi; done; fi; " +
            "echo \"$cpu|$ct|$mem|$dsk|$up|$gpu\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split("|")
                // CPU delta from /proc/stat
                const cpuNums = (parts[0] || "").trim().split(/\s+/).slice(1).map(Number)
                if (cpuNums.length >= 4) {
                    const idle = cpuNums[3] + (cpuNums[4] || 0)
                    let total = 0
                    for (let i = 0; i < cpuNums.length; i++) total += (cpuNums[i] || 0)
                    if (root._prevTotal > 0 && total > root._prevTotal) {
                        const dt = total - root._prevTotal
                        const di = idle - root._prevIdle
                        root.cpuPercent = Math.max(0, Math.min(100, Math.round((1 - di / dt) * 100)))
                    }
                    root._prevIdle = idle
                    root._prevTotal = total
                }

                // CPU package temp (millidegrees -> C)
                const rawCt = parseInt(parts[1] || "0", 10) || 0
                if (rawCt > 0) root.cpuTemp = Math.round(rawCt / 1000)

                // Memory (pct, usedGiB, totalGiB)
                const m = (parts[2] || "").trim().split(",")
                if (m.length >= 3) {
                    root.ramPercent = parseInt(m[0], 10) || 0
                    root.ramUsedGiB = parseFloat(m[1]) || 0.0
                    root.ramTotalGiB = parseFloat(m[2]) || 0.0
                }

                // Root NVMe disk (pct, usedGiB, totalGiB)
                const dk = (parts[3] || "").trim().split(",")
                if (dk.length >= 3) {
                    root.diskPercent = parseInt(dk[0], 10) || 0
                    root.diskUsedGiB = parseFloat(dk[1]) || 0.0
                    root.diskTotalGiB = parseFloat(dk[2]) || 0.0
                }

                root.uptimeStr = (parts[4] || "").trim()

                const g = (parts[5] || "").trim().split(",")
                if (g.length >= 2) {
                    root.gpuPercent = parseInt(g[0], 10) || 0
                    root.gpuTemp = parseInt(g[1], 10) || 0
                }

                // Append to 30-point (60s) rolling history
                const pushSample = (arr, v) => {
                    const next = (arr || []).slice(-29)
                    next.push(v)
                    return next
                }
                root.cpuHistory = pushSample(root.cpuHistory, root.cpuPercent)
                root.ramHistory = pushSample(root.ramHistory, root.ramPercent)
                root.tempHistory = pushSample(root.tempHistory, root.cpuTemp > 0 ? root.cpuTemp : root.gpuTemp)
            }
        }
    }

    // Poll while Command Dock, Settings, or Desktop System Widget is active
    Timer {
        interval: 2000
        running: ShellState.dashboardOpen || ShellState.settingsOpen || (Config.widgetsEnabled && Config.widgetSystem)
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
