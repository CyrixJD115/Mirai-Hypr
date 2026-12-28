import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: 266; implicitHeight: col.height
    readonly property int shift: opt("monday") ? 1 : 0
    readonly property date first: new Date(Clock.now.getFullYear(), Clock.now.getMonth(), 1)
    readonly property int lead: (first.getDay() - shift + 7) % 7
    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    Column {
        id: col
        spacing: 10
        Label { text: Qt.formatDate(root.first, "MMMM yyyy").toUpperCase(); track: 3; font.pixelSize: 13; color: root.tone }
        Grid {
            columns: 7
            Repeater { model: 7; Label { required property int index; width: 38; height: 24; horizontalAlignment: Text.AlignHCenter; text: "SMTWTFS"[(index + root.shift) % 7]; font.pixelSize: 10 } }
            Repeater {
                model: root.lead + root.days
                Item {
                    required property int index
                    readonly property int day: index - root.lead + 1
                    readonly property bool today: day === Clock.now.getDate()
                    width: 38; height: 32
                    Rectangle { visible: parent.today; anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: Qt.alpha(root.tone, 0.2); border { width: 1; color: root.tone } }
                    Label { anchors.centerIn: parent; text: parent.day > 0 ? parent.day : ""; track: 0; font.pixelSize: 13; color: parent.today ? root.tone : Theme.fg }
                }
            }
        }
    }
}
