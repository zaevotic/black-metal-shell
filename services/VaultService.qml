pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool   found: false
    property string vaultName: "Obsidian Vault"
    property string vaultPath: ""
    property int    noteCount: 0
    property string latestTitle: "scanning..."
    property string latestAge: "--"
    property var    clusters: ["projects", "daily", "courses", "ideas"]
    property var    recentNotes: []

    function refresh() {
        if (!Config.widgetsEnabled || !Config.widgetVault) return
        if (scanProc.running) return
        scanProc.command = [
            "python3",
            Config.shellDir + "/scripts/scan-vault.py",
            Config.obsidianVaultPath || ""
        ]
        scanProc.running = true
    }

    function openNote(relPath) {
        if (!found || !vaultName) return
        let uri = "obsidian://open?vault=" + encodeURIComponent(vaultName)
        if (relPath && relPath.length > 0) {
            uri += "&file=" + encodeURIComponent(relPath)
        }
        Quickshell.execDetached(["xdg-open", uri])
    }

    Component.onCompleted: {
        if (Config.ready) refresh()
    }

    Connections {
        target: Config
        function onReadyChanged() { if (Config.ready) root.refresh() }
        function onWidgetsEnabledChanged() { root.refresh() }
        function onWidgetVaultChanged() { root.refresh() }
        function onObsidianVaultPathChanged() { root.refresh() }
    }

    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (text || "").trim()
                if (!raw) return
                try {
                    const d = JSON.parse(raw)
                    root.found = !!d.found
                    root.vaultName = d.name || "Obsidian Vault"
                    root.vaultPath = d.path || ""
                    root.noteCount = parseInt(d.noteCount || 0, 10) || 0
                    root.latestTitle = d.latestTitle || "no notes"
                    root.latestAge = d.latestAge || "--"
                    if (Array.isArray(d.clusters) && d.clusters.length > 0) {
                        root.clusters = d.clusters
                    }
                    root.recentNotes = Array.isArray(d.recentNotes) ? d.recentNotes : []
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 60000
        running: Config.widgetsEnabled && Config.widgetVault
        repeat: true
        onTriggered: root.refresh()
    }
}
