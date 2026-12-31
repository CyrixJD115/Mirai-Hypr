import QtQuick
import Rt

// Where the desktop stands from modern to futuristic: one scale, what the place
// is called, a small desktop that shows it, and each part by itself.
Column {
    id: root
    property var win
    readonly property var o: Rt.state.scale ?? ({ names: [], parts: [], picture: "" })
    readonly property var values: Rt.state.values ?? ({})
    readonly property real at: values["desktop:holoStyle"]?.v ?? 100
    /// Where the hand is, before the settings say so.
    readonly property real here: bar.shown
    readonly property var name: o.names.reduce((best, n) => !best || Math.abs(n.at - here) < Math.abs(best.at - here) ? n : best, null) ?? ({ name: "", help: "", at: 0 })
    readonly property int apart: o.parts.filter(p => own(p.key) >= 0).length
    function own(key) { return values[key]?.v ?? -1 }
    width: parent?.width ?? 0
    spacing: 20

    /// The row of a setting, or the scale itself.
    function find(key) {
        if (key === "desktop:holoStyle" || key === "desktop:hologram") return whole;
        for (let i = 0; i < parts.count; i++) if (parts.itemAt(i)?.key === key) return parts.itemAt(i);
        return null;
    }

    Frame {
        id: whole
        // What was found by searching is lit for a moment.
        readonly property var line: whole
        function light() { lit = 1; dark.restart() }
        Timer { id: dark; interval: 1600; onTriggered: whole.lit = 0 }
        a: root.win.part(1)
        width: parent.width; height: inside.height + 44
        Column {
            id: inside
            x: 24; y: 22; width: parent.width - 48
            spacing: 18
            Item {
                width: parent.width; height: Math.max(says.height, side.height)
                Column {
                    id: says
                    width: parent.width - side.width - 20; spacing: 5
                    Written { objectName: "style name"; width: parent.width; title: true; text: root.name.name; size: root.width > 560 ? 22 : 17; elide: n >= full.length ? Text.ElideRight : Text.ElideNone }
                    Words { width: parent.width; text: root.name.help; color: Look.dim; size: 12; wrapMode: Text.WordWrap; lineHeight: 1.25; maximumLineCount: 2; elide: Text.ElideRight }
                }
                Row {
                    id: side
                    anchors { right: parent.right; top: parent.top }
                    spacing: 14
                    Words { objectName: "style at"; number: true; anchors.verticalCenter: parent.verticalCenter; text: root.here; color: Look.accent; size: 22; font.weight: Font.Light }
                    Press { objectName: "replay"; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F044E}"; hint: Look.motion ? "Open it again · " + Look.opening + " ms" : "Motion is off"; enabled: Look.motion; onClicked: sample.play() }
                }
            }
            Column {
                width: parent.width; spacing: 4
                Slide {
                    id: bar
                    objectName: "style"
                    width: parent.width; implicitHeight: 26
                    from: 0; to: 100; step: 1
                    stops: root.o.names.map(n => n.at)
                    value: root.at
                    Accessible.name: "From modern to futuristic"
                    Accessible.description: root.name.name
                    onMoved: v => root.win.set("desktop:holoStyle", v)
                }
                Item { // the nine names, as marks to press
                    width: parent.width; height: 34
                    Repeater {
                        model: root.o.names.length
                        Tap {
                            id: mark
                            required property int index
                            readonly property var one: root.o.names[index] ?? ({ at: 0, name: "", help: "" })
                            readonly property bool on: root.here === one.at
                            readonly property bool end: index === 0 || index === root.o.names.length - 1
                            objectName: "stop " + one.at
                            activeFocusOnTab: false
                            hint: end ? "" : one.name
                            Accessible.name: one.name
                            width: Math.min(44, bar.room / 8); height: 34
                            x: 8 + bar.room * one.at / 100 - width / 2
                            onClicked: { bar.forceActiveFocus(Qt.MouseFocusReason); bar.put(one.at) }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 2; width: mark.on ? 3 : 1.5; height: mark.on || mark.end || mark.index === 4 ? 9 : 6; radius: width / 2
                                color: mark.on ? Look.accent : mark.hot ? Look.fg : root.here >= mark.one.at ? Look.fade(Look.accent, 0.6) : Look.line
                                Behavior on color { ColorAnimation { duration: Look.quick } }
                            }
                        }
                    }
                    Words { y: 16; caps: true; text: "Modern"; color: root.here < 50 ? Look.fg : Look.dim }
                    Words { y: 16; anchors.horizontalCenter: parent.horizontalCenter; caps: true; text: "Half"; color: root.here === 50 ? Look.fg : Look.dim }
                    Words { y: 16; anchors.right: parent.right; caps: true; text: "Futuristic"; color: root.here > 50 ? Look.fg : Look.dim }
                }
            }
            StyleSample { id: sample; width: parent.width; picture: root.o.picture; ready: whole.a >= 1 }
        }
    }

    Column {
        width: parent.width; spacing: 9
        Words { leftPadding: 18; caps: true; text: "Each part by itself"; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(3)) }
        Frame {
            a: root.win.part(3)
            width: parent.width; height: each.height + 14
            Column {
                id: each
                x: 7; y: 7; width: parent.width - 14
                Repeater {
                    id: parts
                    model: root.o.parts.length
                    Item {
                        id: part
                        required property int index
                        readonly property var p: root.o.parts[index] ?? ({ key: "", name: "", help: "" })
                        readonly property string key: p.key
                        readonly property real own: root.own(key)
                        readonly property alias line: line
                        width: each.width; height: line.height
                        Line {
                            id: line
                            s: ({ key: part.key, title: part.p.name, help: part.p.help, kind: "number", min: 0, max: 100, step: 1, unit: "" })
                            v: part.own < 0 ? root.here : part.own
                            changed: part.own >= 0
                            tone: part.own < 0 ? Look.dim : Look.accent
                            says: (v, held) => part.own < 0 && !held ? "follows" : v
                            onChosen: v => root.win.set(part.key, v)
                            onReset: root.win.ask("reset", part.key)
                        }
                    }
                }
                Fold {
                    shown: root.apart > 0
                    Item {
                        width: each.width; height: 50
                        Words { x: 18; anchors.verticalCenter: parent.verticalCenter; color: Look.dim; size: 12; text: root.apart === 1 ? "One part has a place of its own" : root.apart + " parts have places of their own" }
                        Press { objectName: "follow"; anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } words: "Let all follow"; tone: "main"; onClicked: root.win.ask("scale.follow") }
                    }
                }
            }
        }
    }
}
