import QtQuick
import Rt
import ".."

// What is new, by where it comes from. A terminal does the work.
Page {
    id: root
    readonly property var o: Rt.state.updates ?? ({ sources: [], total: 0, restart: false, asking: false, known: false, at: 0, working: false })
    readonly property int most: 12
    property var pending: null
    function look(anew) {
        const mine = pending = Rt.latest("updates.look", anew);
        const over = () => { if (pending === mine) pending = null };
        mine.then(over, over);
    }
    Component.onCompleted: look(false)
    Component.onDestruction: if (pending) Rt.cancel(pending)
    readonly property bool silent: o.sources.some(s => s.state === "failed")

    Card {
        a: root.win.part(1)
        Act {
            objectName: "head"
            size: 15
            title: root.o.asking ? "Asking what is new…"
                : !root.o.known ? "Nobody has looked yet."
                : root.o.total ? root.o.total + (root.o.total === 1 ? " update" : " updates") + (root.o.restart ? "; restart the computer after them" : "")
                : root.silent ? "Nothing new from those that answered." : "Everything is up to date."
            help: root.o.working ? "The terminal is at work. When it closes, this looks again." : "Opens a terminal, where you see what happens and give your password. Your desktop's settings are backed up first."
            Press { objectName: "look"; words: root.o.asking ? "Stop" : "Look again"; glyph: root.o.asking ? "\u{F0156}" : "\u{F0349}"; onClicked: if (root.o.asking && root.pending) Rt.cancel(root.pending); else root.look(true) }
            Press {
                objectName: "update"
                words: "Update"; glyph: "\u{F01DA}"; tone: "main"
                enabled: root.o.total > 0 && !root.o.working && !root.o.asking
                // Its answer comes when the terminal is closed.
                onClicked: root.win.ask("updates.run").then(done => { if (done) root.look(true) })
            }
        }
        // One light for each that is asked: it is lit once it has answered.
        Row {
            spacing: 22
            Repeater {
                model: root.o.sources.length
                Row {
                    id: source
                    required property int index
                    readonly property var s: root.o.sources[index] ?? ({ name: "", state: "", rows: [] })
                    readonly property color hue: s.state === "failed" ? Look.danger : s.state === "done" ? Look.accent : Look.dim
                    visible: s.state !== "none"
                    spacing: 8
                    Rectangle {
                        width: 7; height: 7; radius: Look.round(4); anchors.verticalCenter: parent.verticalCenter
                        color: source.hue
                        Behavior on color { ColorAnimation { duration: Look.slow } }
                        SequentialAnimation on opacity {
                            running: source.s.state === "asking" && root.o.asking && Look.motion && root.win.active; loops: Animation.Infinite; alwaysRunToEnd: true
                            NumberAnimation { to: 0.25; duration: Look.slow * 2; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: Look.slow * 2; easing.type: Easing.InOutSine }
                        }
                    }
                    Words { anchors.verticalCenter: parent.verticalCenter; text: source.s.name; font.pixelSize: 12; color: Look.dim }
                    Words { objectName: "count " + source.s.name; mono: true; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; text: source.s.state === "done" ? source.s.rows.length : source.s.state === "failed" ? "?" : "…"; color: source.s.rows.length ? Look.fg : Look.dim }
                }
            }
        }
    }
    Repeater {
        model: root.o.sources.length
        Fold {
            id: fold
            required property int index
            readonly property var s: root.o.sources[index] ?? ({ name: "", state: "", words: "", rows: [] })
            // What was there stays to be read while the others close up.
            property var rows: []
            property string words: ""
            onSChanged: { if (s.rows.length) rows = s.rows; if (s.words) words = s.words }
            Component.onCompleted: { rows = s.rows; words = s.words }
            objectName: "from " + s.name
            shown: s.rows.length > 0 || s.words !== ""
            property bool all: false
            readonly property int count: all || shut.running ? rows.length : Math.min(rows.length, root.most)
            Timer { id: shut; interval: Look.slow + 50 }
            Card {
                name: fold.s.name
                a: root.win.part(3 + fold.index)
                gap: 0
                Note { visible: fold.s.words !== ""; text: fold.words; more: "What it knows is missing here. Look again when you are online." }
                Repeater {
                    model: fold.s.words ? 0 : fold.count
                    Fold {
                        id: row
                        required property int index
                        readonly property var u: fold.rows[index] ?? ({ name: "", from: "", to: "", restart: false })
                        property bool here: false
                        Component.onCompleted: here = true
                        shown: here && (index < root.most || fold.all)
                        Item {
                            width: row.width; height: 26
                            Words { id: name; objectName: "update " + row.u.name; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width - 90 - (mark.visible ? mark.width + 12 : 0)); elide: Text.ElideRight; text: row.u.name }
                            Words { id: mark; visible: row.u.restart; anchors { left: name.right; leftMargin: 12; verticalCenter: parent.verticalCenter } caps: true; font.pixelSize: 9; text: "Restart"; color: Look.second }
                            Words {
                                mono: true
                                x: mark.visible ? mark.x + mark.width + 16 : name.width + 16; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft; color: Look.dim; font.pixelSize: 11
                                text: row.u.from ? row.u.from + " → " + row.u.to : row.u.to
                            }
                        }
                    }
                }
                Press {
                    objectName: "more " + fold.s.name
                    visible: fold.rows.length > root.most && !fold.s.words
                    glyph: fold.all ? "\u{F0143}" : "\u{F0140}"; words: fold.all ? "Less" : fold.rows.length - root.most + " more"
                    onClicked: { if (fold.all) shut.restart(); fold.all = !fold.all }
                }
            }
        }
    }
}
