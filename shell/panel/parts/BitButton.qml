import QtQuick
import qs.core

// A thing to press in a part. Light comes up from the panel's inner edge while
// it is pointed at, and stays while it is on.
Item {
    id: root
    required property var host
    property string symbol
    property real size: 18
    property bool on: false
    property bool alarm: false
    property color tone: Theme.neon
    property string tip
    property int buttons: Qt.LeftButton
    readonly property alias pointed: area.containsMouse
    readonly property alias pressed: area.pressed
    default property alias content: inside.data
    signal act(int button)
    implicitWidth: Math.round(size * 1.6); implicitHeight: implicitWidth
    Accessible.role: Accessible.Button
    Accessible.name: tip
    Accessible.onPressAction: act(Qt.LeftButton)
    readonly property color ink: alarm ? Theme.rose : tone
    property real lit: on ? 1 : pointed ? 0.6 : 0
    Behavior on lit { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
    Rectangle {
        radius: Style.between(0, 10)
        anchors.fill: parent
        opacity: root.lit
        gradient: Gradient {
            orientation: root.host.vertical ? Gradient.Horizontal : Gradient.Vertical
            GradientStop { position: root.host.far ? 1 : 0; color: Qt.alpha(root.ink, 0.04) }
            GradientStop { position: root.host.far ? 0 : 1; color: Qt.alpha(root.ink, 0.3) }
        }
    }
    Rectangle { // grows from its middle
        readonly property real long: (root.host.vertical ? root.height : root.width) * root.lit
        readonly property real thin: 2
        width: root.host.vertical ? thin : long; height: root.host.vertical ? long : thin
        x: root.host.vertical ? (root.host.far ? 0 : root.width - thin) : (root.width - long) / 2
        y: root.host.vertical ? (root.height - long) / 2 : root.host.far ? 0 : root.height - thin
        color: root.ink
    }
    Item {
        id: inside
        anchors.fill: parent
        scale: area.pressed ? 0.88 : 1
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
        BitSign { anchors.centerIn: parent; symbol: root.symbol; size: root.size; shown: root.symbol !== ""; fill: root.on ? 1 : 0; color: root.alarm ? Theme.rose : root.on || root.pointed ? root.tone : Theme.fg }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: root.buttons
        cursorShape: Qt.PointingHandCursor
        onEntered: Sounds.play("hover")
        onClicked: event => { Sounds.play("press"); root.act(event.button) }
    }
    BitTip { target: root; host: root.host; text: root.tip; wanted: root.pointed && root.tip !== "" && !root.pressed }
}
