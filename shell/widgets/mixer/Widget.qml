import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II
import Quickshell.Services.Pipewire

Base {
    id: root
    readonly property var apps: II.Audio.outputAppNodes.slice(0, opt("count"))
    PwObjectTracker { objects: [...root.apps, Pipewire.defaultAudioSink, Pipewire.defaultAudioSource].filter(n => n) }
    // A browser has one for every tab: say what it plays.
    function called(node) {
        const app = II.Audio.appNodeDisplayName(node), what = node.properties["media.name"] ?? ""
        if (app === "WEBRTC VoiceEngine") return "Voice call"
        return what && what !== app && !/^(playback|audio ?stream|playStream|.*\.(ogg|wav))$/i.test(what) ? app + " · " + what : app
    }
    implicitWidth: opt("width"); implicitHeight: col.height
    component Line: Item {
        id: line
        required property var node
        property string name: ""
        property string symbol: "volume_up"
        property bool turns: false // a click on the name goes to the next output
        readonly property bool off: node?.audio?.muted ?? false
        width: col.width; height: 34
        Glyph { id: mute; anchors.verticalCenter: parent.verticalCenter; size: 16; symbol: line.off ? "volume_off" : line.symbol; danger: line.off; on: line.off; onClicked: if (line.node?.audio) line.node.audio.muted = !line.off }
        Label { anchors { left: mute.right; leftMargin: 8; right: much.left } y: 0; text: line.name; font.pixelSize: 11; track: 0.2; color: turn.containsMouse ? root.tone : Theme.fg
            MouseArea { id: turn; anchors.fill: parent; enabled: line.turns; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("press"); Audio.nextOutput() } }
        }
        Label { id: much; anchors.right: parent.right; y: 0; text: Math.round((line.node?.audio?.volume ?? 0) * 100); font.pixelSize: 11; track: 0 }
        Slide { anchors { left: mute.right; leftMargin: 8; right: parent.right } y: 15; opacity: line.off ? 0.35 : 1; tone: root.tone; value: line.node?.audio?.volume ?? 0; onMoved: v => { if (line.node?.audio) line.node.audio.volume = v } }
    }
    Column {
        id: col
        width: parent.width
        spacing: 6
        Title { width: parent.width; text: "Volumes"; tone: root.tone; side: root.apps.length === 1 ? "1 program" : root.apps.length + " programs" }
        Line { visible: root.opt("all"); node: Pipewire.defaultAudioSink; name: Audio.name; turns: Audio.outputs.length > 1 }
        Line { visible: root.opt("all") && !!node; node: Pipewire.defaultAudioSource; name: "Microphone"; symbol: "mic" }
        Trace { visible: root.opt("all") && root.apps.length > 0; width: parent.width; tone: root.tone; strength: 0.4 }
        Repeater { model: root.apps; Line { required property var modelData; node: modelData; name: root.called(modelData); symbol: "graphic_eq" } }
    }
}
