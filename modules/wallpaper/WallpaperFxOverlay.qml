import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services

// Real-time GPU Wallpaper Overlay & FX Engine on WlrLayer.Bottom.
// Sits strictly ABOVE awww-daemon (WlrLayer.Background) and strictly BELOW
// normal windows, BackdropScrim (WlrLayer.Top), and all Quickshell popups (WlrLayer.Overlay).
// Completely hidden (zero GPU cost) whenever all FX are disabled.
PanelWindow {
    id: fxWin

    required property var modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: Config.wpFxAnyActive

    WlrLayershell.namespace: "black-metal-wallpaper-fx"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}

    property real fxEnterP: 0.0
    Behavior on fxEnterP { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }

    Timer {
        id: fxEnterTimer
        interval: 60
        repeat: false
        onTriggered: fxWin.fxEnterP = 1.0
    }

    onVisibleChanged: {
        if (visible) {
            fxEnterP = 0.0
            fxEnterTimer.restart()
        } else {
            fxEnterTimer.stop()
            fxEnterP = 0.0
        }
    }

    readonly property string wpPath: Config.currentWallpaper || ""
    readonly property string wpUrl: wpPath.length > 0 ? ("file://" + wpPath) : ""
    readonly property bool   isGif: wpPath.toLowerCase().endsWith(".gif")
    readonly property int    imgFillMode: {
        if (Config.wallpaperResize === "fit") return Image.PreserveAspectFit
        if (Config.wallpaperResize === "stretch") return Image.Stretch
        if (Config.wallpaperResize === "no") return Image.Pad
        return Image.PreserveAspectCrop
    }

    // ==================== IN-OVERLAY WALLPAPER TRANSITION ENGINE ====================
    // When pixel filters are active this overlay fully covers awww, so it plays the configured
    // transition itself instead of snapping to the new wallpaper.
    property string curUrl: ""
    property string prevUrl: ""
    property real   revealP: 1.0          // 0 = old wallpaper only, 1 = new wallpaper only
    property string trKind: "fade"        // fade | wipe | iris | irisOut
    property string trDir: "left"         // left | right | top | bottom (wipe)
    property real   trOx: 0.5             // normalized iris origin
    property real   trOy: 0.5
    property bool   trPending: false
    property int    trTicks: 0

    readonly property string bottomUrl: trKind === "irisOut"
        ? curUrl
        : (prevUrl.length > 0 ? prevUrl : curUrl)
    readonly property string topUrl: trKind === "irisOut"
        ? (prevUrl.length > 0 ? prevUrl : curUrl)
        : curUrl

    readonly property real irisMaxR: {
        const dx = Math.max(trOx * width, width - trOx * width)
        const dy = Math.max(trOy * height, height - trOy * height)
        return Math.hypot(dx, dy)
    }
    readonly property real irisRadius: trKind === "irisOut"
        ? (1.0 - revealP) * irisMaxR
        : revealP * irisMaxR

    readonly property bool layersReady: layerBottom.loaded && (topRectClip.visible ? layerTopRect.loaded : layerTopIris.loaded)

    onWpUrlChanged: startTransitionTo(wpUrl)
    Component.onCompleted: {
        curUrl = wpUrl
        if (visible) fxEnterTimer.restart()
    }

    function configureTransition() {
        let t = Config.wallpaperTransition || "fade"
        if (t === "random" || t === "any") {
            const pool = ["fade", "wipe", "grow", "outer", "left", "right", "top", "bottom", "center"]
            t = pool[Math.floor(Math.random() * pool.length)]
        }

        trOx = 0.5
        trOy = 0.5
        if (t === "grow" || t === "outer") {
            const pos = Config.wallpaperPosition || "center"
            if (pos === "top-left") { trOx = 0.0; trOy = 0.0 }
            else if (pos === "top-right") { trOx = 1.0; trOy = 0.0 }
            else if (pos === "bottom-left") { trOx = 0.0; trOy = 1.0 }
            else if (pos === "bottom-right") { trOx = 1.0; trOy = 1.0 }
            else if (pos === "any") { trOx = Math.random(); trOy = Math.random() }
        }

        if (t === "grow" || t === "center") {
            trKind = "iris"
        } else if (t === "outer") {
            trKind = "irisOut"
        } else if (t === "wipe" || t === "left" || t === "wave") {
            trKind = "wipe"; trDir = "left"
        } else if (t === "right") {
            trKind = "wipe"; trDir = "right"
        } else if (t === "top") {
            trKind = "wipe"; trDir = "top"
        } else if (t === "bottom") {
            trKind = "wipe"; trDir = "bottom"
        } else {
            trKind = "fade"
        }
    }

    function startTransitionTo(url) {
        trAnim.stop()
        trPending = false
        if (url === curUrl) return
        if (curUrl.length === 0 || url.length === 0 || !pixelStage.visible || Config.wallpaperTransition === "none") {
            prevUrl = ""
            curUrl = url
            revealP = 1.0
            return
        }
        prevUrl = curUrl
        curUrl = url
        configureTransition()
        revealP = 0.0
        trTicks = 0
        if (layersReady) {
            beginReveal()
        } else {
            trPending = true     // reveal begins as soon as both layers have finished loading
        }
    }

    function beginReveal() {
        trPending = false
        trTicks = 0
        trAnim.restart()
    }

    Timer {
        id: trWatch
        interval: 40
        repeat: true
        running: fxWin.trPending
        onTriggered: {
            fxWin.trTicks += 1
            if (fxWin.layersReady || fxWin.trTicks > 50) fxWin.beginReveal()
        }
    }

    NumberAnimation {
        id: trAnim
        target: fxWin
        property: "revealP"
        from: 0.0
        to: 1.0
        duration: Math.max(200, Math.round((Config.wallpaperDuration > 0 ? Config.wallpaperDuration : 1.1) * 1000))
        easing.type: Easing.InOutCubic
    }

    // Single wallpaper layer with GPU FX applied directly on a visible source item
    component WpFxLayer: Item {
        id: wl
        property string url: ""
        property int fill: Image.PreserveAspectCrop
        property bool play: true
        readonly property bool isAnim: url.toLowerCase().endsWith(".gif")
        readonly property bool loaded: url.length === 0
            || (isAnim ? anim.status === Image.Ready : still.status === Image.Ready)

        Item {
            id: srcWrap
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                color: Theme.bg
            }

            Image {
                id: still
                anchors.fill: parent
                visible: !wl.isAnim
                source: !wl.isAnim ? wl.url : ""
                fillMode: wl.fill
                asynchronous: true
                smooth: true
                mipmap: true
                cache: true
            }

            AnimatedImage {
                id: anim
                anchors.fill: parent
                visible: wl.isAnim
                source: wl.isAnim ? wl.url : ""
                fillMode: wl.fill
                asynchronous: true
                smooth: true
                playing: wl.play && wl.isAnim
            }
        }

        MultiEffect {
            anchors.fill: parent
            source: srcWrap
            autoPaddingEnabled: false
            blurEnabled: Config.wpFxBlur > 0.005
            blur: Config.wpFxBlur
            blurMax: 64
            contrast: Config.wpFxContrast
            saturation: Config.wpFxSaturation
            brightness: Config.wpFxBrightness
            colorization: Config.wpFxTint
            colorizationColor: Config.wpFxHue >= 0 ? Qt.hsla(Config.wpFxHue, 0.72, 0.54, 1.0) : Theme.accent
        }
    }

    // Glitch burst engine (only active when Config.wpFxGlitch !== "off")
    property bool glitchBurst: false
    property real glitchShiftR: 0
    property real glitchShiftC: 0
    property real slice1Y: 0.22
    property real slice1H: 0.06
    property real slice1Dx: 0
    property real slice2Y: 0.64
    property real slice2H: 0.04
    property real slice2Dx: 0
    property real scanBarY: 0.42

    readonly property bool glitchActive: Config.wpFxGlitch !== "off" && fxWin.visible

    onGlitchActiveChanged: {
        if (!glitchActive) {
            glitchBurst = false
            glitchWaitTimer.stop()
            glitchEndTimer.stop()
        } else {
            scheduleNextGlitch()
        }
    }

    function scheduleNextGlitch() {
        const heavy = Config.wpFxGlitch === "heavy"
        glitchWaitTimer.interval = heavy
            ? Math.round(550 + Math.random() * 1150)
            : Math.round(1800 + Math.random() * 2800)
        glitchWaitTimer.restart()
    }

    Timer {
        id: glitchWaitTimer
        running: fxWin.glitchActive
        repeat: false
        interval: 2200
        onTriggered: {
            const heavy = Config.wpFxGlitch === "heavy"
            const mag = heavy ? 1.0 : 0.55
            fxWin.glitchShiftR = (Math.random() > 0.5 ? 1 : -1) * (4 + Math.random() * 7) * mag
            fxWin.glitchShiftC = -fxWin.glitchShiftR * 0.85
            fxWin.slice1Y = 0.08 + Math.random() * 0.55
            fxWin.slice1H = 0.025 + Math.random() * (heavy ? 0.09 : 0.05)
            fxWin.slice1Dx = (Math.random() > 0.5 ? 1 : -1) * (14 + Math.random() * 34) * mag
            fxWin.slice2Y = 0.35 + Math.random() * 0.55
            fxWin.slice2H = 0.02 + Math.random() * (heavy ? 0.07 : 0.04)
            fxWin.slice2Dx = (Math.random() > 0.5 ? 1 : -1) * (12 + Math.random() * 28) * mag
            fxWin.scanBarY = Math.random() * 0.92
            fxWin.glitchBurst = true
            glitchEndTimer.interval = Math.round((heavy ? 140 : 100) + Math.random() * (heavy ? 160 : 110))
            glitchEndTimer.restart()
        }
    }

    Timer {
        id: glitchEndTimer
        repeat: false
        interval: 150
        onTriggered: {
            fxWin.glitchBurst = false
            if (fxWin.glitchActive) fxWin.scheduleNextGlitch()
        }
    }

    // ==================== 1. GPU PIXEL-PROCESSING LAYER (MultiEffect) ====================
    Item {
        id: pixelStage
        anchors.fill: parent
        visible: Config.wpFxNeedsPixel && fxWin.curUrl.length > 0
        opacity: fxWin.fxEnterP

        // BOTTOM layer (old wallpaper while revealing, new wallpaper for "outer")
        WpFxLayer {
            id: layerBottom
            anchors.fill: parent
            visible: fxWin.revealP < 1.0 || fxWin.trKind === "irisOut"
            url: fxWin.bottomUrl
            fill: fxWin.imgFillMode
            play: fxWin.visible && (fxWin.trKind === "irisOut" || fxWin.revealP < 1.0)
        }

        // TOP layer (new wallpaper revealed by progress; old wallpaper shrinking for "outer").
        // Fade and wipe clip with a rectangle; iris kinds clip with a circular ClippingRectangle.
        Item {
            id: topRectClip

            readonly property bool isWipe: fxWin.trKind === "wipe"
            readonly property bool isIris: fxWin.trKind === "iris" || fxWin.trKind === "irisOut"
            readonly property real p: fxWin.revealP

            visible: !isIris
            clip: isWipe
            x: isWipe && fxWin.trDir === "right" ? Math.round(fxWin.width * (1.0 - p)) : 0
            y: isWipe && fxWin.trDir === "bottom" ? Math.round(fxWin.height * (1.0 - p)) : 0
            width: isWipe && (fxWin.trDir === "left" || fxWin.trDir === "right") ? Math.round(fxWin.width * p) : fxWin.width
            height: isWipe && (fxWin.trDir === "top" || fxWin.trDir === "bottom") ? Math.round(fxWin.height * p) : fxWin.height
            opacity: fxWin.trKind === "fade" ? p : 1.0

            WpFxLayer {
                id: layerTopRect
                x: -topRectClip.x
                y: -topRectClip.y
                width: fxWin.width
                height: fxWin.height
                url: topRectClip.visible ? fxWin.topUrl : ""
                fill: fxWin.imgFillMode
                play: fxWin.visible && topRectClip.visible && fxWin.trKind !== "irisOut"
            }
        }

        // Circular iris reveal ("grow", "center", "outer") using ClippingRectangle
        ClippingRectangle {
            id: topIrisClip
            readonly property real r: fxWin.irisRadius

            visible: topRectClip.isIris
            color: "transparent"
            x: Math.round(fxWin.trOx * fxWin.width - r)
            y: Math.round(fxWin.trOy * fxWin.height - r)
            width: Math.max(0, Math.round(r * 2))
            height: Math.max(0, Math.round(r * 2))
            radius: Math.max(0, Math.round(r))

            WpFxLayer {
                id: layerTopIris
                x: -topIrisClip.x
                y: -topIrisClip.y
                width: fxWin.width
                height: fxWin.height
                url: topIrisClip.visible ? fxWin.topUrl : ""
                fill: fxWin.imgFillMode
                play: fxWin.visible && topIrisClip.visible && fxWin.trKind !== "irisOut"
            }
        }

        // Chromatic RGB Split + Displaced Slice Tears during Glitch bursts
        Item {
            id: glitchSrc
            anchors.fill: parent
            visible: fxWin.glitchBurst

            Image {
                id: glitchBaseImg
                anchors.fill: parent
                source: fxWin.glitchBurst ? fxWin.curUrl : ""
                fillMode: fxWin.imgFillMode
                smooth: true
            }

            // Dusty-rose channel ghost offset
            MultiEffect {
                x: fxWin.glitchShiftR
                y: 0
                width: parent.width
                height: parent.height
                source: glitchBaseImg
                autoPaddingEnabled: false
                opacity: Config.wpFxGlitch === "heavy" ? 0.34 : 0.22
                colorization: 0.92
                colorizationColor: Theme.accentHi
                contrast: 0.25
            }

            // Glacial-cyan channel ghost offset
            MultiEffect {
                x: fxWin.glitchShiftC
                y: 0
                width: parent.width
                height: parent.height
                source: glitchBaseImg
                autoPaddingEnabled: false
                opacity: Config.wpFxGlitch === "heavy" ? 0.26 : 0.16
                colorization: 0.92
                colorizationColor: "#6EC8E8"
                contrast: 0.25
            }

            // Horizontal displaced tear slice 1
            Item {
                x: 0
                y: Math.round(parent.height * fxWin.slice1Y)
                width: parent.width
                height: Math.max(8, Math.round(parent.height * fxWin.slice1H))
                clip: true

                Image {
                    x: fxWin.slice1Dx
                    y: -parent.y
                    width: fxWin.width
                    height: fxWin.height
                    source: fxWin.curUrl
                    fillMode: fxWin.imgFillMode
                    smooth: true
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.12)
                }
            }

            // Horizontal displaced tear slice 2
            Item {
                x: 0
                y: Math.round(parent.height * fxWin.slice2Y)
                width: parent.width
                height: Math.max(6, Math.round(parent.height * fxWin.slice2H))
                clip: true

                Image {
                    x: fxWin.slice2Dx
                    y: -parent.y
                    width: fxWin.width
                    height: fxWin.height
                    source: fxWin.curUrl
                    fillMode: fxWin.imgFillMode
                    smooth: true
                }
            }

            // Crisp horizontal VHS interference bar
            Rectangle {
                x: 0
                y: Math.round(parent.height * fxWin.scanBarY)
                width: parent.width
                height: Config.wpFxGlitch === "heavy" ? 3 : 2
                color: Qt.rgba(Theme.accentHi.r, Theme.accentHi.g, Theme.accentHi.b, 0.45)
            }
        }
    }

    // ==================== 2. DIM / DARKEN VEIL ====================
    Rectangle {
        anchors.fill: parent
        visible: Config.wpFxDim > 0.005
        opacity: fxWin.fxEnterP
        color: Qt.rgba(0.02, 0.02, 0.03, Config.wpFxDim)
        Behavior on color { ColorAnimation { duration: 140 } }
    }

    // ==================== 3. CINEMATIC RADIAL VIGNETTE ====================
    Canvas {
        id: vigCanvas
        anchors.fill: parent
        visible: Config.wpFxVignette > 0.005
        opacity: fxWin.fxEnterP
        property real strength: Config.wpFxVignette

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onStrengthChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (strength <= 0.005 || width <= 0 || height <= 0) return
            const cx = width * 0.5
            const cy = height * 0.5
            const rInner = Math.min(width, height) * 0.28
            const rOuter = Math.hypot(cx, cy) * 1.05
            const grad = ctx.createRadialGradient(cx, cy, rInner, cx, cy, rOuter)
            grad.addColorStop(0.0, "transparent")
            grad.addColorStop(0.58, Qt.rgba(0.02, 0.02, 0.03, strength * 0.22))
            grad.addColorStop(1.0, Qt.rgba(0.01, 0.01, 0.02, strength * 0.86))
            ctx.fillStyle = grad
            ctx.fillRect(0, 0, width, height)
        }
    }

    // ==================== 4. CRT SCANLINES OVERLAY ====================
    // Dark scanline every 3px plus a faint rose phosphor line so the pattern stays visible on dark wallpapers.
    Canvas {
        id: scanCanvas
        anchors.fill: parent
        visible: Config.wpFxScanlines > 0.005
        opacity: Math.min(1.0, Config.wpFxScanlines * 1.15) * fxWin.fxEnterP

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (width <= 0 || height <= 0) return
            for (let y = 0; y < height; y += 3) {
                ctx.fillStyle = "rgba(0, 0, 0, 0.85)"
                ctx.fillRect(0, y, width, 1)
                ctx.fillStyle = "rgba(255, 170, 185, 0.07)"
                ctx.fillRect(0, y + 1, width, 1)
            }
        }
    }
}
