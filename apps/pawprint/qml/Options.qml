import QtQuick
import "../den"
import "tools.js" as Tools

// How the next mark will be, or how the chosen one is. The same beside the picture and
// in the bar on the desk: there `tight`, with everything in one or two rows.
Flow {
    id: root
    property Studio studio
    property bool tight: false
    property bool free: false       // the field for any colour is open
    readonly property var has: studio.has
    function v(key) { studio.stamp; return studio.value(key) }
    readonly property string kind: studio.kind
    spacing: tight ? 18 : 14
    readonly property real one: tight ? 0 : width
    readonly property var inks: [Look.accent, Look.second, Look.danger, Look.good, Look.tone("amber"), Look.tone("violet"), Qt.color("#FFFFFF"), Look.ink].map(c => studio.hex(c))

    component Named: Item {
        property string name
        default property alias content: right.data
        width: root.tight ? label.implicitWidth + right.childrenRect.width + 10 : root.width
        height: 26
        Small { id: label; anchors.verticalCenter: parent.verticalCenter; text: parent.name; px: 12; color: Look.dim }
        Item { id: right; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: childrenRect.width; height: childrenRect.height }
    }
    component Amount: Item {
        id: amount
        property string key
        property string name
        property real from: 0
        property real to: 1
        property real step: 0.01
        property bool part: false    // in percent
        readonly property real now: root.v(key) ?? from
        visible: root.has.includes(key)
        width: root.tight ? 178 : root.width; height: root.tight ? 26 : 42
        Small { id: label; y: root.tight ? 6 : 0; text: amount.name; px: 12; color: Look.dim }
        Small { anchors { right: parent.right } y: label.y; mono: true; text: amount.part ? Math.round(amount.now * 100) + "%" : Math.round(amount.now); px: 12 }
        Slide {
            objectName: "set " + amount.key
            Accessible.name: amount.name
            x: root.tight ? 60 : 0; y: root.tight ? 3 : 20
            width: parent.width - (root.tight ? 98 : 0)
            from: amount.from; to: amount.to; step: amount.step; value: amount.now
            onMoved: v => root.studio.set(amount.key, v)
        }
    }

    Column {
        visible: root.has.includes("ink")
        width: root.tight ? palette.width : root.width
        spacing: 10
        Row {
            id: palette
            spacing: root.tight ? 5 : Math.max(3, (root.width - 9 * 21) / 8.01)
            height: 26
            Repeater {
                model: root.inks
                Tap {
                    id: dot
                    required property string modelData
                    required property int index
                    readonly property bool on: root.v("ink") === modelData
                    objectName: "ink " + index
                    width: 21; height: 26
                    Accessible.name: "Colour " + modelData
                    onClicked: { root.free = false; root.studio.set("ink", modelData) }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 19; height: 19; radius: Look.round(10)
                        color: dot.modelData
                        border { width: 1; color: Look.fade(Look.fg, 0.25) }
                        scale: dot.on ? 0.68 : dot.hot ? 1.1 : 1
                        Behavior on scale { enabled: Look.motion; Lively {} }
                    }
                    Rectangle { anchors.centerIn: parent; width: 21; height: 21; radius: Look.round(11); color: "transparent"; border { width: 1.5; color: Look.fade(Look.fg, dot.on ? 1 : dot.activeFocus ? 0.6 : 0) } Behavior on border.color { ColorAnimation { duration: Look.quick } } }
                }
            }
            Tap {
                id: any
                objectName: "ink any"
                width: 21; height: 26
                readonly property bool on: !root.inks.includes(root.v("ink"))
                hint: "Any colour"
                onClicked: root.free = !root.free
                Rectangle {
                    anchors.centerIn: parent; width: 21; height: 21; radius: Look.round(11)
                    border { width: 1.5; color: Look.fade(Look.fg, any.on || root.free ? 1 : 0.25) }
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#ff5f6d" } GradientStop { position: 0.35; color: "#ffd166" } GradientStop { position: 0.65; color: "#3ddc97" } GradientStop { position: 1; color: "#6c8cff" } }
                }
            }
        }
        Fold {
            width: root.tight ? 240 : root.width
            shown: root.free && root.has.includes("ink")
            Loader {
                width: parent.width; height: item ? item.height : 0
                active: parent.parent.a > 0
                sourceComponent: Hues { value: root.v("ink") ?? "#808080"; onChosen: c => root.studio.set("ink", c) }
            }
        }
    }
    Amount { key: "width"; name: "Width"; from: 1; to: 30; step: 1 }
    Amount { key: "size"; name: root.kind === "lens" ? "Radius" : "Size"; from: root.kind === "lens" ? 30 : 10; to: root.kind === "lens" ? 260 : 140; step: 1 }
    Amount { key: "force"; name: ({ spot: "Darkness", lens: "Zoom" })[root.kind] ?? "Strength"; part: true }
    Amount { key: "fill"; name: root.kind === "text" ? "Plate" : "Fill"; part: true }
    Amount { key: "clear"; name: "Opacity"; from: 0.1; part: true }
    Named {
        visible: root.has.includes("head"); name: "Tips"
        Row {
            Repeater { model: Tools.heads; Key { required property var modelData; objectName: "head " + modelData[0]; glyph: modelData[1]; words: modelData[2]; on: root.v("head") === modelData[0]; implicitHeight: 28; onClicked: root.studio.set("head", modelData[0]) } }
        }
    }
    Named { visible: root.has.includes("shadow"); name: "Shadow"; Toggle { objectName: "set shadow"; Accessible.name: "Shadow"; on: root.v("shadow") === true; onClicked: root.studio.set("shadow", !on) } }
    Named { visible: root.has.includes("mono"); name: "Letters as in code"; Toggle { objectName: "set mono"; Accessible.name: "Letters as in code"; on: root.v("mono") === true; onClicked: root.studio.set("mono", !on) } }
    Flow {
        visible: root.has.includes("words") && root.kind === "stamp"
        width: root.tight ? 12 * 34 : root.width
        Repeater { model: Tools.stamps; Key { required property string modelData; objectName: "stamp " + index; required property int index; glyph: modelData; words: "Stamp " + (index + 1); hint: ""; on: root.v("words") === modelData; onClicked: root.studio.set("words", modelData) } }
    }
}
