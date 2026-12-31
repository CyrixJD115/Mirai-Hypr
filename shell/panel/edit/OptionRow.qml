import QtQuick
import qs.core
import qs.parts
import qs.menu
import qs.panel

// One option of a panel or a part. It folds away while it does not count, lights
// up when it was looked for, and a click on its mark puts the default back.
Item {
    id: root
    objectName: "option:" + about.key
    required property var about
    required property var value
    property bool counts: true
    property bool lit: false
    signal changed(var value)
    readonly property bool usual: value === about.default
    property real fold: counts ? 1 : 0
    Behavior on fold { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    implicitHeight: (control.implicitHeight + 6) * fold
    clip: fold < 1
    opacity: fold
    visible: fold > 0
    enabled: counts
    Rectangle {
        radius: Style.between(0, 9)
        anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
        color: Qt.alpha(Theme.amber, root.lit ? 0.16 : 0)
        border { width: 1; color: Qt.alpha(Theme.amber, root.lit ? 0.8 : 0) }
        Behavior on color { ColorAnimation { duration: Theme.slow } }
        Behavior on border.color { ColorAnimation { duration: Theme.slow } }
    }
    Item {
        x: -11; y: 0; width: 18; height: 34
        opacity: root.usual ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Rectangle { anchors.centerIn: parent; width: 5; height: 5; rotation: 45; color: back.containsMouse ? Theme.fg : Theme.amber }
        MouseArea { id: back; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("off"); root.changed(root.about.default) } }
    }
    Control { id: control; x: 12; y: 3; width: parent.width - 12; roomy: true; about: root.about; value: root.value; onChanged: v => root.changed(v) }
}
