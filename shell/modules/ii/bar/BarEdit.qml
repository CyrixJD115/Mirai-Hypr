import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.parts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.widgets as W

// While the bar is edited: a panel along it that pushes the windows aside, with
// what is not in the bar, its shape, and the options of the part one clicked.
Scope {
    id: root
    readonly property var bar: Config.options.bar
    readonly property var here: Quickshell.screens.find(s => s.name === BarLayout.screen) ?? Quickshell.screens[0]
    readonly property var part: BarLayout.picked ? BarLayout.find(BarLayout.picked) : null

    component Choice: Row { // a word, and what there is to choose from
        id: choice
        property alias text: word.text
        property var of: [] // [value, words]
        property var now
        signal chosen(var value)
        height: 26
        Label { id: word; width: 92; height: 26 }
        Repeater {
            model: choice.of
            TextButton { required property var modelData; pad: 7; height: 26; size: 10; text: modelData[1]; on: JSON.stringify(choice.now) === JSON.stringify(modelData[0]); onClicked: choice.chosen(modelData[0]) }
        }
    }
    component Amount: Row {
        id: amount
        property alias text: word.text
        property string unit: ""
        property real from: 0
        property real to: 100
        property real step: 1
        property real now: 0
        signal chosen(real value)
        height: 26
        Label { id: word; width: 92; height: 26 }
        Slide { x: 99; width: 150; height: 26; value: (amount.now - amount.from) / (amount.to - amount.from); onMoved: v => amount.chosen(Math.round((amount.from + v * (amount.to - amount.from)) / amount.step) * amount.step) }
        Label { width: 62; height: 26; leftPadding: 12; text: amount.now + amount.unit }
    }
    component Part: Column {
        property alias title: head.text
        property alias side: head.side
        default property alias rows: list.children
        spacing: 6
        Title { id: head; width: parent.width }
        Column { id: list; width: parent.width }
    }

    PanelWindow {
        id: panel
        readonly property bool upright: root.bar.vertical
        screen: root.here
        anchors { top: upright || !root.bar.bottom; bottom: upright || root.bar.bottom; left: !upright || !root.bar.bottom; right: !upright || root.bar.bottom }
        implicitWidth: 372
        implicitHeight: Math.min(all.implicitHeight + 34, (screen?.height ?? 1080) / 2)
        color: "transparent"
        WlrLayershell.namespace: "furarchy-panel"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        // Where on the bar this place of the panel is, if the pointer is over the bar.
        function onBar(x, y) {
            const strip = BarLayout.strips[BarLayout.screen];
            const over = upright ? (root.bar.bottom ? x > width : x < 0) : (root.bar.bottom ? y > height : y < 0);
            if (!strip || !over) return null;
            return Qt.point(x - (upright ? 0 : BarLayout.lead(width)), y - (upright ? BarLayout.lead(height) : 0));
        }

        Holo {
            anchors { fill: parent; margins: 6 }
            unfold: true; cut: 18; body: 0.985; sound: "panel"; flat: !panel.upright
            focus: true
            Keys.onPressed: e => {
                const one = BarLayout.picked;
                e.accepted = true;
                if (e.key === Qt.Key_Escape) BarLayout.editing = false;
                else if (e.key === Qt.Key_Z && (e.modifiers & Qt.ControlModifier)) BarLayout.undo();
                else if (one && (e.key === Qt.Key_Left || e.key === Qt.Key_Up)) BarLayout.step(one, -1);
                else if (one && (e.key === Qt.Key_Right || e.key === Qt.Key_Down)) BarLayout.step(one, 1);
                else if (one && e.key === Qt.Key_Delete) BarLayout.away(one);
                else e.accepted = false;
            }
            Flickable {
                anchors { fill: parent; margins: 11 }
                contentHeight: all.implicitHeight; clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: all
                    width: parent.width
                    spacing: 10
                    Item {
                        width: parent.width; height: 28
                        Label { height: 28; width: parent.width - tools.width; text: panel.upright ? "EDIT THE BAR" : "EDIT THE BAR   ·   Drag parts in the bar, or into it from here. Click one for its options"; track: 1.5; color: Theme.neon }
                        Row {
                            id: tools
                            anchors.right: parent.right
                            TextButton { text: "Undo"; enabled: BarLayout.steps.length > 0; onClicked: BarLayout.undo() }
                            TextButton { visible: !panel.upright; text: "Undo all"; enabled: BarLayout.steps.length > 0; onClicked: BarLayout.undoAll() }
                            TextButton { visible: !panel.upright; text: "Usual order"; onClicked: BarLayout.reset() }
                            TextButton { visible: !panel.upright; text: "Widgets"; onClicked: { BarLayout.editing = false; W.Widgets.editing = true } }
                            TextButton { text: "Done"; on: true; onClicked: BarLayout.editing = false }
                        }
                    }
                    Flow {
                        width: parent.width
                        spacing: 26
                        Part {
                            width: 330
                            title: "Parts"; side: "Click or drag"
                            Flow {
                                width: parent.width
                                spacing: 5
                                Repeater {
                                    model: ScriptModel { values: BarLayout.spare(BarLayout.screen).map(p => p.name) }
                                    Rectangle {
                                        id: chip
                                        required property string modelData
                                        readonly property var one: BarLayout.find(modelData)
                                        width: 106; height: 30
                                        opacity: grip.dragging ? 0.4 : 1
                                        color: Qt.alpha(Theme.neon, grip.containsMouse ? 0.12 : 0.03)
                                        border { width: 1; color: Qt.alpha(Theme.neon, grip.containsMouse ? 0.6 : 0.2) }
                                        MaterialSymbol { x: 8; anchors.verticalCenter: parent.verticalCenter; text: chip.one?.icon ?? ""; iconSize: 16; color: Theme.neon }
                                        Label { x: 30; width: parent.width - 34; height: parent.height; text: chip.one?.title ?? ""; track: 0.3; color: Theme.fg }
                                        MouseArea {
                                            id: grip
                                            property point from
                                            property bool dragging: false
                                            anchors.fill: parent
                                            hoverEnabled: true; preventStealing: true
                                            cursorShape: dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                            onEntered: Sounds.play("hover")
                                            onPressed: e => from = Qt.point(e.x, e.y)
                                            onPositionChanged: e => {
                                                if (!pressed) return;
                                                if (!dragging && Math.hypot(e.x - from.x, e.y - from.y) > 6) { dragging = true; BarLayout.grab(BarLayout.fresh(chip.modelData), BarLayout.screen) }
                                                if (!dragging) return;
                                                const p = mapToItem(null, e.x, e.y), on = panel.onBar(p.x, p.y);
                                                if (on) BarLayout.strips[BarLayout.screen].dragTo(on);
                                                else BarLayout.drop = null;
                                            }
                                            onReleased: {
                                                const was = dragging;
                                                dragging = false;
                                                if (was) BarLayout.land();
                                                else { Sounds.play("on"); Qt.callLater(BarLayout.add, chip.modelData) }
                                            }
                                            onCanceled: { dragging = false; BarLayout.letGo() }
                                        }
                                    }
                                }
                            }
                        }
                        Part {
                            readonly property var gone: BarLayout.strips[BarLayout.screen]?.crowded ?? []
                            visible: gone.length > 0
                            width: 330
                            title: "No room"
                            Label { width: parent.width; wrapMode: Text.Wrap; topPadding: 6; text: parent.parent.gone.map(n => BarLayout.find(n).title).join(", ") + ". Put something else away, or make the bar longer." }
                        }
                        Part {
                            width: 330
                            title: "Place"
                            Choice { text: "Edge"; of: BarLayout.places.map(p => [p[0], p[0]]); now: BarLayout.places.find(p => BarLayout.isAt(p))?.[0]; onChosen: v => BarLayout.putAt(BarLayout.places.find(p => p[0] === v)) }
                            Amount { text: "Length"; from: 40; to: 100; step: 1; unit: " %"; now: root.bar.length; onChosen: v => root.bar.length = v }
                            Choice { visible: !BarLayout.whole; text: "Sits at the"; of: [["start", "Start"], ["center", "Middle"], ["end", "End"]]; now: root.bar.align; onChosen: v => root.bar.align = v }
                            Amount { text: "Thickness"; from: 32; to: 72; step: 2; unit: " px"; now: root.bar.thickness; onChosen: v => root.bar.thickness = v }
                            Choice { text: "Sidebars"; of: [[false, "Usual"], [true, "Swapped"]]; now: root.bar.swapSides; onChosen: v => root.bar.swapSides = v }
                        }
                        Part {
                            width: 330
                            title: "Look"
                            Choice { text: "Shape"; of: [[0, "Hug"], [1, "Floating"], [2, "Plain"]]; now: root.bar.cornerStyle; onChosen: v => root.bar.cornerStyle = v }
                            Choice { text: "Background"; of: [[true, "On"], [false, "Off"]]; now: root.bar.showBackground; onChosen: v => root.bar.showBackground = v }
                            Amount { visible: root.bar.showBackground; text: "Strength"; step: 5; unit: " %"; now: root.bar.opacity; onChosen: v => root.bar.opacity = v }
                            Choice { text: "Groups"; of: [[false, "Framed"], [true, "Bare"]]; now: root.bar.borderless; onChosen: v => root.bar.borderless = v }
                            Amount { visible: !panel.upright; text: "Room"; to: 60; step: 2; unit: " px"; now: root.bar.gap; onChosen: v => root.bar.gap = v }
                        }
                        Part {
                            width: 330
                            title: "When and where"
                            Choice { text: "Seen"; of: BarLayout.ways.slice(0, 2); now: BarLayout.way; onChosen: v => BarLayout.setWay(v) }
                            Choice { text: ""; of: BarLayout.ways.slice(2); now: BarLayout.way; onChosen: v => BarLayout.setWay(v) }
                            Row {
                                visible: Quickshell.screens.length > 1
                                height: 26
                                Label { width: 92; height: 26; text: "Screens" }
                                Repeater {
                                    model: Quickshell.screens
                                    TextButton { required property var modelData; pad: 7; height: 26; size: 10; text: modelData.name; on: BarLayout.isOnScreen(modelData.name); onClicked: BarLayout.putOnScreen(modelData.name, !on) }
                                }
                            }
                            Choice { visible: Quickshell.screens.length > 1 || now; text: "Order here"; of: [[false, "As elsewhere"], [true, "Its own"]]; now: BarLayout.ownOf(BarLayout.screen) !== null; onChosen: v => BarLayout.setOwn(BarLayout.screen, v) }
                        }
                        Part {
                            visible: root.part !== null
                            width: 330
                            title: root.part?.title ?? ""; side: "Arrows move it · Del"
                            Repeater {
                                model: root.part?.options ?? []
                                Loader {
                                    id: option
                                    required property var modelData
                                    readonly property var now: BarLayout.read(modelData.path)
                                    sourceComponent: modelData.of ? several : modelData.to ? number : yes
                                    Component { id: several; Choice { text: option.modelData.text; of: option.modelData.of; now: option.now; onChosen: v => BarLayout.write(option.modelData.path, v) } }
                                    Component { id: number; Amount { text: option.modelData.text; from: option.modelData.from; to: option.modelData.to; step: option.modelData.step; unit: option.modelData.unit ?? ""; now: option.now; onChosen: v => BarLayout.write(option.modelData.path, v) } }
                                    Component { id: yes; TextButton { pad: 0; height: 26; size: 10; align: Text.AlignLeft; text: (on ? "◆  " : "◇  ") + option.modelData.text; on: option.now === true; onClicked: BarLayout.write(option.modelData.path, !on) } }
                                }
                            }
                            TextButton { pad: 0; height: 26; size: 10; danger: true; text: "Put it away"; onClicked: Qt.callLater(BarLayout.away, BarLayout.picked) }
                        }
                    }
                    Row { // no room for these at the top of a narrow one
                        visible: panel.upright
                        TextButton { text: "Undo all"; enabled: BarLayout.steps.length > 0; onClicked: BarLayout.undoAll() }
                        TextButton { text: "Usual order"; onClicked: BarLayout.reset() }
                        TextButton { text: "Widgets"; onClicked: { BarLayout.editing = false; W.Widgets.editing = true } }
                    }
                }
            }
        }
    }

    PanelWindow { // around the desktop, which has moved over
        id: frame
        screen: root.here
        anchors { top: true; bottom: true; left: true; right: true }
        exclusiveZone: 0
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "furarchy-frame"
        Item {
            anchors { fill: parent; margins: 3 }
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }
            Rectangle { anchors.fill: parent; color: "transparent"; border { width: 1; color: Qt.alpha(Theme.neon, 0.3) } }
            Repeater {
                model: 4
                Item {
                    required property int index
                    readonly property bool far: index % 2 === 1
                    readonly property bool low: index > 1
                    x: far ? parent.width : 0; y: low ? parent.height : 0
                    Rectangle { x: parent.far ? -width : 0; y: parent.low ? -height : 0; width: 34; height: 3; color: Theme.amber }
                    Rectangle { x: parent.far ? -width : 0; y: parent.low ? -height : 0; width: 3; height: 34; color: Theme.amber }
                }
            }
        }
    }
}
