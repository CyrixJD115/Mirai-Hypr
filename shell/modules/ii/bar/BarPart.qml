import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.core
import qs.parts as Mirai
import qs.addons
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.bar.weather
import qs.modules.ii.verticalBar as Vertical

// One part of the bar, whichever it is, and its handle while the bar is edited.
Item {
    id: root
    required property string name
    required property Item bar // has shown() and the drop
    property int zone: 0
    property int shortened: 0
    property bool vertical: false
    property bool island: false // it takes the middle

    readonly property string kind: BarLayout.kind(name)
    readonly property bool on: BarLayout.isOn(name, bar.screenName)
    readonly property bool flexible: kind === "space"
    readonly property bool fits: {
        if (vertical && BarLayout.find(name)?.flat) return false;
        if (island && zone === 1 && ["workspaces", "clock", "battery"].includes(kind)) return false;
        switch (kind) {
        case "codex": case "claude": case "zcode": return Config.options.policies.ai !== 0;
        case "title": case "tray": return shortened === 0;
        case "buttons": return Config.options.bar.verbose && shortened === 0;
        case "media": return vertical || (shortened < 2 && !(Config.options.island.enable && Config.options.island.media));
        case "battery": return shortened < 2 && Battery.available;
        }
        return true;
    }
    readonly property real along: !load.item ? 0 : vertical ? load.item.implicitHeight : kind === "media" ? 200 : load.item.implicitWidth
    readonly property real least: BarLayout.editing ? 30 : 0
    readonly property bool tall: !["codex", "claude", "zcode", "buttons", "weather", "addons"].includes(kind)
    readonly property bool wanted: on && fits && (flexible || along > 0 || BarLayout.editing)
    readonly property bool crowded: bar.crowded.includes(name) // there is no room for it
    // What it takes; the name of the window makes do with less.
    readonly property real size: flexible ? least : kind === "title" ? Math.min(60, along) : Math.max(least, along)
    visible: wanted && !crowded
    onWantedChanged: bar.count()
    onSizeChanged: bar.count()

    implicitWidth: vertical ? Appearance.sizes.baseVerticalBarWidth : Math.max(least, along)
    implicitHeight: vertical ? Math.max(least, along) : Appearance.sizes.baseBarHeight
    Layout.alignment: vertical ? Qt.AlignHCenter : Qt.AlignVCenter
    Layout.fillWidth: !vertical && (flexible || kind === "title")
    Layout.maximumWidth: !vertical && kind === "title" ? implicitWidth : -1
    Layout.fillHeight: vertical && flexible

    Loader {
        id: load
        anchors.centerIn: parent
        active: root.on && root.fits && !root.flexible
        width: root.vertical ? (root.tall ? root.width : implicitWidth) : Math.min(root.width, root.along)
        height: !root.vertical && root.tall ? root.height : implicitHeight
        opacity: root.along < 1 ? 0 : BarLayout.editing ? 0.55 : 1
        sourceComponent: switch (root.kind) {
            case "codex": return codex;
            case "claude": return claude;
            case "zcode": return zcode;
            case "title": return title;
            case "buttons": return buttons;
            case "resources": return root.vertical ? tallResources : resources;
            case "media": return root.vertical ? tallMedia : media;
            case "workspaces": return workspaces;
            case "clock": return root.vertical ? tallClock : clock;
            case "battery": return root.vertical ? tallBattery : battery;
            case "weather": return root.zone === 1 ? weather : ownWeather;
            case "addons": return addons;
            case "tray": return tray;
            case "line": return line;
        }
    }
    Component { id: codex; CodexMeter {} }
    Component { id: claude; CodexMeter { provider: ClaudeUsage } }
    Component { id: zcode; CodexMeter { provider: ZcodeUsage } }
    Component { id: title; ActiveWindow {} }
    Component { id: buttons; UtilButtons {} }
    Component { id: resources; Resources { alwaysShowAllResources: root.shortened === 2 } }
    Component { id: media; Media {} }
    Component { id: workspaces; Workspaces { vertical: root.vertical } }
    Component { id: clock; ClockWidget { showDate: Config.options.bar.verbose && root.shortened < 2 } }
    Component { id: battery; BatteryIndicator {} }
    Component { id: weather; WeatherBar {} }
    Component { id: ownWeather; BarGroup { padding: 12; WeatherBar {} } }
    Component { id: addons; InBar { screen: root.QsWindow.window?.screen } }
    Component { id: tray; SysTray { vertical: root.vertical; invertSide: Config.options.bar.bottom } }
    Component { id: line; Item { implicitWidth: 9; implicitHeight: 9; Rectangle { anchors.centerIn: parent; width: root.vertical ? 18 : 1; height: root.vertical ? 1 : 18; color: Appearance.colors.colOutlineVariant } } }
    Component { id: tallResources; Vertical.Resources {} }
    Component { id: tallMedia; Vertical.VerticalMedia {} }
    Component { id: tallClock; Vertical.VerticalClockWidget {} }
    Component { id: tallBattery; Vertical.BatteryIndicator {} }

    Loader {
        anchors { fill: parent; topMargin: root.vertical ? 1 : 5; bottomMargin: anchors.topMargin; leftMargin: root.vertical ? 5 : 1; rightMargin: anchors.leftMargin }
        active: BarLayout.editing
        z: 5
        sourceComponent: Rectangle {
            readonly property bool held: BarLayout.dragged === root.name && BarLayout.screen === root.bar.screenName
            readonly property bool picked: BarLayout.picked === root.name && BarLayout.screen === root.bar.screenName
            opacity: held ? 0.35 : 1
            color: Qt.alpha(picked ? Theme.amber : Theme.neon, grip.containsMouse || held ? 0.18 : 0.06)
            border { width: 1; color: Qt.alpha(picked ? Theme.amber : Theme.neon, picked || grip.containsMouse || held ? 0.9 : 0.35) }
            MaterialSymbol { anchors.centerIn: parent; visible: root.along < 24; text: BarLayout.find(root.name)?.icon ?? ""; iconSize: 16; color: Theme.dim }
            MouseArea {
                id: grip
                anchors.fill: parent
                hoverEnabled: true; preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                property point from
                onPressed: e => {
                    BarLayout.screen = root.bar.screenName;
                    from = Qt.point(e.x, e.y);
                    if (e.button === Qt.MiddleButton) Qt.callLater(BarLayout.away, root.name);
                    else if (e.button === Qt.RightButton) root.bar.menuAt(mapToItem(root.bar, e.x, e.y));
                }
                onPositionChanged: e => {
                    if (!(pressedButtons & Qt.LeftButton)) return;
                    if (!held && Math.hypot(e.x - from.x, e.y - from.y) > 6) BarLayout.grab(root.name, root.bar.screenName);
                    if (held) root.bar.dragTo(mapToItem(root.bar, e.x, e.y));
                }
                onReleased: e => {
                    if (held) BarLayout.land();
                    else if (e.button === Qt.LeftButton) BarLayout.picked = picked ? "" : root.name;
                }
                onCanceled: BarLayout.letGo()
            }
            Rectangle {
                anchors { top: parent.top; right: parent.right }
                visible: grip.containsMouse || off.containsMouse
                width: 15; height: 15; color: Theme.ink
                border { width: 1; color: Theme.rose }
                MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 11; color: Theme.rose }
                MouseArea { id: off; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(BarLayout.away, root.name) }
            }
        }
    }
}
