pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode mic: Pipewire.defaultAudioSource
    readonly property bool ready: sink?.ready ?? false
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property string name: sink ? (sink.nickname || sink.description || sink.name) : "No output"
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    function set(v) { if (ready) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(1, v)) } }
    function toggleMute() { if (ready) sink.audio.muted = !sink.audio.muted }
    function nextOutput() {
        if (outputs.length > 1) Pipewire.preferredDefaultAudioSink = outputs[(outputs.indexOf(sink) + 1) % outputs.length]
    }
    PwObjectTracker { objects: [root.sink, root.mic] }
}
