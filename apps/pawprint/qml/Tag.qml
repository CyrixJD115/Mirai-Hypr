import QtQuick
import "../den"

// What it is and how large. The numbers of a region can be typed.
Item {
    id: root
    property Chooser chooser
    readonly property var t: chooser.now
    readonly property var r: chooser.region
    readonly property var p: chooser.hole ?? ({ x: 0, y: 0, w: 0, h: 0 })
    readonly property real fine: chooser.fine
    signal finished()
    width: line.width + 20; height: 30
    Frame { anchors.fill: parent; small: true; solid: 0.94 }
    component Number: Rectangle {
        id: number
        property string name
        property int value
        signal chosen(int v)
        width: Math.max(34, input.contentWidth + 14); height: 22; radius: Look.round(6)
        color: Look.fade(Look.accent, input.activeFocus ? 0.12 : over.hovered ? 0.07 : 0)
        border { width: 1; color: Look.fade(Look.accent, input.activeFocus ? 0.7 : over.hovered ? 0.35 : 0) }
        HoverHandler { id: over; cursorShape: Qt.IBeamCursor }
        TextInput {
            id: input
            objectName: number.name
            anchors.centerIn: parent
            text: number.value
            color: Look.fg; selectionColor: Look.fade(Look.accent, 0.4); selectedTextColor: Look.fg
            font { family: Look.mono; pixelSize: 12 }
            validator: IntValidator { bottom: -99999; top: 99999 }
            selectByMouse: true; activeFocusOnTab: true
            Accessible.name: number.name
            onActiveFocusChanged: if (activeFocus) selectAll(); else text = Qt.binding(() => number.value)
            Keys.onPressed: event => {
                const by = event.key === Qt.Key_Up ? 1 : event.key === Qt.Key_Down ? -1 : 0;
                if (by) { number.chosen(number.value + by * (event.modifiers & Qt.ShiftModifier ? 10 : 1)); text = Qt.binding(() => number.value); event.accepted = true }
                else if (event.key === Qt.Key_Escape) { root.finished(); event.accepted = true }
            }
            // Not by `accepted`: Qt hands the key on then, and that would take the picture.
            function use(event) { if (acceptableInput) number.chosen(parseInt(text)); text = Qt.binding(() => number.value); selectAll(); event.accepted = true }
            Keys.onReturnPressed: event => use(event)
            Keys.onEnterPressed: event => use(event)
        }
    }
    Row {
        id: line
        x: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        Glyph { anchors.verticalCenter: parent.verticalCenter; size: 14; color: Look.accent; text: ({ window: "\u{F0614}", panel: "\u{F10A9}", screen: "\u{F0379}", desk: "\u{F037A}" })[root.t?.sort] ?? "\u{F0489}" }
        Small { visible: root.t?.sort !== "area"; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 260); elide: Text.ElideRight; px: 12; text: root.chooser.name(root.t) }
        Row {
            visible: root.r === null
            anchors.verticalCenter: parent.verticalCenter
            Small { mono: true; px: 12; color: Look.dim; text: Math.round(root.p.w * root.fine) + " × " + Math.round(root.p.h * root.fine) }
        }
        Row { // typed numbers are pixels, as in the file
            visible: root.r !== null
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Number { name: "width"; value: Math.round(root.p.w * root.fine); onChosen: v => root.chooser.resize(v / root.fine, root.p.h) }
            Small { text: "×"; mono: true; color: Look.dim; anchors.verticalCenter: parent.verticalCenter }
            Number { name: "height"; value: Math.round(root.p.h * root.fine); onChosen: v => root.chooser.resize(root.p.w, v / root.fine) }
            Item { width: 6; height: 1 }
            Number { name: "left"; value: Math.round((root.p.x - root.chooser.still.all.x) * root.fine); onChosen: v => root.chooser.set(Object.assign({}, root.r, { x: v / root.fine + root.chooser.still.all.x })) }
            Small { text: ","; mono: true; color: Look.dim; anchors.verticalCenter: parent.verticalCenter }
            Number { name: "top"; value: Math.round((root.p.y - root.chooser.still.all.y) * root.fine); onChosen: v => root.chooser.set(Object.assign({}, root.r, { y: v / root.fine + root.chooser.still.all.y })) }
        }
        Small { visible: root.r === null && root.chooser.under.length > 1; anchors.verticalCenter: parent.verticalCenter; mono: true; px: 10; color: Look.fade(Look.dim, 0.8); text: (Math.min(root.chooser.depth, root.chooser.under.length - 1) + 1) + "/" + root.chooser.under.length }
    }
}
