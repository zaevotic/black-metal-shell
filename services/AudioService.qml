pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    readonly property real volume: sink && sink.audio ? (sink.audio.volume || 0) : 0
    readonly property int  volumePercent: Math.round(volume * 100)
    readonly property bool muted: sink && sink.audio ? !!sink.audio.muted : false

    readonly property real micVolume: source && source.audio ? (source.audio.volume || 0) : 0
    readonly property bool micMuted: source && source.audio ? !!source.audio.muted : false

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    Connections {
        target: root.sink ? root.sink.audio : null
        function onVolumeChanged() {
            ShellState.showOsd("volume", Math.min(1.0, root.volume), root.muted)
        }
        function onMutedChanged() {
            ShellState.showOsd("volume", Math.min(1.0, root.volume), root.muted)
        }
    }

    function setVolume(val) {
        if (!root.sink || !root.sink.audio) return
        const clamped = Math.max(0.0, Math.min(1.5, val))
        root.sink.audio.volume = clamped
        if (root.sink.audio.muted && clamped > 0) root.sink.audio.muted = false
    }

    function stepVolume(delta) {
        setVolume(root.volume + delta)
    }

    function toggleMute() {
        if (!root.sink || !root.sink.audio) return
        root.sink.audio.muted = !root.sink.audio.muted
    }

    function toggleMicMute() {
        if (!root.source || !root.source.audio) return
        root.source.audio.muted = !root.source.audio.muted
    }
}
