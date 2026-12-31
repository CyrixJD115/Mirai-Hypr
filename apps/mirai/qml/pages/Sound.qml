import QtQuick
import Rt
import ".."

// What is heard, what listens and which programs make a noise.
Page {
    id: root
    readonly property var o: Rt.state.sound ?? ({ known: false, problem: "", plays: false })
    Reader { win: root.win; name: "sound.watch" }
    /// How loud the output in use is this moment. Silence costs nothing: nobody listens to it.
    property real level: 0
    Reader { id: ear; win: root.win; name: "sound.listen"; on: root.o.plays && Look.motion; onHeard: level => root.level = level; onUsedChanged: if (!used) root.level = 0 }
    component Part: Card {
        id: card
        property string list: ""
        property string sort: ""
        property string none: "There are none."
        Arriving {
            id: rows
            model: Rt.lists[card.list]
            spacing: 14
            delegate: Loud { width: ListView.view.width; win: root.win; sort: card.sort; level: card.sort === "out" && main ? root.level : 0 }
        }
        Fold {
            shown: rows.count === 0
            Note { text: !root.o.known ? "Listening…" : root.o.problem ? "The sound does not answer" : card.none; more: root.o.known ? root.o.problem : ""; busy: !root.o.known }
        }
    }
    Part { name: "Speakers and headphones"; list: "soundOut"; sort: "out"; a: root.win.part(1) }
    Part { name: "Microphones"; list: "soundIn"; sort: "in"; a: root.win.part(3) }
    Part { name: "Programs"; list: "soundApps"; sort: "app"; none: "Nothing makes a sound."; a: root.win.part(5) }
}
