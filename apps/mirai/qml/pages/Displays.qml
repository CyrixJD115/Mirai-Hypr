import QtQuick
import Rt
import ".."

// The screens: where they stand and what each does. Nothing changes before
// "Try it", and nothing stays before somebody has seen it.
Page {
    id: root
    readonly property var o: Rt.state.displays ?? ({ known: false, all: [], picked: "", rows: [], changed: false, until: null, time: 15000 })
    readonly property bool trying: o.until !== null
    readonly property var one: o.all.find(s => s.name === o.picked) ?? ({ name: "", title: "" })
    function look() { if (!trying && !o.changed) Rt.call("displays.look").catch(() => {}) }
    Component.onCompleted: { look(); if (trying) wait() }
    // One may have been plugged in while nobody looked.
    Connections { target: root.win; function onActiveChanged() { if (root.win.active) root.look() } }

    // ---- a try: another program puts the screens back, this shows how long it will wait ----

    property var pending: null
    property real rest: 0
    function tick() { rest = trying ? Math.max(0, o.until - Date.now()) : 0 }
    Timer { running: root.trying; interval: 200; repeat: true; triggeredOnStart: true; onTriggered: root.tick() }
    onTryingChanged: { tick(); if (trying) { wait(); Qt.callLater(() => back.forceActiveFocus()) } }
    function wait() {
        if (pending) return;
        const mine = pending = Rt.call("displays.wait");
        const over = how => { if (pending === mine) pending = null; if (how === "late") root.win.say("Nobody answered, so the screens are as they were.") };
        mine.then(over, () => over(""));
    }
    Component.onDestruction: if (pending) Rt.cancel(pending)

    Fold {
        shown: !root.o.known || root.o.all.length === 0
        Card { a: root.win.part(1); Note { text: root.o.known ? "Hyprland does not answer, so there are no screens to show." : "Looking for screens…"; busy: !root.o.known } }
    }
    Fold {
        shown: root.o.all.length > 0
        Card {
            a: root.win.part(1)
            gap: 6
            Desk { win: root.win; width: parent.width; fixed: root.trying }
            Item { // what can be done, or the question whether that can be seen
                width: parent.width; height: root.trying ? ask.height : foot.height
                Behavior on height { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
                Act {
                    id: foot
                    opacity: root.trying ? 0 : 1; visible: opacity > 0; enabled: !root.trying
                    Behavior on opacity { NumberAnimation { duration: Look.slow } }
                    help: root.o.changed ? "Only a plan so far. Your screens have not changed." : "Drag them to how they stand on your desk."
                    Press { objectName: "reset"; words: "Reset"; glyph: "\u{F0450}"; enabled: root.o.changed; onClicked: root.win.ask("displays.look") }
                    Press { objectName: "try"; words: "Try it"; glyph: "\u{F012C}"; tone: root.o.changed ? "main" : "quiet"; enabled: root.o.changed; onClicked: root.win.ask("displays.try") }
                }
                Act {
                    id: ask
                    opacity: root.trying ? 1 : 0; visible: opacity > 0; enabled: root.trying
                    Behavior on opacity { NumberAnimation { duration: Look.slow } }
                    title: "Can you see this?"
                    help: "If you don't answer, the screens go back to how they were."
                    Ring {
                        objectName: "clock"
                        width: 34; thick: 2.2; parts: Math.round(root.o.time / 1000); anchors.verticalCenter: parent.verticalCenter
                        value: root.rest / root.o.time; danger: root.rest < 5000
                        Accessible.name: Math.ceil(root.rest / 1000) + " seconds left"
                        Words { mono: true; anchors.centerIn: parent; text: Math.ceil(root.rest / 1000); font.pixelSize: 11 }
                    }
                    Item { width: 4; height: 1 }
                    Press { objectName: "keep"; words: "Keep it"; glyph: "\u{F012C}"; tone: "main"; onClicked: root.win.ask("displays.keep") }
                    // Where "Try it" was, and what Enter does: whoever sees nothing changes nothing.
                    Press { id: back; objectName: "back"; words: "Go back"; glyph: "\u{F054C}"; onClicked: root.win.ask("displays.back"); Keys.onEscapePressed: clicked() }
                }
            }
        }
    }
    Fold {
        shown: root.o.all.length > 0
        Card {
            a: root.win.part(3)
            pad: 7
            gap: 0
            enabled: !root.trying
            opacity: root.trying ? 0.5 : 1
            Behavior on opacity { NumberAnimation { duration: Look.slow } }
            Item {
                width: parent.width; height: names.height + 22
                Pills {
                    id: names
                    objectName: "which"
                    x: 11; y: 11; most: parent.width - 22 - (about.visible ? 200 : 0)
                    of: root.o.all.map(s => [s.name, s.name + (s.on ? "" : " · off")])
                    value: root.o.picked
                    onChosen: name => Rt.call("displays.pick", name)
                }
                Words { id: about; visible: parent.width > 560; anchors { right: parent.right; rightMargin: 18; verticalCenter: names.verticalCenter } width: Math.min(implicitWidth, 190); elide: Text.ElideRight; text: root.one.title; color: Look.dim; font.pixelSize: 11 }
            }
            Repeater {
                model: ["on", "size", "rate", "scale", "turn", "vrr", "mirror"]
                Fold {
                    id: fold
                    required property string modelData
                    readonly property var row: root.o.rows.find(r => r.s.key === modelData) ?? null
                    // It keeps what it says while it leaves.
                    property var last: row ?? ({ s: { key: modelData }, v: null })
                    onRowChanged: if (row) last = row
                    objectName: "option " + modelData
                    readonly property alias line: line
                    shown: row !== null
                    Line { id: line; s: fold.last.s; v: fold.last.v; onChosen: value => root.win.ask("displays.set", [fold.modelData, value]) }
                }
            }
        }
    }
}
