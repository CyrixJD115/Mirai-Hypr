import QtQuick
import Rt
import ".."

// One shortcut. New keys for it are recorded right below.
Item {
    id: root
    property var win
    required property string key
    required property string name
    required property string does
    required property var caps
    required property bool twice
    required property bool mouse
    property bool open: false
    property bool later: false
    readonly property int tall: 38
    readonly property Item line: root   // what lights up when it was looked for
    readonly property alias more: fold.height
    signal record()
    signal closed()
    height: tall + fold.height
    // With its name, so that whoever listens knows whose keys these are.
    Accessible.role: Accessible.ListItem
    Accessible.name: name + ": " + (caps.join(" + ") || "not set")
    function light() { glow.restart() }
    property real pulse: 0
    SequentialAnimation { id: glow; PropertyAction { target: root; property: "pulse"; value: 1 } PauseAnimation { duration: Look.motion ? 0 : 2400 } NumberAnimation { target: root; property: "pulse"; to: 0; duration: Look.motion ? 2400 : 0; easing.type: Easing.InOutCubic } }
    onOpenChanged: if (open) { ear.active = true; ear.item.begin() }

    HoverHandler { id: over }
    Rectangle {
        anchors { fill: parent; margins: 1 }
        radius: Look.round(12)
        color: Look.fade(root.twice ? Look.danger : Look.accent, Math.max(0.2 * root.pulse, root.open ? 0.05 : over.hovered ? 0.045 : 0))
        border { width: 1; color: Look.fade(Look.accent, Math.max(root.pulse, root.open ? 0.25 : 0)) }
        Behavior on color { enabled: !glow.running; ColorAnimation { duration: Look.quick } }
        Behavior on border.color { enabled: !glow.running; ColorAnimation { duration: Look.quick } }
    }
    // There are many of them: what is further down comes when there is time for it.
    Loader {
        width: parent.width; height: root.tall
        asynchronous: root.later
        sourceComponent: Item {
            Words {
                id: title
                x: 14; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - keys.width - 34 - (twice.visible ? twice.width + 10 : 0))
                elide: Text.ElideRight
                text: root.name; font.pixelSize: 14; color: root.twice ? Look.danger : Look.fg
                Behavior on color { ColorAnimation { duration: Look.slow } }
            }
            Words { id: twice; visible: root.twice; anchors { left: title.right; leftMargin: 10; verticalCenter: parent.verticalCenter } text: "used twice"; color: Look.danger; font.pixelSize: 11 }
            Row {
                id: keys
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 4
                Item {
                    width: Math.max(set.width, none.width) + 8; height: root.tall
                    Keycaps { id: set; visible: root.caps.length > 0; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } caps: root.caps; lit: root.open; tone: root.twice ? Look.danger : Look.accent }
                    Words { id: none; visible: !root.caps.length; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: "not set"; color: Look.fade(Look.dim, 0.7); font.pixelSize: 12 }
                    HoverHandler { enabled: !root.mouse; cursorShape: Qt.PointingHandCursor }
                    TapHandler { enabled: !root.mouse; onTapped: root.record() }
                }
                Press {
                    objectName: "change " + root.name
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !root.mouse; opacity: root.mouse ? 0 : 1
                    glyph: "\u{F03EB}"; hint: "Other keys"; Accessible.name: "Other keys for " + root.name
                    onClicked: root.record()
                }
                Press {
                    objectName: "remove " + root.name
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "\u{F0A7A}"; tone: hot ? "danger" : "quiet"; hint: "Remove it"; Accessible.name: "Remove " + root.name
                    onClicked: { const w = root.win; w.ask("keys.remove", root.key).then(name => { if (name) w.say(`Removed “${name}”.`, false, true) }) }
                }
            }
        }
    }
    Fold {
        id: fold
        y: root.tall
        shown: root.open
        onVisibleChanged: if (!visible) ear.active = false
        Loader {
            id: ear
            active: false
            x: 14; width: parent.width - 28
            sourceComponent: Item {
                implicitHeight: recorder.height + 14
                function begin() { recorder.begin() }
                Recorder {
                    id: recorder
                    width: parent.width
                    win: root.win; wants: root.key; what: root.does
                    onGone: root.closed()
                    onKeep: keys => { root.closed(); root.win.ask("keys.give", [root.key, keys]) }
                }
            }
        }
    }
}
