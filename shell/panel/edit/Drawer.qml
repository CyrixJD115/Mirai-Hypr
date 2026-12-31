import QtQuick
import Quickshell
import qs.modules.common
import qs.core
import qs.parts
import qs.panel
import qs.modules.common.widgets

// What can be put in panels, the panels there are, and one field that finds all
// of it, and every option of theirs.
Holo {
    id: root
    required property string screenName
    required property point screenAt
    readonly property var results: field.text ? Edit.search(field.text) : []
    property int choice: 0
    property var rested: null
    onResultsChanged: choice = Math.max(0, Math.min(choice, results.length - 1))
    function find(text) { field.forceActiveFocus(); if (text) { field.text += text; field.cursorPosition = field.text.length } else field.selectAll() }
    function take(r) {
        if (!r) return
        Sounds.play("press")
        field.clear()
        Edit.leaveField()
        Qt.callLater(r.run)
    }
    open: 0; cut: 18; body: 0.985; sound: "panel"
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: Edit.leaveField(); onWheel: e => e.accepted = true }

    component Kept: Column { // parts that are kept under a name
        id: kept
        property string title
        property bool own
        readonly property var parts: Own.saved.filter(m => m.own === own)
        visible: parts.length > 0
        width: all.width
        spacing: 5
        Title { width: parent.width; text: kept.title }
        Grid {
            columns: 2
            spacing: 5
            Repeater {
                model: ScriptModel { objectProp: "name"; values: kept.parts }
                PartTile { required property var modelData; width: (all.width - 5) / 2; at: root.screenAt; own: modelData.name; mine: modelData.own; broken: modelData.broken ?? ""; set: modelData.placed; about: ({ name: "made", title: modelData.title, help: modelData.help, symbol: modelData.symbol || "construction" }) }
            }
        }
    }

    Item {
        id: head
        x: 18; y: 12; width: parent.width - 30; height: 34
        Title { width: 90; height: 34; text: "Edit" }
        Row {
            anchors.right: parent.right
            Glyph { implicitWidth: 34; implicitHeight: 34; symbol: "undo"; size: 18; enabled: Panels.canUndo; onClicked: Panels.undo() }
            Glyph { implicitWidth: 34; implicitHeight: 34; symbol: "redo"; size: 18; enabled: Panels.canRedo; onClicked: Panels.redo() }
            TextButton { height: 34; pad: 8; objectName: "undo-all"; text: "Undo all"; size: 10; enabled: Panels.canUndo; onClicked: Panels.undoAll() }
            TextButton { height: 34; pad: 8; objectName: "done"; text: "Done"; size: 10; on: true; onClicked: Panels.editing = false }
        }
    }
    Rectangle {
        id: search
        radius: Style.between(0, 11)
        objectName: "search"
        x: 16; y: 52; width: parent.width - 32; height: 36
        color: Qt.alpha(Theme.neon, field.activeFocus ? 0.09 : 0.04)
        border { width: 1; color: Qt.alpha(Theme.neon, field.activeFocus ? 0.85 : 0.25) }
        MaterialSymbol { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 18; color: Theme.neon }
        TextInput {
            id: field
            anchors { fill: parent; leftMargin: 36; rightMargin: 10 }
            verticalAlignment: TextInput.AlignVCenter; selectByMouse: true; clip: true
            color: Theme.fg; font { family: Appearance.font.family.main; pixelSize: 13 }
            onTextChanged: root.choice = 0
            Label { anchors.fill: parent; visible: !field.text; text: "Find a part or a setting"; track: 0.2; font.pixelSize: 12 }
            Keys.onPressed: e => {
                const ctrl = e.modifiers & Qt.ControlModifier
                e.accepted = true
                if (e.key === Qt.Key_Escape) { if (text) clear(); else Edit.leaveField() }
                else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && root.results.length)) root.choice = Math.min(root.results.length - 1, root.choice + 1)
                else if (e.key === Qt.Key_Up || (e.key === Qt.Key_Backtab && root.results.length)) root.choice = Math.max(0, root.choice - 1)
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.take(root.results[root.choice])
                // Its own steps back only while something is typed.
                else if (ctrl && (e.key === Qt.Key_Z || e.key === Qt.Key_Y) && !text) Edit.key(e)
                else if (ctrl && e.key === Qt.Key_F) selectAll()
                else e.accepted = false
            }
        }
    }
    Item { // why something was not done
        id: said
        x: 16; y: search.y + search.height; width: parent.width - 32
        height: Panels.problem ? why.implicitHeight + 16 : 0
        clip: true
        Behavior on height { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        property string text: ""
        Connections { target: Panels; function onProblemChanged() { if (Panels.problem) said.text = Panels.problem } }
        Component.onCompleted: text = Panels.problem
        Rectangle { x: 0; y: 10; width: 2; height: parent.height - 12; color: Theme.rose }
        Label { id: why; x: 10; y: 10; width: parent.width - 10; wrapMode: Text.Wrap; text: said.text; track: 0.2; color: Theme.rose; font.pixelSize: 12 }
    }

    Item {
        id: middle
        x: 0; y: said.y + said.height + 10
        width: parent.width; height: root.height - y - 16
        property real found: field.text ? 1 : 0
        Behavior on found { NumberAnimation { duration: Theme.fast * 1.5; easing.type: Easing.OutCubic } }

        ListView { // what was found
            id: hits
            anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
            opacity: middle.found; visible: opacity > 0; enabled: middle.found === 1
            transform: Translate { y: (1 - middle.found) * 14 }
            clip: true; boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { objectProp: "key"; values: root.results }
            currentIndex: root.choice
            highlightFollowsCurrentItem: false
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Item {
                id: hit
                objectName: "hit:" + index
                required property var modelData
                required property int index
                readonly property bool chosen: root.choice === index
                width: hits.width; height: 46
                Rectangle {
                    radius: Style.between(0, 8)
                    y: 2; height: parent.height - 4; width: hit.chosen ? parent.width : 0
                    color: Qt.alpha(Theme.neon, 0.13)
                    Rectangle { width: 3; height: parent.height; visible: parent.width > 3; color: Theme.neon }
                    Behavior on width { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
                }
                MaterialSymbol { x: 12; anchors.verticalCenter: parent.verticalCenter; text: hit.modelData.symbol; iconSize: 19; color: hit.chosen ? Theme.neon : Theme.dim }
                Label { x: 42; y: 7; width: parent.width - 50; height: 17; text: hit.modelData.label; color: Theme.fg; font.pixelSize: 12; track: 0.2 }
                Label { x: 42; y: 24; width: parent.width - 50; height: 15; text: hit.modelData.about; font.pixelSize: 10; track: 0.2 }
                MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor;
                    // The list may come to a pointer that rests: that points at nothing.
                    onPositionChanged: e => {
                        const p = mapToItem(null, e.x, e.y)
                        if (root.rested && (p.x !== root.rested.x || p.y !== root.rested.y)) root.choice = hit.index
                        root.rested = p
                    }
                    onClicked: root.take(hit.modelData)
                }
            }
            Label { visible: root.results.length === 0; width: parent.width; height: 40; text: "Nothing has that name"; track: 0.2 }
        }

        Flickable {
            id: long
            anchors.fill: parent
            opacity: 1 - middle.found; visible: opacity > 0; enabled: middle.found === 0
            contentHeight: all.height + 6
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: all
                x: 16; width: long.width - 32
                spacing: 14
                Profiles { width: parent.width }
                Column { // the panels
                    width: parent.width
                    spacing: 4
                    Title { width: parent.width; text: "Panels"; side: String(Panels.layout.panels.length) }
                    Repeater {
                        model: ScriptModel { values: Edit.tree(Panels.layout, "") }
                        Item {
                            id: one
                            objectName: "panel:" + modelData
                            required property string modelData
                            readonly property var it: Panels.panel(modelData)
                            readonly property bool on: Panels.editPanel === modelData
                            width: all.width; height: 38 * grown
                            property real grown: 0
                            clip: grown < 1
                            Component.onCompleted: grown = 1
                            Behavior on grown { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                            Rectangle { radius: Style.between(0, 8); anchors.fill: parent; color: Qt.alpha(Theme.amber, one.on ? 0.1 : line.containsMouse ? 0.05 : 0); border { width: 1; color: Qt.alpha(Theme.amber, one.on ? 0.6 : 0) } Behavior on color { ColorAnimation { duration: Theme.fast } } }
                            MouseArea { id: line; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("press"); Panels.picked = ""; Edit.choose(one.modelData, "") } }
                            readonly property int deep: Panels.depthOf(modelData)
                            Item { // which edge
                                x: 10 + one.deep * 12; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 16
                                readonly property string edge: one.it ? Panels.panelOpt(one.it, "edge") : "top"
                                readonly property bool tall: edge === "left" || edge === "right"
                                Rectangle { radius: Style.between(0, 4); anchors.fill: parent; color: "transparent"; border { width: 1; color: Qt.alpha(Theme.fg, 0.4) } }
                                Rectangle { width: parent.tall ? 4 : parent.width; height: parent.tall ? parent.height : 4; x: parent.edge === "right" ? parent.width - width : 0; y: parent.edge === "bottom" ? parent.height - height : 0; color: one.on ? Theme.amber : Theme.neon; Behavior on x { NumberAnimation { duration: Theme.fast } } Behavior on y { NumberAnimation { duration: Theme.fast } } }
                            }
                            Label { x: 44 + one.deep * 12; y: 4; width: parent.width - 116 - one.deep * 12; height: 16; text: one.it?.name ?? ""; color: Theme.fg; font.pixelSize: 12; track: 0.2 }
                            Label { x: 44 + one.deep * 12; y: 20; width: parent.width - 116 - one.deep * 12; height: 13; font.pixelSize: 9; track: 0.2; text: { Panels.views; const s = Edit.screensOf(one.modelData); if (one.it?.within) return "In " + (Panels.panel(Panels.home(one.it.within))?.name ?? ""); return s.length ? s.join(", ") : "On no screen now" } }
                            Row {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                Glyph { implicitWidth: 34; implicitHeight: 34; symbol: "content_copy"; size: 15; onClicked: Edit.copy(one.modelData) }
                                Glyph { objectName: "remove:" + one.modelData; implicitWidth: 34; implicitHeight: 34; symbol: "delete"; size: 15; danger: true; onClicked: Qt.callLater(Edit.drop, one.modelData) }
                            }
                        }
                    }
                    Flow {
                        width: parent.width
                        topPadding: 4
                        spacing: 5
                        Repeater {
                            model: Edit.presets
                            Rectangle {
                                id: preset
                                radius: Style.between(0, 9)
                                objectName: "new:" + modelData.name
                                required property var modelData
                                width: words.implicitWidth + 40; height: 32
                                color: Qt.alpha(Theme.neon, make.pressed ? 0.2 : make.containsMouse ? 0.12 : 0.03)
                                border { width: 1; color: Qt.alpha(Theme.neon, make.containsMouse ? 0.7 : 0.25) }
                                Behavior on color { ColorAnimation { duration: Theme.fast } }
                                MaterialSymbol { x: 8; anchors.verticalCenter: parent.verticalCenter; text: "add"; iconSize: 16; color: Theme.neon }
                                Label { id: words; x: 28; height: parent.height; text: preset.modelData.name; color: Theme.fg; track: 0.3 }
                                MouseArea { id: make; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play("on"); Qt.callLater(Edit.make, preset.modelData) } }
                            }
                        }
                    }
                }
                Kept { title: "Your own"; own: true }
                Repeater { // the parts
                    model: Array.from(new Set((Panels.catalog?.parts ?? []).map(k => k.category)))
                    Column {
                        id: group
                        required property string modelData
                        width: all.width
                        spacing: 5
                        Title { width: parent.width; text: group.modelData }
                        Grid {
                            columns: 2
                            spacing: 5
                            Repeater {
                                model: Panels.catalog.parts.filter(k => k.category === group.modelData)
                                PartTile { required property var modelData; width: (all.width - 5) / 2; about: modelData; at: root.screenAt }
                            }
                        }
                    }
                }
                Kept { title: "Ready-made"; own: false }
            }
        }
        Rectangle {
            radius: Style.between(0, 1)
            visible: long.visible && long.contentHeight > long.height + 1
            opacity: long.opacity
            x: parent.width - 8; width: 2
            y: long.visibleArea.yPosition * long.height; height: long.visibleArea.heightRatio * long.height
            color: Qt.alpha(Theme.neon, 0.5)
        }
    }
}
