import QtQuick
import Quickshell.Hyprland
import qs.core
import qs.panel
import qs.parts as Mirai

// Opens a panel of its own out of this one. What is in it is a panel like any
// other, `within` this part: see Panels.inside. It is edited like any other, too.
BitPart {
    id: root
    readonly property string key: me.id + "@" + host.screenName
    readonly property bool open: !!Panels.opened[key]
    readonly property var inside: Panels.inside(me.id)
    readonly property var child: Panels.views[(inside?.id ?? "") + "@" + host.screenName] ?? null
    readonly property bool out: child?.shown ?? false
    readonly property bool over: pointed || (child?.hovered ?? false) || (child?.holding ?? false)
    readonly property string words: opt("words").trim()
    implicitWidth: vertical ? host.thick : line.implicitWidth
    implicitHeight: vertical ? stack.implicitHeight : line.implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: words || "Drawer"
    Accessible.onPressAction: clicked(Qt.LeftButton)

    function put(on) { Panels.openDrawer(me.id, host.screenName, on) }
    onClicked: button => { if (button === Qt.LeftButton) put(!open) }
    onOpenChanged: { entered = over; host.hold(root, open) }
    Component.onDestruction: { host?.hold(root, false); if (open) put(false) }

    // Opened by a key, it waits until one has been there.
    property bool entered: false
    onOverChanged: if (over) { entered = true; leave.stop() } else if (open && entered) leave.restart()
    Timer { id: leave; interval: 420; onTriggered: if (root.open && !root.over && root.opt("closes") === "leave") root.put(false) }
    Timer { interval: 170; running: root.opt("opens") === "hover" && root.pointed && !root.open && !Panels.editing; onTriggered: root.put(true) }
    HyprlandFocusGrab {
        windows: root.child ? [root.child, root.host] : [root.host]
        active: root.open && root.out && root.opt("closes") === "click"
        onCleared: if (!root.child?.holding) root.put(false)
    }

    readonly property color ink: out || pointed ? tone : Theme.fg
    // Points to where it opens, and back once it has.
    component Way: Item {
        implicitWidth: Math.round(9 * root.unit); implicitHeight: implicitWidth
        rotation: ({ top: 0, bottom: 180, left: -90, right: 90 })[root.host.edge] + (root.out ? 180 : 0)
        Behavior on rotation { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        Repeater {
            model: 2
            Rectangle {
                required property int index
                width: parent.width * 0.62; height: 1.5; antialiasing: true
                x: index ? parent.width * 0.4 : 0; y: parent.height / 2
                rotation: index ? -45 : 45; color: root.ink
            }
        }
    }
    Row {
        id: line
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: Math.round(5 * root.unit)
        BitSign { visible: root.opt("symbol") !== ""; anchors.verticalCenter: parent.verticalCenter; symbol: root.opt("symbol"); size: Math.round(Math.min(root.host.thick * 0.6, 20 * root.unit)); color: root.ink; fill: root.out ? 1 : 0 }
        Mirai.Label { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.words; font.pixelSize: root.mid; track: 0.3; color: root.ink }
        Way { anchors.verticalCenter: parent.verticalCenter }
    }
    Column {
        id: stack
        visible: root.vertical
        anchors.centerIn: parent
        spacing: 2
        BitSign { visible: root.opt("symbol") !== ""; anchors.horizontalCenter: parent.horizontalCenter; symbol: root.opt("symbol"); size: Math.round(Math.min(root.host.thick - 8, 20 * root.unit)); color: root.ink; fill: root.out ? 1 : 0 }
        Mirai.Label { visible: text !== ""; anchors.horizontalCenter: parent.horizontalCenter; width: root.host.thick - 6; horizontalAlignment: Text.AlignHCenter; text: root.words; font.pixelSize: root.small; track: 0; color: root.ink }
        Way { anchors.horizontalCenter: parent.horizontalCenter }
    }
    BitTip { target: root; host: root.host; text: root.words || root.inside?.parts.map(q => Panels.kind(q.kind)?.title ?? q.kind).join(", ") || "Empty"; wanted: root.pointed && !root.open }
}
