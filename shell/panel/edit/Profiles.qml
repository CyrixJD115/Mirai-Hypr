import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.menu
import qs.panel
import qs.modules.common.widgets

// Whole arrangements to go between, by hand or by themselves. What is edited is
// always the one that is shown.
Column {
    id: root
    readonly property var now: Panels.whole.profiles.find(p => p.name === Panels.profile) ?? null
    spacing: 6
    Title { width: parent.width; text: "Profiles"; side: Panels.profiles.length > 1 ? String(Panels.profiles.length) : "" }
    Flow {
        width: parent.width
        spacing: 5
        Repeater {
            model: ScriptModel { objectProp: "name"; values: Panels.profiles }
            Rectangle {
                id: one
                radius: Style.between(0, 9)
                required property var modelData
                readonly property bool on: modelData.name === Panels.profile
                objectName: "profile:" + modelData.name
                width: Math.min(root.width, words.implicitWidth + (own.visible ? 40 : 22)); height: 32
                color: Qt.alpha(on ? Theme.amber : Theme.neon, on ? 0.14 : area.containsMouse ? 0.12 : 0.03)
                border { width: 1; color: Qt.alpha(on ? Theme.amber : Theme.neon, on ? 0.75 : area.containsMouse ? 0.7 : 0.25) }
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                MaterialSymbol { id: own; visible: one.modelData.when.length > 0; x: 8; anchors.verticalCenter: parent.verticalCenter; text: "bolt"; iconSize: 15; color: Theme.dim }
                Label { id: words; anchors { left: parent.left; leftMargin: own.visible ? 28 : 11; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: one.modelData.name; color: one.on ? Theme.amber : Theme.fg; track: 0.3 }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play("press"); Panels.use(one.modelData.name) } }
            }
        }
        Glyph { objectName: "profile-add"; implicitWidth: 34; implicitHeight: 32; symbol: "add"; size: 17; onClicked: Panels.addProfile("") }
    }
    Item { // of the one that is shown; the first is always there
        width: parent.width
        height: more.item ? more.item.implicitHeight * open : 0
        property real open: root.now ? 1 : 0
        Behavior on open { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        clip: open < 1
        visible: open > 0
        Loader {
            id: more
            width: parent.width
            active: !!root.now || parent.open > 0
            sourceComponent: Column {
                spacing: 6
                topPadding: 4
                Control { objectName: "profile-name"; width: parent.width; roomy: true; about: ({ key: "name", title: "Name", kind: "text", hint: "" }); value: root.now?.name ?? ""; onChanged: v => { if (root.now) Panels.setProfile(root.now.name, "name", v) } }
                Conds { width: parent.width; conds: root.now?.when ?? []; more: "Comes by itself when…"; onChanged: c => { if (root.now) Panels.setProfile(root.now.name, "when", c) } }
                TextButton { objectName: "profile-remove"; height: 32; width: parent.width; danger: true; size: 10; text: "Remove this profile"; onClicked: { const it = root.now?.name; if (it) Qt.callLater(Panels.removeProfile, it) } }
            }
        }
    }
}
