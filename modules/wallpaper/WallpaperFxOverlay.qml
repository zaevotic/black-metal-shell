import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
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

    readonly property string wpPath: Config.currentWallpaper || ""
    readonly property string wpUrl: wpPath.length > 0 ? ("file://" + wpPath) : ""
    readonly property bool   isGif: wpPath.toLowerCase().endsWith(".gif")
    readonly property int    imgFillMode: {
        if (Config.wallpaperResize === "fit") return Image.PreserveAspectFit
        if (Config.wallpaperResize === "stretch") return Image.Stretch
        if (Config.wallpaperResize === "no") return Image.Pad
        return Image.PreserveAspectCrop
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
        visible: Config.wpFxNeedsPixel && fxWin.wpUrl.length > 0

        // Source wallpaper buffer (hidden, consumed by MultiEffect)
        Item {
            id: wpSourceWrap
            anchors.fill: parent
            visible: false

            Rectangle {
                anchors.fill: parent
                color: Theme.bg
            }

            Image {
                anchors.fill: parent
                visible: !fxWin.isGif
                source: !fxWin.isGif ? fxWin.wpUrl : ""
                fillMode: fxWin.imgFillMode
                asynchronous: true
                smooth: true
                mipmap: true
                cache: true
            }

            AnimatedImage {
                anchors.fill: parent
                visible: fxWin.isGif
                source: fxWin.isGif ? fxWin.wpUrl : ""
                fillMode: fxWin.imgFillMode
                asynchronous: true
                smooth: true
                playing: fxWin.visible && Config.wpFxNeedsPixel && fxWin.isGif
            }
        }

        // Real-time GPU Blur + Contrast + Saturation + Theme Tint
        MultiEffect {
            id: mainFx
            anchors.fill: parent
            source: wpSourceWrap
            autoPaddingEnabled: false
            blurEnabled: Config.wpFxBlur > 0.005
            blur: Config.wpFxBlur
            blurMax: 64
            contrast: Config.wpFxContrast
            saturation: Config.wpFxSaturation
            colorization: Config.wpFxTint
            colorizationColor: Theme.accent
        }

        // Chromatic RGB Split + Displaced Slice Tears during Glitch bursts
        Item {
            anchors.fill: parent
            visible: fxWin.glitchBurst

            // Dusty-rose channel ghost offset
            MultiEffect {
                x: fxWin.glitchShiftR
                y: 0
                width: parent.width
                height: parent.height
                source: wpSourceWrap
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
                source: wpSourceWrap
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
                    source: fxWin.wpUrl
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
                    source: fxWin.wpUrl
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
        color: Qt.rgba(0.02, 0.02, 0.03, Config.wpFxDim)
        Behavior on color { ColorAnimation { duration: 140 } }
    }

    // ==================== 3. CINEMATIC RADIAL VIGNETTE ====================
    Canvas {
        id: vigCanvas
        anchors.fill: parent
        visible: Config.wpFxVignette > 0.005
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
    Canvas {
        id: scanCanvas
        anchors.fill: parent
        visible: Config.wpFxScanlines > 0.005
        opacity: Config.wpFxScanlines * 0.44

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (width <= 0 || height <= 0) return
            ctx.fillStyle = "#000000"
            for (let y = 0; y < height; y += 3) {
                ctx.fillRect(0, y, width, 1)
            }
        }
    }
}
