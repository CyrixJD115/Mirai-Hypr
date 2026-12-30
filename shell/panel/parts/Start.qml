import QtQuick
import qs.core
import qs.panel
import qs.parts

// The theme's emblem. It opens the start menu, the launcher or the overview.
Part {
    id: root
    zooms: true
    readonly property real base: Math.round(Math.min(host.icon, Math.max(12, host.thick - Math.max(6, host.thick * 0.14))) * opt("size") / 100)
    readonly property real pitch: base + Math.max(4, Math.round(base * 0.2))
    readonly property real size: base * zoom
    readonly property real margin: (host.thick - base) / 2
    readonly property bool lit: pointer.hovered || menu.open
    implicitWidth: vertical ? host.thick : pitch
    implicitHeight: vertical ? pitch : host.thick
    Accessible.role: Accessible.Button
    Accessible.name: "Start"
    Accessible.onPressAction: press()

    function press() { if (opt("opens") === "menu") menu.toggle(root); else Panels.act(opt("opens"), "", host.screenName) }
    onClicked: button => { if (button === Qt.LeftButton) press(); else { menu.open = false; Panels.act("launcher", "", host.screenName) } }
    StartWindow { id: menu; host: root.host }
    HoverHandler { id: pointer; cursorShape: Qt.PointingHandCursor }

    HoloIcon {
        width: root.size; height: root.size
        x: !root.vertical ? (parent.width - width) / 2 : root.host.far ? parent.width - width - root.margin : root.margin
        y: root.vertical ? (parent.height - height) / 2 : root.host.far ? parent.height - height - root.margin : root.margin
        source: Theme.logo; sourceSize: Qt.size(192, 192); mipmap: true
        lit: root.lit ? 1 : 0
    }
    Trace { // under it while its menu is open
        readonly property real off: Math.max(1, root.margin / 2)
        width: root.size * 0.7; height: 2
        rotation: root.vertical ? 90 : 0
        x: !root.vertical ? (parent.width - width) / 2 : (root.host.far ? parent.width - off : off) - width / 2
        y: root.vertical ? parent.height / 2 : root.host.far ? parent.height - off - 1 : off - 1
        tone: root.tone
        strength: menu.open ? 1 : 0
        Behavior on strength { NumberAnimation { duration: Theme.slow } }
    }
}
