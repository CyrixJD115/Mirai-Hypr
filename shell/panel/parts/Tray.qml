import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.core
import qs.parts as Mirai
import qs.services

// Programs that run in the background. Those not kept in view are behind an arrow.
BitPart {
    id: root
    ownInput: true
    readonly property real size: Math.round(Math.min(host.thick - 12, 18 * unit))
    readonly property real step: size + Math.round(8 * Math.min(1.5, unit))
    readonly property var front: opt("open") ? [...TrayService.pinnedItems, ...TrayService.unpinnedItems] : TrayService.pinnedItems
    readonly property var folded: opt("open") ? [] : TrayService.unpinnedItems
    // In a deep panel they stand in more than one row.
    readonly property int across: Math.max(1, Math.floor((host.thick - 4) / step))
    readonly property int ranks: Math.min(across, Math.max(1, Math.floor(Math.sqrt(front.length * 1.5))))
    wanted: front.length + folded.length > 0
    readonly property real side: Math.max(0, ((vertical ? width : height) - ranks * step) / 2) // to the middle
    readonly property real arrow: step * more.there * 0.86
    readonly property real along: grid.along + arrow
    implicitWidth: vertical ? ranks * step : along
    implicitHeight: vertical ? along : ranks * step

    component Program: BitButton {
        id: program
        property var slot: ({ key: "", item: null, leaving: false })
        readonly property var item: slot.item
        property string art: ""
        readonly property string wish: {
            if (!item) return "";
            // An icon name this system lacks would show as a pink checkerboard.
            const name = item.icon.match(/^image:\/\/icon\/([^?]+)$/)?.[1];
            return !name || Quickshell.iconPath(name, true) !== "" ? item.icon : Quickshell.iconPath(item.id, "application-x-executable");
        }
        onWishChanged: if (wish) art = wish
        Component.onCompleted: if (wish) art = wish
        host: root.host
        tone: item?.status === Status.NeedsAttention ? Theme.amber : root.tone
        on: item?.status === Status.NeedsAttention
        buttons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        tip: item ? TrayService.getTooltipForItem(item) : ""
        function menu() {
            const from = root.host.contentItem === program.Window.contentItem ? program : more, p = from.mapToItem(null, from.width / 2, from.height / 2);
            BitTrayMenu.open(root.host, root.host.toScreen(p.x, p.y), item);
        }
        onAct: button => {
            if (!item) return;
            if (button === Qt.RightButton || (button === Qt.LeftButton && item.onlyMenu)) { if (item.hasMenu) menu() }
            else if (button === Qt.MiddleButton) item.secondaryActivate();
            else item.activate();
        }
        Mirai.HoloIcon {
            anchors.centerIn: parent
            width: root.size; height: root.size; implicitSize: root.size
            source: program.art; monochrome: root.opt("mono"); tint: Theme.fg
            lit: program.pointed ? 1 : 0
        }
        WheelHandler { onWheel: event => program.item?.scroll(event.angleDelta.y || event.angleDelta.x, event.angleDelta.y === 0) }
    }

    BitButton {
        id: more
        property real there: root.folded.length > 0 ? 1 : 0
        Behavior on there { NumberAnimation { duration: Theme.slow; easing.type: Easing.InOutCubic } }
        host: root.host; tone: root.tone
        visible: there > 0.01; opacity: there
        x: 0; y: 0
        width: root.vertical ? root.width : root.arrow; height: root.vertical ? root.arrow : root.height
        on: box.open
        onAct: root.asked = !root.asked
        BitSign {
            anchors.centerIn: parent
            symbol: "expand_more"; size: root.size; color: box.open || more.pointed ? root.tone : Theme.fg
            readonly property real toward: ({ top: 0, bottom: 180, left: -90, right: 90 })[root.host.edge]
            rotation: toward + (box.open ? 180 : 0)
            Behavior on rotation { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        }
        Rectangle { // one of them wants something
            visible: root.folded.some(i => i.status === Status.NeedsAttention)
            anchors { right: parent.right; top: parent.top; margins: 3 }
            width: 5; height: 5; rotation: 45; color: Theme.amber
        }
    }
    BitStay { id: shown; values: root.front; key: "id" }
    Item {
        id: grid
        x: root.vertical ? root.side : root.arrow; y: root.vertical ? root.arrow : root.side
        // Each takes the room it has grown to.
        readonly property var places: {
            const at = [], ends = [];
            for (let r = 0; r < root.ranks; r++) ends.push(0);
            for (let i = 0; i < programs.count; i++) { const r = i % root.ranks, grown = programs.itemAt(i)?.grown ?? 0; at.push([ends[r], r]); ends[r] += root.step * grown }
            return { at: at, along: Math.max(...ends) };
        }
        readonly property real along: places.along
        Repeater {
            id: programs
            model: ScriptModel { objectProp: "key"; values: shown.slots }
            Program {
                required property var modelData
                required property int index
                slot: modelData
                property bool ready: false
                property real grown: ready && !modelData.leaving ? 1 : 0
                Component.onCompleted: ready = true
                Behavior on grown { enabled: shown.settled; NumberAnimation { duration: Theme.slow; easing.type: Easing.InOutCubic } }
                onGrownChanged: if (grown === 0 && modelData.leaving) shown.forget(modelData.key)
                readonly property var at: grid.places.at[index] ?? [0, 0]
                opacity: grown; scale: 0.6 + 0.4 * grown
                x: root.vertical ? at[1] * root.step : at[0]; y: root.vertical ? at[0] : at[1] * root.step
                width: root.step; height: root.step
            }
        }
    }
    BitPopup {
        id: box
        target: more; host: root.host; tone: root.tone; wait: 1; margin: 10
        wanted: root.asked && root.folded.length > 0
        onOpenChanged: if (!open) root.asked = false
        Grid {
            columns: Math.ceil(Math.sqrt(root.folded.length))
            spacing: 4
            Repeater {
                model: ScriptModel { values: root.folded }
                Program { required property var modelData; slot: ({ key: modelData.id, item: modelData, leaving: false }); width: 34; height: 34; tip: "" }
            }
        }
    }
}
