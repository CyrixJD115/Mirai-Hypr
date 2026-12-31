import QtQuick
import Rt

// What the desktop sounds like when it speaks, and when it starts.
Card {
    id: root
    property var win
    property var o: ({ there: false, words: "" })
    property string busy: ""
    // The rows above choose the voice.
    readonly property string chosen: ["desktop:voice", "desktop:voiceName"].map(k => JSON.stringify(Rt.state.values?.[k]?.v ?? null)).join()
    onChosenChanged: look()
    Component.onCompleted: look()
    function look() { Rt.call("voice.look").then(v => o = v) }
    function hear(what) { busy = what; win.ask(what).then(() => busy = "") }
    /// Without room the signs have to say it.
    readonly property bool tight: width < 600
    pad: 7
    Field {
        x: 18; width: parent.width - 36; height: implicitHeight + 22
        title: "The voice and the startup"
        help: root.o.there ? root.o.words : root.o.words ? "No voice: " + root.o.words : ""
        Press { objectName: "hear"; words: root.tight ? "" : "Hear the voice"; hint: root.tight ? "Hear the voice" : ""; glyph: "\u{F057E}"; enabled: root.o.there && !root.busy; tone: root.busy === "voice.say" ? "main" : "quiet"; onClicked: root.hear("voice.say") }
        Press { objectName: "startup"; words: root.tight ? "" : "Play the startup"; hint: root.tight ? "Play the startup" : ""; glyph: "\u{F040A}"; enabled: !root.busy; tone: "main"; onClicked: root.hear("voice.startup") }
    }
}
