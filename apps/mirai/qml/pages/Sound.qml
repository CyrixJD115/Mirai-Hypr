import QtQuick
import Rt
import ".."

// What is heard, what listens and which programs make a noise.
Page {
    id: root
    readonly property var o: Rt.state.sound ?? ({ known: false, problem: "" })
    Watch { win: root.win; name: "sound.watch" }
    component Part: Card {
        id: card
        property string list: ""
        property string sort: ""
        property string none: "There are none."
        Arriving {
            id: rows
            model: Rt.lists[card.list]
            spacing: 14
            delegate: Loud { width: ListView.view.width; win: root.win; sort: card.sort }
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
