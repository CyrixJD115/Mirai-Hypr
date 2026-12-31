import QtQuick
import Rt
import ".."

// What one program does. Closed it says so in a few words; open, all of it can be set.
Frame {
    id: root
    property var win
    required property int key
    required property string app
    required property string title
    required property var e
    required property var says
    required property var met           // how many open windows it is for; nothing before anyone looked
    property bool open: false
    signal toggled()
    lit: open ? 0.35 : head.hot ? 0.3 : 0
    height: head.height + fold.height
    readonly property Item line: root
    function light() { lit = 1; dim.restart() }
    Timer { id: dim; interval: 900; onTriggered: root.lit = Qt.binding(() => root.open ? 0.35 : head.hot ? 0.3 : 0) }
    // The card is gone before the answer is there.
    function remove() { const w = win, a = app; w.ask("rules.edit", { do: "remove", key: key }).then(k => { if (k !== null) w.say(`The rule for ${a} is gone.`, false, true) }) }
    function effect(name, value) { root.win.latest(`rule ${key} ${name}`, () => root.win.ask("rules.edit", { do: "effect", key: key, name: name, value: value })) }

    Tap {
        id: head
        objectName: "rule " + root.app
        width: parent.width; height: Math.max(62, words.height + 26)
        Accessible.name: root.app + ": " + root.says.join(", ")
        onClicked: root.toggled()
        Glyph { id: arrow; x: 18; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0142}"; size: 18; color: head.hot || root.open ? Look.accent : Look.dim; rotation: root.open ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } } }
        Column {
            id: words
            anchors { left: arrow.right; leftMargin: 14; right: ends.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 4
            Row {
                spacing: 10
                Words { id: name; width: Math.min(implicitWidth, words.width - (only.visible ? Math.min(only.implicitWidth, 160) + 10 : 0)); elide: Text.ElideRight; text: root.app; font.pixelSize: 16; color: root.open ? Look.accent : Look.fg; Behavior on color { ColorAnimation { duration: Look.quick } } }
                Words { id: only; visible: root.title !== ""; width: Math.min(implicitWidth, 160, words.width * 0.5); elide: Text.ElideRight; anchors.baseline: name.baseline; text: `“${root.title}”`; color: Look.second; font.pixelSize: 12 }
            }
            Words { width: parent.width; elide: Text.ElideRight; text: root.says.join(" · ") || "Does nothing yet"; color: Look.dim; font.pixelSize: 12 }
        }
        Row {
            id: ends
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 8
            Words { objectName: "met " + root.app; anchors.verticalCenter: parent.verticalCenter; visible: root.met !== null && root.met !== undefined; text: !root.met ? "none open" : root.met === 1 ? "1 window open" : root.met + " windows open"; color: root.met ? Look.second : Look.fade(Look.dim, 0.6); font.pixelSize: 11 }
            Press { objectName: "remove " + root.app; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F0A7A}"; tone: hot ? "danger" : "quiet"; hint: "Remove this rule"; Accessible.name: "Remove the rule for " + root.app; onClicked: root.remove() }
        }
    }
    Fold {
        id: fold
        y: head.height
        shown: root.open
        Loader {
            active: fold.visible
            x: 20; width: parent.width - 40
            sourceComponent: Column {
                bottomPadding: 20
                id: all
                spacing: 14
                readonly property real wide: Math.min(640, width - 110)
                Field {
                    title: "Only when"
                    help: "Part of the window's title"
                    Entry { objectName: "title"; width: Math.min(320, all.width - 170); value: root.title; hint: "any title"; onDone: words => root.win.ask("rules.edit", { do: "title", key: root.key, title: words }) }
                }
                Flow {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: Rt.state.effects.length
                        Press {
                            required property int index
                            readonly property var one: Rt.state.effects[index]
                            readonly property bool on: root.e[one[0]] === true
                            objectName: "effect " + one[0]
                            words: one[1]; tone: on ? "main" : "quiet"
                            Accessible.role: Accessible.CheckBox; Accessible.checked: on
                            onClicked: root.effect(one[0], !on)
                        }
                    }
                }
                Field {
                    title: "Opens on"
                    height: Math.max(30, where.height)
                    Pills {
                        id: where
                        objectName: "where"
                        most: all.wide
                        readonly property string wanted: root.e.workspace ?? ""
                        readonly property var usual: [["", "Any"], ...["1", "2", "3", "4", "5", "6", "7", "8", "9"].map(n => [n, n]), ["special", "Scratchpad"]]
                        of: usual.some(o => o[0] === wanted) ? usual : [...usual, [wanted, wanted]]
                        value: wanted
                        onChosen: v => root.effect("workspace", v || null)
                    }
                }
                Field {
                    title: "Size"
                    height: Math.max(30, size.height)
                    Pills {
                        id: size
                        most: all.wide
                        readonly property var wanted: root.e.size ?? null
                        readonly property var usual: [[null, "Its own"], ...Rt.state.sizes]
                        of: usual.some(o => JSON.stringify(o[0]) === JSON.stringify(wanted)) ? usual : [...usual, [wanted, wanted.join(" × ")]]
                        value: wanted
                        onChosen: v => root.effect("size", v)
                    }
                }
                component Bar: Row {
                    id: bar
                    property alias slide: slide
                    property string says: ""
                    signal moved(real v)
                    spacing: 12
                    Slide { id: slide; width: Math.min(300, all.wide - 90); anchors.verticalCenter: parent.verticalCenter; onMoved: v => bar.moved(v) }
                    Words { width: 78; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: bar.says }
                }
                Field {
                    title: "Opacity"
                    Bar { slide { objectName: "opacity"; from: 0.2; to: 1; step: 0.01; value: Number(root.e.opacity ?? 1); Accessible.name: "Opacity" } says: slide.shown >= 0.995 ? "solid" : slide.shown.toFixed(2); onMoved: v => root.effect("opacity", v >= 0.995 ? null : v.toFixed(2)) }
                }
                Field {
                    title: "Corners"
                    Bar { slide { objectName: "corners"; from: -1; to: 40; step: 1; value: root.e.rounding ?? -1; Accessible.name: "Corners" } says: slide.shown < 0 ? "as others" : slide.shown + " px"; onMoved: v => root.effect("rounding", v < 0 ? null : Math.round(v)) }
                }
            }
        }
    }
}
