import QtQuick
import Rt
import "../den"

// What stands over one screen while something is chosen: handles, words, the glass and the bar.
Item {
    id: root
    property Shade shade
    readonly property MouseArea hand: shade.hand
    readonly property var dark: shade.dark
    readonly property Image picture: shade.picture
    readonly property var win: shade.win
    readonly property Chooser chooser: shade.chooser
    readonly property Studio studio: shade.studio
    readonly property var screen: shade.screen

    Handles {
        readonly property var r: root.chooser.region
        title: "region " + root.screen.name + " "
        visible: r !== null
        room: root.shade
        x: root.shade.x_(r?.x ?? 0); y: root.shade.y_(r?.y ?? 0); width: r?.w ?? 0; height: r?.h ?? 0
        onPressed: (name, x, y, mods) => { root.shade.hold(); root.chooser.press(x + root.screen.x, y + root.screen.y, name, mods) }
        onPulled: (name, x, y, mods) => { root.chooser.over(x + root.screen.x, y + root.screen.y); root.chooser.drag(x + root.screen.x, y + root.screen.y, mods) }
        onReleased: root.chooser.release(0, 0)
    }

    // ---- what it is, and how large ----
    Loader {
        readonly property var p: root.shade.hole
        readonly property bool here: p !== null && root.chooser.now !== null && p.x < root.screen.x + root.screen.w && p.x >= root.screen.x - 0.5 && p.y < root.screen.y + root.screen.h && p.y + p.h > root.screen.y
        active: here
        x: Math.max(8, Math.min(root.width - width - 8, root.dark.l))
        y: root.dark.t - height - 8 > 6 ? root.dark.t - height - 8 : Math.max(8, root.dark.t + 8)
        sourceComponent: Tag { chooser: root.chooser; onFinished: root.shade.hold() }
    }
    Glass {
        id: glass
        readonly property bool shown: root.shade.mine && root.chooser.near && (root.hand.containsMouse || root.chooser.grip !== "") && (!root.chooser.region || root.chooser.grip !== "" && root.chooser.grip !== "move")
        a: shown ? 1 : 0
        Behavior on a { NumberAnimation { duration: glass.shown ? Look.opening * 0.5 : Look.quick } }
        visible: a > 0 && root.shade.mine
        readonly property real mx: root.chooser.px - root.screen.x
        readonly property real my: root.chooser.py - root.screen.y
        x: mx + 26 + width > root.width ? mx - 26 - width : mx + 26
        // Never over the edge, nor behind the bar.
        readonly property bool behind: bar.item !== null && bar.item.visible && x < bar.item.x + bar.item.width && x + width > bar.item.x && my + 26 + height > bar.item.y && my - 26 - height < bar.item.y + bar.item.height
        y: my + 26 + height > root.height || behind && my - 26 - height > 0 ? my - 26 - height : my + 26
        source: root.picture.source
        pixels: Qt.size(root.picture.implicitWidth, root.picture.implicitHeight)
        readonly property real k: root.picture.implicitWidth / Math.max(1, root.screen.w)
        spot: Qt.point(Math.floor(mx * k), Math.floor(my * k))
        color: root.chooser.color
        words: Math.floor(root.chooser.px) + ", " + Math.floor(root.chooser.py)
    }

    Toast { win: root.win; enabled: root.shade.mine; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 48 } }

    // ---- what can be done ----
    Loader {
        id: bar
        // Where most of the region is, or where the pointer is before there is one.
        readonly property bool wanted: {
            const r = root.chooser.region;
            if (!r) return root.screen.focused || root.chooser.still.screens.length === 1;
            const part = s => Math.max(0, Math.min(r.x + r.w, s.x + s.w) - Math.max(r.x, s.x)) * Math.max(0, Math.min(r.y + r.h, s.y + s.h) - Math.max(r.y, s.y));
            return root.chooser.still.screens.reduce((a, b) => part(b) > part(a) ? b : a).name === root.screen.name;
        }
        active: false
        asynchronous: true
        // It goes once it has closed.
        onWantedChanged: if (wanted) active = true; else if (!item || item.a === 0) active = false
        Component.onCompleted: if (wanted) active = true
        Connections { target: bar.item; function onAChanged() { if (bar.item.a === 0 && !bar.wanted) bar.active = false } }
        sourceComponent: Bar {
            win: root.win; chooser: root.chooser; studio: root.studio
            screen: root.screen
            room: Qt.size(root.width, root.height)
            shown: bar.wanted && !root.chooser.dragging && !root.studio.from
        }
    }
}
