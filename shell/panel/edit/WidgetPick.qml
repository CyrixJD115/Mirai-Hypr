import QtQuick
import Quickshell
import qs.modules.common
import qs.core
import qs.parts
import qs.panel
import qs.widgets
import qs.modules.common.widgets

// Which widget a part shows: the one it has, and a click unfolds all there are.
Column {
    id: root
    required property var part
    readonly property string now: String(part?.set.widget ?? "")
    readonly property var type: Widgets.types[now] ?? null
    property bool open: now === ""
    onPartChanged: if (now === "") open = true
    readonly property var all: {
        const words = field.text.toLowerCase().split(/\s+/).filter(Boolean)
        return Object.values(Widgets.types).filter(t => !t.broken && words.every(w => [t.title, t.name, t.help, t.category, ...Array.from(t.keywords ?? [])].join(" ").toLowerCase().includes(w))).sort((a, b) => a.title.localeCompare(b.title))
    }
    spacing: 4
    bottomPadding: 8
    Item {
        objectName: "widget-now"
        width: parent.width; height: 44
        Rectangle { radius: Style.between(0, 9); anchors.fill: parent; color: Qt.alpha(Theme.neon, area.containsMouse ? 0.1 : 0.04); border { width: 1; color: Qt.alpha(Theme.neon, root.open ? 0.8 : 0.3) } Behavior on color { ColorAnimation { duration: Theme.fast } } }
        MaterialSymbol { x: 10; anchors.verticalCenter: parent.verticalCenter; text: root.type?.symbol || "widgets"; iconSize: 20; color: root.type ? Theme.neon : Theme.amber }
        Label { x: 40; y: 5; width: parent.width - 74; height: 18; color: Theme.fg; font.pixelSize: 12; track: 0.2; text: root.type?.title ?? (root.now ? root.now + " is not there" : "Choose a widget") }
        Label { x: 40; y: 23; width: parent.width - 74; height: 15; font.pixelSize: 10; track: 0.1; text: root.type?.help ?? "" }
        MaterialSymbol { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: "expand_more"; iconSize: 18; color: Theme.dim; rotation: root.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } } }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("press"); root.open = !root.open } }
    }
    Item {
        width: parent.width
        height: root.open ? inside.height : 0
        visible: height > 0
        clip: true
        Behavior on height { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        Column {
            id: inside
            width: parent.width
            spacing: 4
            Rectangle {
                radius: Style.between(0, 9)
                width: parent.width; height: 30
                color: Qt.alpha(Theme.neon, field.activeFocus ? 0.09 : 0.03)
                border { width: 1; color: Qt.alpha(Theme.neon, field.activeFocus ? 0.85 : 0.25) }
                TextInput {
                    id: field
                    objectName: "widget-find"
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                    color: Theme.fg; font { family: Appearance.font.family.main; pixelSize: 12 }
                    Label { anchors.fill: parent; visible: !field.text; text: "Find one"; track: 0.2 }
                    Keys.onReturnPressed: if (root.all.length) root.take(root.all[0].name)
                }
            }
            Grid {
                columns: 2; spacing: 4
                Repeater {
                    model: ScriptModel { values: root.all.map(t => t.name) }
                    Item {
                        id: one
                        required property string modelData
                        objectName: "widget:" + modelData
                        readonly property var it: Widgets.types[modelData]
                        readonly property bool on: root.now === modelData
                        width: (inside.width - 4) / 2; height: 30
                        Rectangle { radius: Style.between(0, 9); anchors.fill: parent; color: Qt.alpha(Theme.neon, one.on ? 0.2 : over.containsMouse ? 0.1 : 0.02); border { width: 1; color: Qt.alpha(Theme.neon, one.on ? 0.9 : 0.16) } }
                        MaterialSymbol { x: 7; anchors.verticalCenter: parent.verticalCenter; text: one.it?.symbol || "widgets"; iconSize: 16; color: Theme.neon }
                        Label { x: 29; width: parent.width - 33; height: parent.height; text: one.it?.title ?? ""; color: Theme.fg; track: 0.2 }
                        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: root.take(one.modelData) }
                    }
                }
            }
        }
    }
    function take(name) {
        Sounds.play("on")
        open = false
        field.clear()
        Edit.leaveField()
        if (name !== now) Own.wear(part.id, name)
    }
}
