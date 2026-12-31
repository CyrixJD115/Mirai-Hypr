import QtQuick
import ".."

// The four answers for one act. The light goes to the one that was chosen; while that
// is "Auto", a line marks what it amounts to.
Item {
    id: root
    property var chosen: null           // allow, ask, deny, or null: by the trust
    property string bare: "ask"         // what holds without a choice
    signal say(var what)
    readonly property var all: [[null, "Auto"], ["allow", "Allow"], ["ask", "Ask"], ["deny", "Never"]]
    readonly property int at: Math.max(0, all.findIndex(a => a[0] === chosen))
    readonly property real one: 66
    function hue(what) { return what === "allow" ? Look.good : what === "deny" ? Look.danger : Look.tone("amber") }
    implicitWidth: one * 4; implicitHeight: 30
    Rectangle { anchors.fill: parent; radius: Look.round(15); color: "transparent"; border { width: 1; color: Look.fade(Look.line, 0.45) } }
    Rectangle {
        readonly property color tone: root.chosen === null ? Look.accent : root.hue(root.chosen)
        x: root.at * root.one; width: root.one; height: parent.height
        radius: Look.round(15)
        color: Look.fade(tone, 0.14)
        border { width: 1; color: Look.fade(tone, 0.65) }
        Behavior on x { enabled: Look.motion; Lively {} }
        Behavior on color { ColorAnimation { duration: Look.quick } }
        Behavior on border.color { ColorAnimation { duration: Look.quick } }
    }
    Rectangle {
        readonly property int to: root.all.findIndex(a => a[0] === root.bare)
        x: to * root.one + 14; y: parent.height - 5; width: root.one - 28; height: 2; radius: 1
        color: root.hue(root.bare)
        opacity: root.chosen === null ? 0.9 : 0
        Behavior on x { enabled: Look.motion; Lively {} }
        Behavior on opacity { NumberAnimation { duration: Look.quick } }
        Behavior on color { ColorAnimation { duration: Look.quick } }
    }
    Row {
        Repeater {
            model: 4
            Tap {
                id: tap
                required property int index
                readonly property var what: root.all[index][0]
                readonly property bool on: root.at === index
                objectName: root.objectName + " " + root.all[index][1]
                width: root.one; height: root.height
                Accessible.role: Accessible.RadioButton
                Accessible.name: root.all[index][1]
                Accessible.checked: on
                // One stop for Tab; the arrows only look, so that nothing is chosen on the way.
                activeFocusOnTab: on
                Keys.onLeftPressed: parent.children[Math.max(0, index - 1)].forceActiveFocus(Qt.TabFocusReason)
                Keys.onRightPressed: parent.children[Math.min(3, index + 1)].forceActiveFocus(Qt.TabFocusReason)
                onClicked: if (!on) root.say(what)
                Rectangle { anchors.fill: parent; radius: Look.round(15); color: "transparent"; border { width: 1; color: Look.fade(Look.accent, tap.activeFocus ? 0.9 : 0) } }
                Words {
                    anchors.centerIn: parent
                    caps: true; text: root.all[tap.index][1]
                    color: tap.on ? tap.what === null ? Look.accent : root.hue(tap.what) : tap.hot ? Look.fg : Look.dim
                    Behavior on color { ColorAnimation { duration: Look.quick } }
                }
            }
        }
    }
}
