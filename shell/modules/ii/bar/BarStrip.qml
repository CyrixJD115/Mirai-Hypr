import qs.core
import qs.parts as Parts
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    // The same on both sides, or the island would not be in the middle.
    readonly property int besideIsland: 200
    readonly property bool hasIsland: Config.options.island.enable && Config.options.island.replaceBarMiddle
        && (Config.options.island.screens === "all" || screen === Quickshell.screens[0]) && BarLayout.holdsIsland(screen?.width ?? 0)
    readonly property real room: (screen?.width ?? 1920) * BarLayout.share
    property real useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= room) ? 2 : (Appearance.sizes.barShortenScreenWidthThreshold >= room) ? 1 : 0

    readonly property var middle: zones[1]
    readonly property int pivot: middle.indexOf("workspaces")
    // Without workspaces there is nothing to go around, unless the island is there.
    readonly property int cut: pivot >= 0 ? pivot : hasIsland ? Math.ceil(middle.length / 2) : -1

    readonly property string screenName: screen?.name ?? ""
    readonly property var zones: BarLayout.zonesOf(screenName)
    onScreenNameChanged: enlist()
    Component.onCompleted: enlist()
    Component.onDestruction: { const all = Object.assign({}, BarLayout.strips); if (all[screenName] === root) { delete all[screenName]; BarLayout.strips = all } }
    function enlist() { if (screenName) BarLayout.strips = Object.assign({}, BarLayout.strips, { [screenName]: root }) }
    // For the parts, while they are dragged.
    function shown() {
        const out = [];
        for (const [row, zone] of [[startParts, 0], [beforeParts, 1], [centreParts, 1], [afterParts, 1], [endParts, 2]])
            for (let i = 0; i < row.count; i++) {
                const part = row.itemAt(i);
                if (!part?.visible) continue;
                const at = part.mapToItem(root, 0, 0).x;
                out.push({ name: part.name, zone: zone, start: at, end: at + part.width });
            }
        return out;
    }
    // Left out for want of room. Counted again once things have settled.
    property var crowded: []
    function count() { Qt.callLater(root.recount) }
    onWidthChanged: count()
    onHasIslandChanged: count()
    function recount() {
        if (width < 1) return;
        const all = BarLayout.tooMany([startParts, beforeParts, centreParts, afterParts, endParts],
            { all: width, ends: 88, gap: 14, pad: 12, between: Config.options.bar.gap, beside: hasIsland ? besideIsland : 0, centre: hasIsland ? 560 : 0 });
        if (all.join() !== crowded.join()) crowded = all;
    }
    function dragTo(point) {
        const half = Math.max(90, middleSection.width / 2);
        BarLayout.drop = BarLayout.place(shown(), point.x, width / 2 - half, width / 2 + half);
    }
    function toggleSide(start) {
        if (start !== BarLayout.swapped) GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        else GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
    }
    function menuAt(point) {
        const at = point.x;
        const on = root.mapToItem(null, point.x, point.y);
        BarLayout.menu(screenName, on.x, Config.options.bar.bottom ? screen.height : root.height, shown().find(p => at >= p.start && at <= p.end)?.name ?? "");
    }
    function pressed(button, start, point) {
        if (button === Qt.RightButton) menuAt(point);
        else if (!BarLayout.editing) toggleSide(start);
    }

    component Part: BarPart {
        required property string modelData
        name: modelData
        bar: root
        shortened: root.useShortenedForm
        island: root.hasIsland
    }

    // Background shadow
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1 && Config.options.bar.floatStyleShadow
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined // The loader's anchors act on this, and this should not have any anchor
            target: barBackground
        }
    }
    // Background
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0 // idk why but +1 is needed
        }
        color: Config.options.bar.showBackground ? Qt.alpha(Appearance.colors.colLayer0, Appearance.colors.colLayer0.a * Config.options.bar.opacity / 100) : "transparent"
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        // A shorter one that hugs the edge is round only on its free side.
        readonly property real free: Config.options.bar.cornerStyle === 0 && !BarLayout.whole ? Appearance.rounding.screenRounding : radius
        bottomLeftRadius: Config.options.bar.bottom ? radius : free
        bottomRightRadius: Config.options.bar.bottom ? radius : free
        topLeftRadius: Config.options.bar.bottom ? free : radius
        topRightRadius: Config.options.bar.bottom ? free : radius
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border
    }

    Parts.Trace {
        anchors { bottom: barBackground.bottom; horizontalCenter: parent.horizontalCenter }
        width: Math.min(900, parent.width * 0.6)
        strength: Ui.focused === root.screen?.name ? 1 : 0
        Behavior on strength { NumberAnimation { duration: Theme.slow } }
    }

    component SideButton: Loader {
        id: side
        property bool start: true
        property bool lit: false
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: start ? Appearance.rounding.screenRounding : 0
        Layout.rightMargin: start ? 0 : Appearance.rounding.screenRounding
        sourceComponent: start !== BarLayout.swapped ? leftButton : rightButton
        Component { id: leftButton; LeftSidebarButton { colBackground: side.lit ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1) } }
        Component { id: rightButton; RightSidebarButton { colBackground: side.lit ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1) } }
    }
    component Group: MouseArea {
        id: group
        property alias parts: row.children
        property bool start: true
        readonly property real wants: row.implicitWidth > 0 ? row.implicitWidth + pill.padding * 2 : 0
        width: wants
        height: Appearance.sizes.baseBarHeight
        anchors.verticalCenter: parent.verticalCenter
        enabled: wants > 0
        opacity: wants > 0 ? 1 : 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: event => root.pressed(event.button, start, mapToItem(root, event.x, event.y))
        BarGroup {
            id: pill
            anchors.fill: parent
            padding: 12
            RowLayout { id: row; Layout.alignment: Qt.AlignVCenter; spacing: 14 }
        }
    }
    component Filler: Item { property int zone; visible: !root.zones[zone].some(n => BarLayout.kind(n) === "space"); Layout.fillWidth: true }

    FocusedScrollMouseArea { // Left side | scroll to change brightness
        id: startArea
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; right: middleSection.left }
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onScrollDown: Brightness.decreaseBrightness()
        onScrollUp: Brightness.increaseBrightness()
        onMovedAway: GlobalStates.osdBrightnessOpen = false
        onPressed: event => root.pressed(event.button, true, mapToItem(root, event.x, event.y))

        ScrollHint {
            reveal: startArea.hovered
            icon: Hyprsunset.gamma === 100 ? "light_mode" : "wb_twilight"
            tooltipText: Translation.tr("Scroll to change brightness")
            side: "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }
        RowLayout {
            anchors { fill: parent; rightMargin: 14 }
            spacing: 10
            SideButton { start: true; lit: startArea.hovered }
            Repeater { id: startParts; model: ScriptModel { values: root.zones[0] } Part { zone: 0 } }
            Filler { zone: 0 }
        }
    }

    Item { // Middle: the workspaces or the island in the very middle, as much room on either side
        id: middleSection
        readonly property int gap: Config.options.bar.gap
        readonly property real side: Math.max(root.hasIsland ? root.besideIsland : 0, beforeGroup.wants, afterGroup.wants)
        anchors { top: parent.top; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        width: centre.width + (side > 0 ? (side + gap) * 2 : 0)

        Group {
            id: beforeGroup
            anchors { right: centre.left; rightMargin: middleSection.gap }
            parts: Repeater { id: beforeParts; model: ScriptModel { values: root.cut < 0 ? [] : root.middle.slice(0, root.cut) } Part { zone: 1 } }
        }
        Item {
            id: centre
            anchors.centerIn: parent
            // Room for the island, which is a window of its own; or the workspaces.
            width: root.hasIsland ? 560 : centreGroup.implicitWidth
            height: parent.height
            BarGroup {
                id: centreGroup
                anchors.centerIn: parent
                padding: root.pivot >= 0 ? 5 : 12
                opacity: centreRow.implicitWidth > 0 ? 1 : 0
                RowLayout {
                    id: centreRow
                    spacing: 14
                    Repeater { id: centreParts; model: ScriptModel { values: root.pivot >= 0 ? ["workspaces"] : root.hasIsland ? [] : root.middle } Part { zone: 1 } }
                }
            }
        }
        Group {
            id: afterGroup
            start: false
            anchors { left: centre.right; leftMargin: middleSection.gap }
            parts: Repeater { id: afterParts; model: ScriptModel { values: root.cut < 0 ? [] : root.middle.slice(root.pivot >= 0 ? root.cut + 1 : root.cut) } Part { zone: 1 } }
        }
    }

    FocusedScrollMouseArea { // Right side | scroll to change volume
        id: endArea
        anchors { top: parent.top; bottom: parent.bottom; left: middleSection.right; right: parent.right }
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onScrollDown: Audio.decrementVolume()
        onScrollUp: Audio.incrementVolume()
        onMovedAway: GlobalStates.osdVolumeOpen = false
        onPressed: event => root.pressed(event.button, false, mapToItem(root, event.x, event.y))

        ScrollHint {
            reveal: endArea.hovered
            icon: "volume_up"
            tooltipText: Translation.tr("Scroll to change volume")
            side: "right"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 14 }
            spacing: 10
            Filler { zone: 2 }
            Repeater { id: endParts; model: ScriptModel { values: root.zones[2] } Part { zone: 2 } }
            SideButton { start: false; lit: endArea.hovered }
        }
    }

    Rectangle { // here it would go
        visible: BarLayout.drop !== null && BarLayout.screen === root.screenName
        x: (BarLayout.drop?.at ?? 0) - 1; width: 2; height: parent.height - 6; y: 3; z: 9
        color: Theme.amber
    }
}
