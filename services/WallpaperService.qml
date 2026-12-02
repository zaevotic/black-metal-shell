pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var wallpapers: []          // [{ path, name, folder, isGif }]
    property var folders: []             // sorted unique folder names
    property bool scanning: false

    Component.onCompleted: {
        refresh()
        queryCurrent()
    }

    function refresh() {
        const dir = Config.expandPath(Config.wallpaperDir)
        if (!dir) return
        root.scanning = true
        root._buffer = []
        scanProc.command = [
            "sh", "-c",
            "find -L \"$1\" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' \\) 2>/dev/null | sort",
            "sh", dir
        ]
        scanProc.running = true
    }

    function queryCurrent() {
        if (!queryProc.running) queryProc.running = true
    }

    function applyWallpaper(path, forceMatugen) {
        if (!path) return
        Config.currentWallpaper = path
        Config.save()
        const tr = Config.wallpaperTransition || "grow"
        const dur = String(Config.wallpaperDuration > 0 ? Config.wallpaperDuration : 1.1)
        const resize = Config.wallpaperResize || "crop"
        const filter = Config.wallpaperFilter || "Lanczos3"
        const pos = Config.wallpaperPosition || "center"

        const args = [
            "awww", "img",
            "--resize", resize,
            "--filter", filter,
            "--fill-color", "08090aff",
            "--transition-type", tr,
            "--transition-fps", "60",
            "--transition-duration", dur
        ]
        if (tr === "grow" || tr === "outer") {
            if (pos === "any") {
                args.push("--transition-pos", (Math.random()).toFixed(2) + "," + (Math.random()).toFixed(2))
            } else {
                args.push("--transition-pos", pos)
            }
        }
        args.push("--", path)

        Quickshell.execDetached(args)
        if (forceMatugen || Config.matugenOnWallpaper) {
            Theme.applyMatugen(path)
        }
    }

    function applyRandom(pool) {
        const list = (pool && pool.length > 0) ? pool : root.wallpapers
        if (!list || list.length === 0) return ""
        let candidates = list
        if (list.length > 1 && Config.currentWallpaper) {
            const diff = list.filter(w => w.path !== Config.currentWallpaper)
            if (diff.length > 0) candidates = diff
        }
        const pick = candidates[Math.floor(Math.random() * candidates.length)]
        if (pick) {
            applyWallpaper(pick.path, false)
            return pick.path
        }
        return ""
    }

    property var _buffer: []

    Process {
        id: scanProc
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim()
                if (!p) return
                const slash = p.lastIndexOf("/")
                const fname = slash >= 0 ? p.slice(slash + 1) : p
                const parentPath = slash > 0 ? p.slice(0, slash) : ""
                const baseDir = Config.expandPath(Config.wallpaperDir).replace(/\/+$/, "")
                let folder = "Root"
                if (parentPath && parentPath !== baseDir) {
                    const rel = parentPath.startsWith(baseDir + "/") ? parentPath.slice(baseDir.length + 1) : parentPath.slice(parentPath.lastIndexOf("/") + 1)
                    folder = rel || "Root"
                }
                const isGif = fname.toLowerCase().endsWith(".gif")
                root._buffer.push({ path: p, name: fname, folder: folder, isGif: isGif })
            }
        }
        onExited: {
            const items = root._buffer.slice()
            const fSet = {}
            for (let i = 0; i < items.length; i++) {
                fSet[items[i].folder] = true
            }
            const fArr = Object.keys(fSet).sort((a, b) => {
                if (a === "Root") return -1
                if (b === "Root") return 1
                return a.toLowerCase().localeCompare(b.toLowerCase())
            })
            root.folders = fArr
            root.wallpapers = items
            root.scanning = false
        }
    }

    Process {
        id: queryProc
        command: ["sh", "-c", "awww query 2>/dev/null | sed -n 's/.*image: //p' | head -n1"]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim()
                if (p && !Config.currentWallpaper) {
                    Config.currentWallpaper = p
                }
            }
        }
    }
}
