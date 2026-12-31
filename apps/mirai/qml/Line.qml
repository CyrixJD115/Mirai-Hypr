import QtQuick

// One setting, whichever: what it is called on the left, its control on the
// right, or below when that needs the room.
Item {
    id: root
    property var s: ({})            // key, title, help, kind and what goes with it
    property var v
    property bool changed: false
    property bool small: false      // its name in the settings, underneath
    /// What stands beside a slider instead of its number, and its colour.
    property var says: null
    property color tone: Look.accent
    property Component beside: null // something more, left of the control or below its name; `parent.s` is the setting
    signal chosen(var value)
    signal reset()
    signal elsewhere()
    readonly property string kind: s.kind ?? ""
    readonly property real room: width - 36
    readonly property bool wide: kind === "places" || kind === "text" && ((s.hint ?? "").length > 24 || root.s.key.endsWith("Prompt"))
    readonly property bool below: wide || (kind === "number" || kind === "text") && room < 470 || kind === "choice" && (control.item?.needed ?? 0) > Math.max(215, Math.min(530, room - 190))
    property bool open: false       // the colours
    property real pulse: 0          // found by searching: it is lit for a moment
    function light() { if (Look.motion) glow.restart(); else { pulse = 1; still.restart() } }
    SequentialAnimation { id: glow; PropertyAction { target: root; property: "pulse"; value: 1 } NumberAnimation { target: root; property: "pulse"; to: 0; duration: 2400; easing.type: Easing.InOutCubic } }
    Timer { id: still; interval: 2400; onTriggered: root.pulse = 0 }

    width: parent?.width ?? 0
    readonly property real apart: more.width > 0 && !below ? more.width + 20 : 0
    readonly property bool tucked: apart > 0 && room - control.width - 20 - apart < 170
    implicitHeight: Math.max(below ? names.height + 9 + control.height : Math.max(names.height, control.height), 22) + (tucked ? more.height + 4 : 0) + 22 + colours.height
    height: implicitHeight

    Rectangle { anchors.fill: parent; visible: root.pulse > 0; radius: Look.round(14); color: Look.fade(Look.accent, 0.2 * root.pulse); border { width: 1; color: Look.fade(Look.accent, root.pulse) } }
    Column {
        id: names
        x: 18
        y: root.below ? 11 : 11 + Math.max(0, (control.height - height) / 2)
        width: root.below ? root.room : root.room - control.width - 20 - (root.tucked ? 0 : root.apart)
        spacing: 3
        Row {
            spacing: 9
            Words { id: title; text: root.s.title ?? ""; size: 14; elide: Text.ElideRight; width: Math.min(implicitWidth, names.width - (root.changed ? 30 : 0)) }
            Press {
                height: 18; implicitHeight: 18
                anchors.verticalCenter: title.verticalCenter
                opacity: root.changed ? 1 : 0; enabled: root.changed; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                glyph: "\u{F0450}"; hint: "Back to the default"
                onClicked: root.reset()
            }
        }
        Words { visible: text; width: parent.width; text: root.s.help ?? ""; color: Look.dim; size: 11; wrapMode: Text.WordWrap; lineHeight: 1.2 }
        Words { visible: root.small; mono: true; width: parent.width; elide: Text.ElideRight; text: (root.s.key ?? "").replace(/^hypr:/, ""); color: Look.fade(Look.dim, 0.6); size: 10 }
    }
    Loader {
        id: control
        x: root.below ? 18 : root.width - 18 - width
        y: root.below ? names.y + names.height + 9 : 11 + Math.max(0, (names.height - height) / 2)
        sourceComponent: ({ switch: toggle, number: slide, choice: pills, color: colour, text: entry, places: entry, curve: draw })[root.kind] ?? null
    }
    Loader {
        id: more
        readonly property var s: root.s
        x: root.tucked ? 4 : control.x - width - 20
        y: root.tucked ? 11 + Math.max(names.height, control.height) + 4 : 11 + (Math.max(names.height, control.height) - height) / 2
        sourceComponent: root.beside
    }
    Fold {
        id: colours
        shown: root.open && root.kind === "color"
        x: 18; width: Math.min(420, root.room)
        anchors { bottom: parent.bottom; bottomMargin: 11 }
        Loader {
            active: colours.visible
            width: parent.width
            sourceComponent: Item {
                implicitHeight: pick.height + 12
                Hues { id: pick; y: 12; width: parent.width; value: typeof root.v === "string" ? root.v : ""; onChosen: c => root.chosen(c) }
            }
        }
    }

    Component { id: toggle; Toggle { on: root.v === true; hint: ""; Accessible.name: root.s.title; onClicked: root.chosen(!on) } }
    Component {
        id: slide
        Row {
            spacing: 12
            Slide { id: bar; anchors.verticalCenter: parent.verticalCenter; width: Math.max(110, Math.min(210, root.room - 314)); from: root.s.min; to: root.s.max; step: root.s.step; value: Number(root.v ?? root.s.min); tone: root.tone; Accessible.name: root.s.title; onMoved: n => root.chosen(n) }
            Words { visible: !typed.active; number: true; width: 82; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; color: Qt.colorEqual(root.tone, Look.dim) ? Look.dim : Look.fg; text: root.says ? root.says(bar.shown, bar.held) : Look.number(bar.shown, root.s.step, root.s.unit) }
            // A frame rate is a number that one has in mind already.
            Loader { id: typed; active: root.s.unit === "fps"; visible: active; anchors.verticalCenter: parent.verticalCenter; sourceComponent: Typed { value: bar.shown; unit: root.s.unit; title: root.s.title; onDone: n => root.chosen(n) } }
        }
    }
    Component { id: pills; Pills { most: root.below ? root.room : root.room - 170; of: root.s.of ?? []; value: root.v; onChosen: one => root.chosen(one) } }
    Component {
        id: colour
        Tap {
            readonly property string code: typeof root.v === "string" ? root.v : ""
            implicitWidth: 120; implicitHeight: 26
            Accessible.name: root.s.title
            onClicked: root.open = !root.open
            Words { mono: true; anchors { left: parent.left; verticalCenter: parent.verticalCenter } text: parent.code.slice(0, 7); color: parent.hot ? Look.fg : Look.dim }
            Rectangle { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 46; height: 24; radius: Look.round(12); color: /^#[0-9a-f]{6}/i.test(parent.code) ? parent.code.slice(0, 7) : "transparent"; border { width: 1.5; color: Look.fade(Look.fg, parent.hot ? 1 : 0.7) } }
        }
    }
    Component { id: entry; Entry { width: root.wide ? root.room : 250; value: root.v ?? ""; hint: root.kind === "places" ? "Dallas, Texas (TX); Oslo, Norway" : root.s.hint ?? ""; onDone: words => root.chosen(words) } }
    Component { id: draw; Press { words: "Draw it"; hint: "To the curve"; onClicked: root.elsewhere() } }
}
