import QtQuick
import Rt
import "../den"
import "tools.js" as Tools

// What can be done with what is chosen. It stands near the region, never on it
// as long as there is room elsewhere.
Item {
    id: root
    property var win
    property Chooser chooser
    property Studio studio
    property var screen
    property size room
    property bool shown: false
    property real a: 0
    // Once it is there, not while it is made.
    Component.onCompleted: Qt.callLater(() => a = Qt.binding(() => shown ? 1 : 0))
    Behavior on a { NumberAnimation { duration: root.shown ? Look.opening * 0.75 : Look.quick } }
    readonly property bool film: chooser.goal === "film"
    readonly property bool words: chooser.goal === "words" || chooser.goal === "codes"
    readonly property bool chosen: chooser.region !== null
    readonly property var can: Rt.state.can ?? ({})
    /// As wide as all of a row, if there is room.
    function long(flow) { let w = -flow.spacing; for (const c of flow.children) if (c.visible && c.width > 0) w += c.width + flow.spacing; return w }
    width: Math.min(room.width - 24, Math.max(long(first), second.a > 0 ? long(tools) : 0) + 24)
    Behavior on width { enabled: root.a === 1; NumberAnimation { duration: Look.quick; easing.type: Easing.OutCubic } }
    height: rows.height + 20
    visible: a > 0

    readonly property point spot: {
        const r = chooser.region;
        if (!r) return Qt.point((room.width - width) / 2, room.height - height - Math.max(28, room.height * 0.06));
        const l = r.x - screen.x, t = r.y - screen.y, b = t + r.h, right = l + r.w;
        const x = Math.max(12, Math.min(room.width - width - 12, l + r.w / 2 - width / 2)), gap = 16;
        if (b + gap + height <= room.height - 8) return Qt.point(x, b + gap);
        if (t - gap - 38 - height >= 8) return Qt.point(x, t - gap - 38 - height);
        const y = Math.max(12, Math.min(room.height - height - 12, t + r.h / 2 - height / 2));
        if (right + gap + width <= room.width - 8) return Qt.point(right + gap, y);
        if (l - gap - width >= 8) return Qt.point(l - gap - width, y);
        return Qt.point(x, room.height - height - 20);
    }
    x: Math.round(spot.x); y: Math.round(spot.y)

    // Presses on it are not for the desk below.
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: {} }
    Frame { anchors.fill: parent; a: root.a; solid: 0.95 }
    Column {
        id: rows
        x: 12; y: 10; width: root.width - 24
        opacity: Look.ramp(0.35, 0.95, root.a)
        spacing: 0
        Flow {
            id: first
            width: parent.width
            spacing: 4
            component Gap: Item { width: 13; height: 32; Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: Look.fade(Look.line, 0.6) } }
            Key { objectName: "take area"; glyph: "\u{F0A6D}"; words: "Area"; about: "Drag it"; on: root.chooser.only === "" && (!root.chosen || root.chooser.now.sort === "area"); onClicked: root.chooser.what("area") }
            Key { objectName: "take window"; glyph: "\u{F0614}"; words: "Window"; key: root.chosen ? "" : "W"; on: root.chooser.only === "window" || root.chosen && root.chooser.now.sort === "window"; onClicked: root.chooser.what("window") }
            Key { objectName: "take panel"; glyph: "\u{F10A9}"; words: "Panel"; key: root.chosen ? "" : "P"; on: root.chooser.only === "panel" || root.chosen && root.chooser.now.sort === "panel"; onClicked: root.chooser.what("panel") }
            Key { objectName: "take screen"; glyph: "\u{F0379}"; words: "Screen"; key: root.chosen ? "" : "S"; on: root.chosen && root.chooser.now.sort === "screen"; onClicked: root.chooser.what("screen") }
            Key { objectName: "take desk"; visible: root.chooser.still.screens.length > 1; glyph: "\u{F037A}"; words: "All screens"; key: "Ctrl A"; on: root.chosen && root.chooser.now.sort === "desk"; onClicked: root.chooser.what("desk") }
            Gap {}
            Key { objectName: "pointer"; glyph: "\u{F01C0}"; words: root.chooser.pointer ? "With the pointer" : "Without the pointer"; on: root.chooser.pointer; onClicked: root.chooser.pointer = !root.chooser.pointer }
            Key { objectName: "border"; visible: !root.film && !root.words && (root.chooser.only === "window" || root.chooser.now?.sort === "window"); glyph: "\u{F0637}"; words: root.chooser.shadow ? "Window with its shadow" : "Window without a shadow"; on: root.chooser.shadow; onClicked: root.chooser.shadow = !root.chooser.shadow }
            Press { objectName: "delay"; glyph: "\u{F051B}"; words: root.chooser.delay ? root.chooser.delay + " s" : ""; hint: root.chooser.delay ? "" : "Wait before"; tone: root.chooser.delay ? "main" : "quiet"; implicitHeight: 32; onClicked: root.chooser.delay = ({ 0: 3, 3: 5, 5: 10 })[root.chooser.delay] ?? 0 }
            Key { objectName: "sound desktop"; visible: root.film; glyph: root.chooser.desktop ? "\u{F057E}" : "\u{F0581}"; words: root.chooser.desktop ? "With the desktop's sound" : "Without the desktop's sound"; on: root.chooser.desktop; onClicked: root.chooser.desktop = !root.chooser.desktop }
            Key { objectName: "sound microphone"; visible: root.film; glyph: root.chooser.microphone ? "\u{F036C}" : "\u{F036D}"; words: root.chooser.microphone ? "With the microphone" : "Without the microphone"; on: root.chooser.microphone; onClicked: root.chooser.microphone = !root.chooser.microphone }
            Gap {}
            Press { objectName: "film"; visible: !root.words; glyph: "\u{F0567}"; words: root.film ? root.chosen ? "Record" : "Film" : ""; hint: root.film ? "" : root.can.film ? "Record it" : "wf-recorder is not installed"; tone: root.film ? "danger" : "quiet"; enabled: root.can.film ?? true; implicitHeight: 32; onClicked: if (root.film && root.chosen) root.chooser.take("film"); else root.chooser.goal = root.film ? "picture" : "film" }
            Press { objectName: "words"; visible: !root.film; glyph: "\u{F113D}"; words: root.words ? "Read" : ""; hint: root.words ? "" : root.can.words ? "The words and codes in it" : "tesseract is not installed"; tone: root.words ? "main" : "quiet"; enabled: root.can.words || root.can.codes; implicitHeight: 32; onClicked: if (root.chosen) root.chooser.take("words"); else root.chooser.goal = root.words ? "picture" : "words" }
            Press { objectName: "save"; visible: !root.film && !root.words && root.chosen; glyph: "\u{F0818}"; words: "Save"; implicitHeight: 32; tone: root.chooser.call.then?.save && !root.chooser.call.then?.edit ? "main" : "quiet"; onClicked: root.chooser.take("save") }
            Press { objectName: "copy"; visible: !root.film && !root.words && root.chosen; glyph: "\u{F018F}"; words: "Copy"; implicitHeight: 32; tone: root.chooser.call.then?.copy ? "main" : "quiet"; onClicked: root.chooser.take("copy") }
            Press { objectName: "edit"; visible: !root.film && !root.words && root.chosen; glyph: "\u{F11E4}"; words: "Edit"; implicitHeight: 32; tone: root.chooser.call.then?.edit ?? true ? "main" : "quiet"; onClicked: root.chooser.take("edit") }
            Press { objectName: "leave"; glyph: "\u{F0156}"; hint: "Leave · Esc"; implicitHeight: 32; onClicked: root.chooser.leave() }
        }
        Fold { // to draw on it before it is taken
            id: second
            shown: root.chosen && !root.film && !root.words
            Column {
                width: parent.width
                topPadding: 8
                spacing: 8
                Rectangle { width: parent.width; height: 1; color: Look.fade(Look.line, 0.35) }
                Flow {
                    id: tools
                    width: parent.width
                    spacing: 3
                    Repeater {
                        model: Tools.all.filter(t => t.id !== "crop")
                        Key {
                            required property var modelData
                            objectName: "tool " + modelData.id
                            visible: modelData.id !== "select" || root.studio.count > 0
                            glyph: modelData.glyph; words: modelData.name; key: modelData.key
                            on: root.studio.tool === modelData.id
                            onClicked: root.studio.pick(on ? "" : modelData.id)
                        }
                    }
                    Key { objectName: "undo"; visible: root.studio.count > 0 || (Rt.state.sheet?.redo ?? "") !== ""; glyph: "\u{F054C}"; words: "Undo"; key: "Ctrl Z"; enabled: (Rt.state.sheet?.undo ?? "") !== ""; onClicked: root.studio.undo(true) }
                }
                Fold {
                    shown: root.studio.kind !== ""
                    Item {
                        width: parent.width; height: options.height + 6
                        Options { id: options; width: parent.width; tight: true; studio: root.studio }
                    }
                }
            }
        }
        Fold {
            shown: !root.chosen
            Small {
                width: parent.width; topPadding: 9; px: 12
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                color: Look.dim
                text: "Click what is lit, or drag an area. " + (root.chooser.under.length > 1 ? "The wheel goes through what lies beneath. " : "") + "Space holds it to draw on it first."
            }
        }
    }
}
