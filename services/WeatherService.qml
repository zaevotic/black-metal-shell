pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool   ready: false
    property bool   loading: false
    property string lastError: ""
    property string tempC: "--"
    property string tempF: "--"
    property string feelsLikeC: "--"
    property string feelsLikeF: "--"
    property string condition: ""
    property string humidity: "--"
    property string location: ""
    property string detectedCity: ""
    property string detectedCoords: ""
    property int    weatherCode: 0
    property string icon: "\udb81\udd95"    // 󰖕 default partly cloudy
    property var    locationSuggestions: []
    property bool   searchingLocations: false
    property string _searchQuery: ""

    readonly property string unitSymbol: Config.weatherUnit === "F" ? "°F" : "°C"
    readonly property string tempDisplay: (Config.weatherUnit === "F" ? tempF : tempC) + unitSymbol
    readonly property string feelsLikeDisplay: (Config.weatherUnit === "F" ? feelsLikeF : feelsLikeC) + "°"

    function iconForCode(code) {
        const c = parseInt(code, 10) || 0
        if (c === 113) return "\udb81\udd99"                                 // 󰖙 clear/sunny
        if (c === 116) return "\udb81\udd95"                                 // 󰖕 partly cloudy
        if (c === 119 || c === 122) return "\udb81\udd90"                    // 󰖐 cloudy
        if (c === 143 || c === 248 || c === 260) return "\udb81\udd91"       // 󰖑 fog/mist
        if (c === 200 || c >= 386) return "\udb81\ude7e"                     // 󰙾 thunder/storm
        if ((c >= 179 && c <= 185) || (c >= 227 && c <= 230) || (c >= 320 && c <= 338) || (c >= 368 && c <= 377)) {
            return "\udb81\udd98"                                            // 󰖘 snow/sleet
        }
        if (c >= 176) return "\udb81\udd97"                                  // 󰖗 rain/showers
        return "\udb81\udd95"
    }

    function setManualLocation(loc) {
        const clean = (loc || "").trim()
        clearSuggestions()
        Config.weatherLocation = clean
        Config.weatherAutoLocation = (clean.length === 0)
        Config.save()
        refresh()
    }

    function searchLocations(query) {
        const q = (query || "").trim()
        if (q.length < 2) {
            clearSuggestions()
            return
        }
        root._searchQuery = q
        root.searchingLocations = true
        locSearchTimer.restart()
    }

    function clearSuggestions() {
        locSearchTimer.stop()
        root.searchingLocations = false
        root.locationSuggestions = []
    }

    function selectSuggestion(item) {
        if (!item) return
        clearSuggestions()
        Config.weatherLocation = item.label
        Config.weatherAutoLocation = false
        Config.save()
        root._fetchWttr(item.coords, item.label)
    }

    function setAutoLocation(enabled) {
        Config.weatherAutoLocation = !!enabled
        Config.save()
        if (enabled) {
            detectAndRefresh()
        } else {
            refresh()
        }
    }

    function detectAndRefresh() {
        root.loading = true
        root.lastError = ""
        if (geoProc.running) geoProc.running = false
        geoProc.running = true
    }

    function _fetchWttr(queryTarget, overrideCityLabel) {
        root.loading = true
        root.lastError = ""
        root._overrideLabel = overrideCityLabel || ""
        const q = (queryTarget || "").trim()
        const url = q.length > 0
            ? ("https://wttr.in/" + encodeURIComponent(q) + "?format=j1")
            : "https://wttr.in/?format=j1"
        if (weatherProc.running) weatherProc.running = false
        weatherProc.command = ["curl", "-fsS", "--max-time", "10", url]
        weatherProc.running = true
    }

    property string _overrideLabel: ""

    function refresh() {
        if (Config.weatherAutoLocation || !Config.weatherLocation.trim()) {
            if (root.detectedCoords.length > 0) {
                root._fetchWttr(root.detectedCoords, root.detectedCity)
            } else {
                detectAndRefresh()
            }
        } else {
            root._fetchWttr(Config.weatherLocation.trim(), "")
        }
    }

    // Accurate IP geolocation (ipwho.is -> ipapi.co fallback) so users get their real city
    Process {
        id: geoProc
        command: [
            "sh", "-c",
            "out=$(curl -fsS --max-time 6 https://ipwho.is/ 2>/dev/null); " +
            "if [ -n \"$out\" ] && echo \"$out\" | grep -q '\"success\":true'; then echo \"$out\"; " +
            "else curl -fsS --max-time 6 https://ipapi.co/json/ 2>/dev/null || true; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (text || "").trim()
                let city = ""
                let coords = ""
                if (raw) {
                    try {
                        const d = JSON.parse(raw)
                        if (d.city) city = String(d.city).trim()
                        if (d.latitude !== undefined && d.longitude !== undefined) {
                            coords = Number(d.latitude).toFixed(3) + "," + Number(d.longitude).toFixed(3)
                        }
                    } catch (e) {}
                }
                root.detectedCity = city
                root.detectedCoords = coords
                if (Config.weatherAutoLocation || !Config.weatherLocation.trim()) {
                    root._fetchWttr(coords || city, city)
                } else {
                    root._fetchWttr(Config.weatherLocation.trim(), "")
                }
            }
        }
    }

    Process {
        id: weatherProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (text || "").trim()
                root.loading = false
                if (!raw) {
                    root.lastError = "Unable to reach weather service"
                    return
                }
                try {
                    const d = JSON.parse(raw)
                    const cur = d.current_condition && d.current_condition[0]
                    if (cur) {
                        root.tempC = cur.temp_C !== undefined ? String(cur.temp_C) : "--"
                        root.tempF = cur.temp_F !== undefined ? String(cur.temp_F) : "--"
                        root.feelsLikeC = cur.FeelsLikeC !== undefined ? String(cur.FeelsLikeC) : "--"
                        root.feelsLikeF = cur.FeelsLikeF !== undefined ? String(cur.FeelsLikeF) : "--"
                        root.humidity = cur.humidity !== undefined ? String(cur.humidity) : "--"
                        root.weatherCode = parseInt(cur.weatherCode || "0", 10) || 0
                        root.icon = root.iconForCode(root.weatherCode)
                        if (cur.weatherDesc && cur.weatherDesc[0] && cur.weatherDesc[0].value) {
                            root.condition = cur.weatherDesc[0].value
                        }
                        root.ready = true
                        root.lastError = ""
                    }
                    if (root._overrideLabel.length > 0) {
                        root.location = root._overrideLabel
                    } else if (!Config.weatherAutoLocation && Config.weatherLocation.trim().length > 0) {
                        const area = d.nearest_area && d.nearest_area[0]
                        const areaName = (area && area.areaName && area.areaName[0] && area.areaName[0].value) ? area.areaName[0].value : ""
                        root.location = areaName || Config.weatherLocation.trim()
                    } else {
                        const area = d.nearest_area && d.nearest_area[0]
                        if (area && area.areaName && area.areaName[0] && area.areaName[0].value) {
                            root.location = area.areaName[0].value
                        }
                    }
                } catch (e) {
                    root.lastError = "Could not parse weather data"
                }
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.loading = false
                root.lastError = "Weather lookup failed (check location or network)"
            }
        }
    }

    // Debounced Open-Meteo city autocomplete
    Timer {
        id: locSearchTimer
        interval: 260
        repeat: false
        onTriggered: {
            const q = root._searchQuery
            if (q.length < 2) {
                root.searchingLocations = false
                root.locationSuggestions = []
                return
            }
            if (locSearchProc.running) locSearchProc.running = false
            const url = "https://geocoding-api.open-meteo.com/v1/search?name="
                + encodeURIComponent(q) + "&count=6&language=en&format=json"
            locSearchProc.command = ["curl", "-fsS", "--max-time", "6", url]
            locSearchProc.running = true
        }
    }

    Process {
        id: locSearchProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.searchingLocations = false
                const raw = text.trim()
                if (!raw) {
                    root.locationSuggestions = []
                    return
                }
                try {
                    const d = JSON.parse(raw)
                    const results = Array.isArray(d.results) ? d.results : []
                    root.locationSuggestions = results.map(r => {
                        const name = r.name || ""
                        const admin = r.admin1 || ""
                        const country = r.country || r.country_code || ""
                        const subParts = []
                        if (admin && admin !== name) subParts.push(admin)
                        if (country) subParts.push(country)
                        const subtitle = subParts.join(", ")
                        const label = subtitle ? (name + ", " + subtitle) : name
                        const coords = Number(r.latitude).toFixed(4) + "," + Number(r.longitude).toFixed(4)
                        return {
                            name: name,
                            subtitle: subtitle,
                            label: label,
                            coords: coords
                        }
                    })
                } catch (e) {
                    root.locationSuggestions = []
                }
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.searchingLocations = false
                root.locationSuggestions = []
            }
        }
    }

    Component.onCompleted: {
        if (Config.ready) root.refresh()
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) root.refresh()
        }
    }

    // Refresh every 20 minutes
    Timer {
        interval: 20 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: root.refresh()
    }
}
