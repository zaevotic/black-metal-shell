pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Bluetooth

Singleton {
    id: root

    // Live clock
    property date now: new Date()
    readonly property string timeStr: Qt.formatTime(now, Config.clock24h ? "HH:mm" : "hh:mm AP")
    readonly property string timeFullStr: Qt.formatTime(now, Config.clock24h ? "HH:mm:ss" : "hh:mm:ss AP")
    readonly property string hourStr: Qt.formatTime(now, Config.clock24h ? "HH" : "hh")
    readonly property string minStr: Qt.formatTime(now, "mm")
    readonly property string ampmStr: Config.clock24h ? Qt.formatDate(now, "dd") : Qt.formatTime(now, "AP")
    readonly property string dateStr: Qt.formatDate(now, "ddd dd MMM").toUpperCase()
    readonly property string dateFullStr: Qt.formatDate(now, "dddd // dd MMM yyyy").toUpperCase()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // Battery (native UPower)
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isLaptopBattery
    readonly property int batteryPercent: battery ? Math.round((battery.percentage || 0) * 100) : 100
    readonly property bool batteryCharging: battery ? (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged) : false

    // System identity & hardware (for Profile, Command Dock & About Device)
    property string username: Quickshell.env("USER") || "user"
    property string hostname: "arch"
    property string osName: "Arch Linux"
    property string kernelVersion: ""
    property string cpuModel: ""
    property string gpuModel: ""
    property bool   hasFaceAvatar: false

    readonly property string cpuShort: {
        if (!cpuModel) return "CPU"
        const s = cpuModel
            .replace(/\(R\)|\(TM\)|\(tm\)/g, "")
            .replace(/\b(Intel|Core|AMD|Processor|CPU|with Radeon.*|@\s*[\d.]+\s*GHz)\b/gi, "")
            .replace(/\s+/g, " ")
            .trim()
        return (s || "CPU").slice(0, 14)
    }

    readonly property string gpuShort: {
        if (!gpuModel) return "GPU"
        const s = gpuModel
            .replace(/NVIDIA|GeForce|Laptop GPU|AMD|ATI|Corporation|\[|\]/gi, "")
            .replace(/\s+/g, " ")
            .trim()
        return (s || "GPU").slice(0, 14)
    }

    Process {
        id: sysMetaProc
        running: true
        command: [
            "sh", "-c",
            "h=$(hostname 2>/dev/null || uname -n); " +
            "k=$(uname -r 2>/dev/null); " +
            "os=$(awk -F= '/^PRETTY_NAME=/{gsub(/\"/,\"\",$2); print $2; exit}' /etc/os-release 2>/dev/null); " +
            "cpu=$(awk -F: '/model name/{gsub(/^ +| +$/,\"\",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null); " +
            "gpu=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n1); " +
            "if [ -z \"$gpu\" ] && command -v lspci >/dev/null 2>&1; then gpu=$(lspci 2>/dev/null | awk -F': ' '/VGA|3D/{print $2; exit}'); fi; " +
            "face=0; [ -f \"$HOME/.face\" ] && face=1; " +
            "printf '%s|%s|%s|%s|%s|%s\\n' \"$h\" \"$k\" \"$os\" \"$cpu\" \"$gpu\" \"$face\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.split("|")
                if (p[0]) root.hostname = p[0].trim()
                if (p[1]) root.kernelVersion = p[1].trim()
                if (p[2]) root.osName = p[2].trim()
                if (p[3]) root.cpuModel = p[3].trim()
                if (p[4]) root.gpuModel = p[4].trim()
                root.hasFaceAvatar = (p[5] || "").trim() === "1"
            }
        }
    }

    // Night Light (wlsunset) with animated dusk/dawn veil synchronization
    property bool nightLightEnabled: false
    property string _pendingNlAction: ""   // "on" | "off" | "temp"
    property int    _pendingNlTemp: 3800

    signal nightLightAnimating(string mode, int tempK)  // mode: "on" | "off" | "temp"

    function _launchNightLight(tempK) {
        const t = Math.max(2500, Math.min(6000, parseInt(tempK, 10) || 3800))
        Quickshell.execDetached(["sh", "-c", "pkill -x wlsunset 2>/dev/null; exec wlsunset -t " + t + " -T " + (t + 1)])
    }

    Timer {
        id: nlApplyTimer
        repeat: false
        onTriggered: {
            if (root._pendingNlAction === "off") {
                Quickshell.execDetached(["pkill", "-x", "wlsunset"])
            } else if (root._pendingNlAction === "on" || root._pendingNlAction === "temp") {
                root._launchNightLight(root._pendingNlTemp)
            }
            root._pendingNlAction = ""
        }
    }

    function toggleNightLight() {
        if (root.nightLightEnabled) {
            root.nightLightEnabled = false
            root._pendingNlAction = "off"
            root._pendingNlTemp = Config.nightLightTemp
            // Let the spread=1.0 warm veil paint one frame first so releasing wlsunset has zero blink
            root.nightLightAnimating("off", Config.nightLightTemp)
            nlApplyTimer.interval = 24
            nlApplyTimer.restart()
        } else {
            root.nightLightEnabled = true
            root._pendingNlAction = "on"
            root._pendingNlTemp = Config.nightLightTemp
            root.nightLightAnimating("on", Config.nightLightTemp)
            // Engage hardware gamma cleanly right as the slow spread finishes covering the screen
            nlApplyTimer.interval = 880
            nlApplyTimer.restart()
        }
    }

    function setNightLightTemp(tempK) {
        Config.nightLightTemp = tempK
        Config.save()
        if (root.nightLightEnabled) {
            root._pendingNlAction = "temp"
            root._pendingNlTemp = tempK
            root.nightLightAnimating("temp", tempK)
            nlApplyTimer.interval = 680
            nlApplyTimer.restart()
        }
    }

    Process {
        id: nightCheckProc
        running: true
        command: ["pgrep", "-x", "wlsunset"]
        onExited: code => { root.nightLightEnabled = (code === 0) }
    }

    // ==================== BLUETOOTH (native Quickshell.Bluetooth) ====================
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter ? !!btAdapter.enabled : false
    readonly property bool btDiscovering: btAdapter ? !!btAdapter.discovering : false
    readonly property var btDevices: {
        const raw = Bluetooth.devices ? Bluetooth.devices.values : []
        const list = []
        for (let i = 0; i < raw.length; i++) {
            const d = raw[i]
            if (!d || d.blocked) continue
            if (!d.paired && !d.connected && (!d.name || d.name === d.address)) continue
            list.push(d)
        }
        list.sort((a, b) => {
            if (!!a.connected !== !!b.connected) return a.connected ? -1 : 1
            if (!!a.paired !== !!b.paired) return a.paired ? -1 : 1
            return (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase())
        })
        return list
    }

    function toggleBluetooth() {
        if (!btAdapter) return
        if (!btAdapter.enabled) {
            btUnblockProc.running = true
        } else {
            btAdapter.discovering = false
            btAdapter.enabled = false
        }
    }

    function toggleBtScan() {
        if (!btAdapter) return
        if (!btAdapter.enabled) {
            btScanAfterEnable = true
            btUnblockProc.running = true
            return
        }
        btAdapter.discovering = !btAdapter.discovering
    }

    function stopBtScan() {
        if (btAdapter && btAdapter.discovering) btAdapter.discovering = false
    }

    function btConnect(dev) {
        if (!dev) return
        if (dev.connected) {
            dev.disconnect()
            return
        }
        try { dev.trusted = true } catch (e) {}
        if (!dev.paired) {
            try { dev.pair() } catch (e) {}
        }
        try { dev.connect() } catch (e) {}
    }

    function btDisconnect(dev) {
        if (dev) { try { dev.disconnect() } catch (e) {} }
    }

    function btForget(dev) {
        if (dev) { try { dev.forget() } catch (e) {} }
    }

    function btDeviceIcon(dev) {
        const ic = (dev && dev.icon ? dev.icon : "").toLowerCase()
        if (ic.includes("head") || ic.includes("audio") || ic.includes("ear")) return "\udb80\udecb"
        if (ic.includes("mouse")) return "\udb80\udf7d"
        if (ic.includes("keyboard")) return "\udb80\udf0c"
        if (ic.includes("phone")) return "\udb80\udd1c"
        return "\udb80\udcaf"
    }

    property bool btScanAfterEnable: false

    Process {
        id: btUnblockProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: btEnableDelay.restart()
    }

    Timer {
        id: btEnableDelay
        interval: 250
        repeat: false
        onTriggered: {
            if (root.btAdapter) {
                root.btAdapter.enabled = true
                if (root.btScanAfterEnable) {
                    root.btScanAfterEnable = false
                    root.btAdapter.discovering = true
                }
            }
        }
    }

    // ==================== NETWORK & WI-FI MANAGER (nmcli) ====================
    property bool wifiEnabled: true
    property bool netConnected: false
    property string netType: ""          // "wifi" | "ethernet" | ""
    property string netName: "offline"
    property int wifiSignal: 0

    property var wifiNetworks: []        // [{ ssid, signal, security, secured, inUse, saved }]
    property bool wifiScanning: false
    property string wifiBusySsid: ""
    property string wifiStatusMsg: ""
    property string wifiNeedPasswordSsid: ""

    function refreshNetwork() {
        if (!netProc.running) netProc.running = true
    }

    function toggleWifi() {
        const next = root.wifiEnabled ? "off" : "on"
        root.wifiEnabled = !root.wifiEnabled
        if (!root.wifiEnabled) {
            root.wifiNetworks = []
            root.wifiNeedPasswordSsid = ""
        }
        Quickshell.execDetached(["nmcli", "radio", "wifi", next])
        netRefreshDelay.restart()
    }

    function scanWifi(forceRescan) {
        if (!root.wifiEnabled) {
            root.wifiNetworks = []
            return
        }
        if (wifiScanProc.running) return
        root.wifiScanning = true
        root.wifiStatusMsg = ""
        const rescanArg = forceRescan ? "--rescan yes" : "--rescan auto"
        wifiScanProc.command = [
            "sh", "-c",
            "saved=$(nmcli -t -f NAME,TYPE connection show 2>/dev/null | grep ':802-11-wireless$' | sed 's/:802-11-wireless$//'); " +
            "printf '__SAVED__\\n%s\\n__LIST__\\n' \"$saved\"; " +
            "nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list " + rescanArg + " 2>/dev/null"
        ]
        wifiScanProc.running = true
    }

    function connectWifi(ssid, password, isSaved, isSecured) {
        if (!ssid || wifiActionProc.running) return
        if (isSecured && !isSaved && (!password || password.length === 0)) {
            root.wifiNeedPasswordSsid = ssid
            root.wifiStatusMsg = ""
            return
        }
        root.wifiBusySsid = ssid
        root.wifiStatusMsg = "Connecting to " + ssid + "..."
        if (password && password.length > 0) {
            wifiActionProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", password]
        } else if (isSaved) {
            wifiActionProc.command = ["nmcli", "connection", "up", ssid]
        } else {
            wifiActionProc.command = ["nmcli", "dev", "wifi", "connect", ssid]
        }
        wifiActionProc.running = true
    }

    function disconnectWifi(ssid) {
        if (!ssid || wifiActionProc.running) return
        root.wifiBusySsid = ssid
        root.wifiStatusMsg = "Disconnecting..."
        wifiActionProc.command = ["nmcli", "connection", "down", ssid]
        wifiActionProc.running = true
    }

    function wifiSignalIcon(sig) {
        if (sig >= 70) return "\udb82\udd28"
        if (sig >= 40) return "\udb82\udd25"
        return "\udb82\udd22"
    }

    Timer {
        id: netRefreshDelay
        interval: 900
        repeat: false
        onTriggered: {
            root.refreshNetwork()
            if (root.wifiEnabled) root.scanWifi(false)
        }
    }

    Process {
        id: wifiScanProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = (text || "").split("\n")
                const savedSet = {}
                let section = ""
                const bySsid = {}
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i]
                    if (line === "__SAVED__") { section = "saved"; continue }
                    if (line === "__LIST__") { section = "list"; continue }
                    if (!line) continue
                    if (section === "saved") {
                        savedSet[line.trim()] = true
                    } else if (section === "list") {
                        // Format: IN-USE:SIGNAL:SECURITY:SSID (SSID may contain escaped colons)
                        const parts = line.split(":")
                        if (parts.length < 4) continue
                        const inUse = parts[0].trim() === "*"
                        const sig = parseInt(parts[1], 10) || 0
                        const sec = parts[2].trim()
                        const ssid = parts.slice(3).join(":").replace(/\\:/g, ":").trim()
                        if (!ssid) continue
                        const existing = bySsid[ssid]
                        if (!existing || inUse || (!existing.inUse && sig > existing.signal)) {
                            bySsid[ssid] = {
                                ssid: ssid,
                                signal: sig,
                                security: sec,
                                secured: sec.length > 0 && sec !== "--",
                                inUse: inUse,
                                saved: !!savedSet[ssid]
                            }
                        }
                    }
                }
                const arr = Object.keys(bySsid).map(k => bySsid[k])
                arr.sort((a, b) => {
                    if (a.inUse !== b.inUse) return a.inUse ? -1 : 1
                    if (a.saved !== b.saved) return a.saved ? -1 : 1
                    return b.signal - a.signal
                })
                root.wifiNetworks = arr
                root.wifiScanning = false
            }
        }
        onExited: root.wifiScanning = false
    }

    Process {
        id: wifiActionProc
        stderr: StdioCollector {
            onStreamFinished: {
                const err = (text || "").trim()
                if (err.length > 0) root.wifiStatusMsg = err.split("\n")[0]
            }
        }
        onExited: code => {
            const triedSsid = root.wifiBusySsid
            root.wifiBusySsid = ""
            if (code === 0) {
                root.wifiNeedPasswordSsid = ""
                root.wifiStatusMsg = ""
            } else if (!root.wifiStatusMsg) {
                root.wifiStatusMsg = "Failed to connect to " + triedSsid
            }
            root.refreshNetwork()
            root.scanWifi(false)
        }
    }

    Process {
        id: netProc
        command: ["sh", "-c", "r=$(nmcli -t -f WIFI g 2>/dev/null); a=$(nmcli -t -f TYPE,STATE,CONNECTION d 2>/dev/null | grep ':connected:' | head -n1); s=$(nmcli -t -f IN-USE,SIGNAL dev wifi 2>/dev/null | grep '^\\*:' | head -n1 | cut -d: -f2); echo \"$r|$a|$s\""]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split("|")
                root.wifiEnabled = (parts[0] || "").trim() === "enabled"
                const act = (parts[1] || "").trim()
                if (act.length > 0) {
                    const f = act.split(":")
                    root.netType = f[0] || ""
                    root.netConnected = true
                    root.netName = f.slice(2).join(":") || f[0] || "connected"
                } else {
                    root.netType = ""
                    root.netConnected = false
                    root.netName = root.wifiEnabled ? "disconnected" : "disabled"
                }
                root.wifiSignal = parseInt(parts[2] || "0", 10) || 0
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshNetwork()
    }
}
