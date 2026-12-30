import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts as Mirai
import qs.services
import qs.modules.common
import qs.modules.common.models

// The workspaces of this screen in groups. What is in use lies on a sheet of
// light, and a frame glides to the one that is open.
BitPart {
    id: root
    ownInput: true
    readonly property int count: opt("shown")
    readonly property real cell: Math.round(Math.min(host.thick - 6, 26 * unit))
    readonly property bool super_: held && opt("delay") > 0
    property bool held: false
    implicitWidth: vertical ? cell : cell * count
    implicitHeight: vertical ? cell * count : cell
    WorkspaceModel { id: model; monitor: Hyprland.monitorFor(root.host.screen); shownCount: root.count }
    readonly property int current: Math.max(0, (model.activeWorkspace - 1) % count)
    readonly property bool special: model.specialWorkspaceActive && !!model.specialWorkspace
    function name(id) {
        if (opt("digits") === "arabic" || id < 1) return String(id);
        if (opt("digits") === "roman") {
            let out = "", n = id;
            for (const [v, s] of [[100, "C"], [90, "XC"], [50, "L"], [40, "XL"], [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]) while (n >= v) { out += s; n -= v }
            return out;
        }
        const d = "〇一二三四五六七八九", ten = Math.floor(id / 10);
        return id > 99 ? String(id) : (ten ? (ten > 1 ? d[ten] : "") + "十" : "") + (id % 10 ? d[id % 10] : "");
    }
    function go(where) { Hyprland.dispatch(`hl.dsp.focus({ workspace = ${where} })`) }
    onScrolled: up => go(up ? '"r-1"' : '"r+1"')
    onClicked: button => { if (button === Qt.MiddleButton) GlobalStates.overviewOpen = !GlobalStates.overviewOpen }

    Timer { id: hold; interval: Math.max(1, root.opt("delay")); onTriggered: root.held = true }
    Connections {
        target: GlobalStates
        function onSuperDownChanged() { if (GlobalStates.superDown && root.opt("delay") > 0) hold.restart(); else { hold.stop(); root.held = false } }
        function onSuperReleaseMightTriggerChanged() { hold.stop() }
    }

    Item {
        id: all
        anchors.centerIn: parent
        width: root.implicitWidth; height: root.implicitHeight
        opacity: root.special ? 0.25 : 1
        scale: root.special ? 0.94 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }

        Repeater { // in use: neighbours run into each other
            model: root.count
            Item {
                id: sheet
                required property int index
                readonly property bool used: model.occupied[index] ?? false
                readonly property bool next: used && (model.occupied[index + 1] ?? false) && index < root.count - 1
                readonly property bool last: used && index > 0 && (model.occupied[index - 1] ?? false)
                property real there: used ? 1 : 0
                property real a: last ? 0 : 2
                property real b: next ? 0 : 2
                Behavior on there { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on a { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on b { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                readonly property real long: Math.max(0, root.cell - a - b) * there
                x: root.vertical ? 0 : index * root.cell + a + (root.cell - a - b - long) / 2
                y: root.vertical ? index * root.cell + a + (root.cell - a - b - long) / 2 : 0
                width: root.vertical ? root.cell : long; height: root.vertical ? long : root.cell
                opacity: there
                Rectangle {
                    x: root.vertical ? 3 : 0; y: root.vertical ? 0 : 3
                    width: parent.width - 2 * x; height: parent.height - 2 * y
                    color: Qt.alpha(root.tone, 0.1)
                    Rectangle { // towards the desktop
                        width: root.vertical ? 1 : parent.width; height: root.vertical ? parent.height : 1
                        x: root.vertical && !root.host.far ? parent.width - 1 : 0; y: !root.vertical && !root.host.far ? parent.height - 1 : 0
                        color: Qt.alpha(root.tone, 0.4)
                    }
                }
            }
        }
        Item { // the open one; its front end runs ahead
            id: frame
            property real quick: root.current
            property real late: root.current
            Behavior on quick { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
            Behavior on late { NumberAnimation { duration: Theme.slow * 1.2; easing.type: Easing.OutCubic } }
            readonly property real from: Math.min(quick, late) * root.cell + 1
            readonly property real long: (Math.abs(quick - late) + 1) * root.cell - 2
            x: root.vertical ? 1 : from; y: root.vertical ? from : 1
            width: root.vertical ? root.cell - 2 : long; height: root.vertical ? long : root.cell - 2
            Rectangle { anchors.fill: parent; anchors.margins: 1; radius: Settings.o.hologram ? 0 : 7; color: Qt.alpha(root.tone, 0.2) }
            Mirai.Holo { anchors.fill: parent; visible: Settings.o.hologram; cut: root.cell * 0.24; glow: 0.35; grid: 0; body: 0; lit: 1; tone: root.tone }
        }
        Repeater {
            model: root.count
            Item {
                id: one
                required property int index
                readonly property int ws: model.getWorkspaceIdAt(index)
                readonly property bool open: index === root.current
                readonly property bool used: model.occupied[index] ?? false
                readonly property var window: model.biggestWindow[index] ?? null
                readonly property bool icon: root.opt("icons") && !!window
                readonly property bool number: root.super_ || (root.opt("numbers") && !icon)
                x: root.vertical ? 0 : index * root.cell; y: root.vertical ? index * root.cell : 0
                width: root.cell; height: root.cell
                readonly property color ink: open ? Qt.lighter(root.tone, 1.25) : used ? Theme.fg : Theme.dim
                Accessible.role: Accessible.Button
                Accessible.name: "Workspace " + ws
                Accessible.onPressAction: root.go(ws)
                Rectangle { anchors.fill: parent; anchors.margins: 3; color: Qt.alpha(root.tone, 0.16); opacity: area.containsMouse && !one.open ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.fast } } }
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(4, root.cell * (one.open ? 0.24 : 0.17)); height: width; rotation: 45; antialiasing: true
                    color: one.ink
                    scale: one.number || one.icon ? 0 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                }
                Mirai.HoloIcon {
                    id: art
                    // The last one stays until it has faded.
                    property string of_: ""
                    readonly property string wish: one.window ? Quickshell.iconPath(AppSearch.guessIcon(one.window.class), "application-x-executable") : ""
                    onWishChanged: if (wish) of_ = wish
                    Component.onCompleted: of_ = wish
                    readonly property real small: root.super_ ? 0.42 : 0.68
                    implicitSize: Math.round(root.cell * 0.68)
                    width: root.cell * grown; height: width
                    property real grown: one.icon ? small : 0.2
                    Behavior on grown { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    property real corner: root.super_ ? 1 : 0
                    Behavior on corner { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    x: (root.cell - width) * (0.5 + 0.5 * corner); y: x
                    source: of_
                    monochrome: root.opt("mono")
                    tint: one.open ? Qt.lighter(root.tone, 1.25) : Theme.fg
                    lit: area.containsMouse ? 1 : 0
                    visible: opacity > 0
                    opacity: one.icon ? one.open || area.containsMouse ? 1 : 0.8 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                }
                Mirai.Label {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: one.icon ? -root.cell * 0.14 : 0; anchors.verticalCenterOffset: one.icon ? -root.cell * 0.12 : 0
                    text: root.name(one.ws)
                    color: one.ink; track: 0
                    font { pixelSize: Math.round(root.cell * (text.length > 2 ? 0.36 : 0.48)); weight: one.open ? Font.DemiBold : Font.Normal }
                    opacity: one.number ? 1 : 0; scale: one.number ? 1 : 0.6
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                    Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.BackButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: Sounds.play("hover")
                    onClicked: event => { Sounds.play("press"); if (event.button === Qt.BackButton || root.special) Hyprland.dispatch('hl.dsp.workspace.toggle_special("special")'); else root.go(one.ws) }
                }
            }
        }
    }
    Item { // the one that lies above the others
        anchors.centerIn: parent
        opacity: root.special ? 1 : 0
        visible: opacity > 0
        scale: 0.85 + 0.15 * opacity
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        width: root.vertical ? root.cell : Math.min(root.width, aside.implicitWidth + 24); height: root.vertical ? Math.min(root.height, aside.implicitWidth + 24) : root.cell
        Rectangle { anchors.fill: parent; radius: Settings.o.hologram ? 0 : 7; color: Theme.ink; border { width: Settings.o.hologram ? 0 : 1; color: Theme.amber } }
        Mirai.Holo { anchors.fill: parent; visible: Settings.o.hologram; cut: root.cell * 0.24; grid: 0; body: 0; lit: 1; tone: Theme.amber }
        Mirai.Label {
            id: aside
            property string name: ""
            readonly property string now: root.special ? model.specialWorkspaceName : ""
            onNowChanged: if (now) name = now
            Component.onCompleted: name = now
            anchors.centerIn: parent
            rotation: root.vertical ? (root.host.far ? 90 : -90) : 0
            text: (name === "special" ? "Aside" : name).toUpperCase(); track: 1.5; color: Theme.amber; font.pixelSize: root.mid
        }
    }
}
