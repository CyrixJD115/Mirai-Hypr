import qs.core
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.bar as Bar

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)

    readonly property var middle: BarLayout.zones[1]
    readonly property int pivot: middle.indexOf("workspaces")

    Component.onCompleted: BarLayout.content = root
    // For the parts, while they are dragged.
    function shown() {
        const out = [];
        for (const [row, zone] of [[startParts, 0], [beforeParts, 1], [centreParts, 1], [afterParts, 1], [endParts, 2]])
            for (let i = 0; i < row.count; i++) {
                const part = row.itemAt(i);
                if (!part?.visible) continue;
                const at = part.mapToItem(root, 0, 0).y;
                out.push({ name: part.name, zone: zone, start: at, end: at + part.height });
            }
        return out;
    }
    function dragTo(point) {
        const half = Math.max(90, middleSection.height / 2);
        BarLayout.drop = BarLayout.place(shown(), point.y, height / 2 - half, height / 2 + half);
    }
    function toggleSide(start) {
        if (start !== BarLayout.swapped) GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        else GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
    }
    function pressed(button, start) {
        if (button === Qt.RightButton) BarLayout.editing = !BarLayout.editing;
        else if (!BarLayout.editing) toggleSide(start);
    }

    component Part: Bar.BarPart {
        required property string modelData
        name: modelData
        bar: root
        vertical: true
    }

    // Background shadow
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1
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
        color: Config.options.bar.showBackground ? Appearance.colors.colLayer0 : "transparent"
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border
    }

    component SideButton: Loader {
        id: side
        property bool start: true
        property bool lit: false
        readonly property real edge: Appearance.sizes.hyprlandGapsOut + 8
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: start ? edge : 0
        Layout.bottomMargin: start ? 0 : edge
        sourceComponent: start !== BarLayout.swapped ? leftButton : rightButton
        Component { id: leftButton; Bar.LeftSidebarButton { colBackground: side.lit ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1) } }
        Component { id: rightButton; Bar.RightSidebarButton { vertical: true; colBackground: side.lit ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1) } }
    }
    component Filler: Item { property int zone; visible: !BarLayout.zones[zone].some(n => BarLayout.kind(n) === "space"); Layout.fillHeight: true }
    component Group: Bar.BarGroup {
        property alias parts: column.children
        vertical: true
        padding: 8
        opacity: column.implicitHeight > 0 ? 1 : 0
        height: column.implicitHeight > 0 ? implicitHeight : 0
        ColumnLayout { id: column; spacing: 8 }
    }

    FocusedScrollMouseArea { // Top | scroll to change brightness
        id: startArea
        anchors { top: parent.top; left: parent.left; right: parent.right; bottom: middleSection.top }
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onScrollDown: Brightness.decreaseBrightness()
        onScrollUp: Brightness.increaseBrightness()
        onMovedAway: GlobalStates.osdBrightnessOpen = false
        onPressed: event => root.pressed(event.button, true)
        ColumnLayout {
            anchors { fill: parent; bottomMargin: 10 }
            spacing: 10
            SideButton { start: true; lit: startArea.hovered }
            Repeater { id: startParts; model: ScriptModel { values: BarLayout.zones[0] } Part { zone: 0 } }
            Filler { zone: 0 }
        }
    }

    Column { // Middle
        id: middleSection
        anchors.centerIn: parent
        spacing: 4
        Group { parts: Repeater { id: beforeParts; model: ScriptModel { values: root.pivot < 0 ? root.middle : root.middle.slice(0, root.pivot) } Part { zone: 1 } } }
        Group { padding: 6; parts: Repeater { id: centreParts; model: ScriptModel { values: root.pivot < 0 ? [] : ["workspaces"] } Part { zone: 1 } } }
        Group { parts: Repeater { id: afterParts; model: ScriptModel { values: root.pivot < 0 ? [] : root.middle.slice(root.pivot + 1) } Part { zone: 1 } } }
    }

    FocusedScrollMouseArea { // Bottom | scroll to change volume
        id: endArea
        anchors { top: middleSection.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onScrollDown: Audio.decrementVolume()
        onScrollUp: Audio.incrementVolume()
        onMovedAway: GlobalStates.osdVolumeOpen = false
        onPressed: event => root.pressed(event.button, false)
        ColumnLayout {
            anchors { fill: parent; topMargin: 10 }
            spacing: 10
            Filler { zone: 2 }
            Repeater { id: endParts; model: ScriptModel { values: BarLayout.zones[2] } Part { zone: 2 } }
            SideButton { start: false; lit: endArea.hovered }
        }
    }

    Rectangle { // here it would go
        visible: BarLayout.drop !== null
        y: (BarLayout.drop?.at ?? 0) - 1; height: 2; width: parent.width - 6; x: 3; z: 9
        color: Theme.amber
    }
}
