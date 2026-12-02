pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    // History stays completely independent of popup toast expiry so cards never flicker or vanish
    property var notifications: []      // [{ id, groupKey, groupLabel, appName, appIcon, image, summary, body, urgency, timeStr, raw }]
    property var popups: []             // active toast subset (auto-expires after 5.5s without touching history)
    property var expandedGroups: ({})   // { [groupKey]: true } — clumps stay bound/stacked by default until clicked
    property int _expandRev: 0

    readonly property int count: notifications.length

    // Notifications clumped by app / type, ordered by most recent notification first
    readonly property var groupedNotifications: {
        const order = []
        const map = {}
        for (let i = 0; i < root.notifications.length; i++) {
            const n = root.notifications[i]
            const key = n.groupKey || "system"
            if (!map[key]) {
                map[key] = {
                    key: key,
                    label: n.groupLabel || n.appName || "system",
                    appIcon: n.appIcon || "",
                    image: n.image || "",
                    latestTime: n.timeStr || "",
                    maxUrgency: n.urgency,
                    count: 0,
                    items: []
                }
                order.push(map[key])
            }
            const g = map[key]
            g.items.push(n)
            g.count = g.items.length
            if (!g.appIcon && n.appIcon) g.appIcon = n.appIcon
            if (!g.image && n.image) g.image = n.image
            if (n.urgency > g.maxUrgency) g.maxUrgency = n.urgency
        }
        return order
    }

    property int _nextId: 1

    function _resolveGroup(notif) {
        const rawApp = (notif.appName || "").trim()
        const rawEntry = (notif.desktopEntry || "").trim()
        const rawCat = (notif.hints && notif.hints.category) ? String(notif.hints.category).trim() : ""
        const label = rawApp || rawEntry || rawCat || "system"
        const key = label.toLowerCase().replace(/\s+/g, " ")
        return { key: key, label: label }
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true

        onNotification: notif => {
            notif.tracked = true
            const id = root._nextId++
            const grp = root._resolveGroup(notif)
            const entry = {
                id: id,
                groupKey: grp.key,
                groupLabel: grp.label,
                appName: grp.label,
                appIcon: notif.appIcon || "",
                image: notif.image || "",
                summary: notif.summary || "",
                body: notif.body || "",
                urgency: notif.urgency,
                timeStr: Qt.formatTime(new Date(), "HH:mm"),
                raw: notif
            }

            const nextHist = root.notifications.slice()
            nextHist.unshift(entry)
            if (nextHist.length > 60) nextHist.pop()
            root.notifications = nextHist

            if (!Config.dndEnabled) {
                const nextPop = root.popups.slice()
                nextPop.unshift(entry)
                if (nextPop.length > 5) nextPop.pop()
                root.popups = nextPop

                const t = timerComp.createObject(root, { notifId: id })
                if (t) t.start()
            }
        }
    }

    Component {
        id: timerComp
        Timer {
            property int notifId: -1
            interval: 5500
            repeat: false
            onTriggered: {
                root.dismissPopup(notifId)
                destroy()
            }
        }
    }

    function toggleGroup(key) {
        const next = Object.assign({}, root.expandedGroups || {})
        if (next[key]) delete next[key]
        else next[key] = true
        root.expandedGroups = next
        root._expandRev++
    }

    function dismissPopup(id) {
        root.popups = root.popups.filter(n => n.id !== id)
    }

    function removeNotification(id) {
        const target = root.notifications.find(n => n.id === id)
        if (target && target.raw) {
            try { target.raw.dismiss() } catch (e) {}
        }
        root.popups = root.popups.filter(n => n.id !== id)
        root.notifications = root.notifications.filter(n => n.id !== id)
    }

    function removeGroup(key) {
        for (let i = 0; i < root.notifications.length; i++) {
            const n = root.notifications[i]
            if (n.groupKey === key && n.raw) {
                try { n.raw.dismiss() } catch (e) {}
            }
        }
        root.popups = root.popups.filter(n => n.groupKey !== key)
        root.notifications = root.notifications.filter(n => n.groupKey !== key)
        if (root.expandedGroups && root.expandedGroups[key]) {
            const next = Object.assign({}, root.expandedGroups)
            delete next[key]
            root.expandedGroups = next
            root._expandRev++
        }
    }

    function flushAll() {
        for (let i = 0; i < root.notifications.length; i++) {
            const r = root.notifications[i].raw
            if (r) { try { r.dismiss() } catch (e) {} }
        }
        root.popups = []
        root.notifications = []
        root.expandedGroups = ({})
        root._expandRev++
    }

    function clearAll() {
        flushAll()
    }

    function sendTest() {
        Quickshell.execDetached(["notify-send", "-a", "black-metal-shell", "Telemetry Check", "Notification grouping active"])
    }
}
