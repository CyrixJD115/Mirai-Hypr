import QtQuick
import Rt
import "../den"
import "tools.js" as Tools

// The marks as they lie on the picture, and the hand that draws. `zoom` is how large a
// pixel of the picture is here, and `at` where its corner is.
Item {
    id: root
    property Studio studio
    property real zoom: 1
    property point at
    property real wide: 0           // the picture
    property real tall: 0
    /// Shown, but not to be touched.
    property bool still: false
    /// Marks are seen only in here; their handles everywhere.
    property rect within: Qt.rect(0, 0, width, height)
    property alias hovered: hand.containsMouse
    readonly property point pointer: Qt.point((hand.mouseX - at.x) / zoom, (hand.mouseY - at.y) / zoom)
    function point(x, y) { return { x: (x - at.x) / zoom, y: (y - at.y) / zoom } }

    component Tile: Item {
        id: tile
        property var t: null
        visible: t !== null
        width: root.wide * root.zoom; height: root.tall * root.zoom
        x: root.at.x - root.within.x; y: root.at.y - root.within.y
        Image {
            id: art
            x: (tile.t?.x ?? 0) * root.zoom; y: (tile.t?.y ?? 0) * root.zoom
            width: (tile.t?.w ?? 0) * root.zoom; height: (tile.t?.h ?? 0) * root.zoom
            source: tile.t?.file ? "file://" + tile.t.file : ""
            // At once, or the mark would be gone for a moment. Only very large ones may come later.
            asynchronous: (tile.t?.w ?? 0) * (tile.t?.h ?? 0) > 3e6
            retainWhileLoading: true
            smooth: root.zoom < 2
        }
        Repeater { // where nothing but the darkness is
            model: (tile.t?.around ?? 0) > 0 ? 4 : 0
            Rectangle {
                required property int index
                readonly property real r: art.x + art.width
                readonly property real b: art.y + art.height
                color: "#000000"; opacity: tile.t?.around ?? 0
                x: index === 1 ? r : 0; y: index === 0 ? 0 : index === 3 ? b : art.y
                width: index === 0 || index === 3 ? tile.width : index === 1 ? tile.width - r : art.x
                height: index === 0 ? art.y : index === 3 ? tile.height - b : art.height
            }
        }
    }
    Item {
    id: seen
    clip: true
    x: root.within.x; y: root.within.y; width: root.within.width; height: root.within.height
    Repeater {
        model: Rt.lists.marks ?? null
        Tile {
            required property int key
            required property string file
            required property real around
            required property var model
            readonly property var own: { model.x; model.y; model.w; model.h; return { file: file, x: model.x, y: model.y, w: model.w, h: model.h, around: around } }
            // While it is changed, what it will be. One that is gone from the picture for a moment has no file.
            t: root.studio.shown && root.studio.shown.key === key ? root.studio.shown : own
        }
    }
    Tile { t: root.studio.shown && !root.studio.shown.key ? root.studio.shown : null }
    }

    MouseArea {
        id: hand
        objectName: "hand"
        anchors.fill: parent
        enabled: !root.still
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: root.studio.tool === "select" ? Qt.ArrowCursor : root.studio.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
        onPressed: m => { root.forceActiveFocus(Qt.MouseFocusReason); root.studio.press(root.point(m.x, m.y), 1 / root.zoom, m.modifiers) }
        onPositionChanged: m => { if (pressed) root.studio.drag(root.point(m.x, m.y), 1 / root.zoom, m.modifiers) }
        onReleased: m => root.studio.release(root.point(m.x, m.y), 1 / root.zoom)
        onCanceled: root.studio.cancel()
        onDoubleClicked: m => { if (root.studio.tool === "select") root.studio.retype() }
    }

    // ---- the chosen one ----

    readonly property var hold: (studio.draft && studio.shown ? studio.shown.hold : studio.row?.hold) ?? null
    readonly property var mark: studio.mark
    Item {
        id: frame
        visible: root.hold !== null && root.mark !== null && !root.studio.typing && !root.still && (root.studio.way === "" || root.studio.way !== "draw")
        x: root.at.x + (root.hold?.x ?? 0) * root.zoom; y: root.at.y + (root.hold?.y ?? 0) * root.zoom
        width: (root.hold?.w ?? 0) * root.zoom; height: (root.hold?.h ?? 0) * root.zoom
        rotation: root.hold?.turn ?? 0
        readonly property string tool: root.mark?.tool ?? ""
        readonly property bool ends: tool === "arrow" || tool === "line"
        Rectangle {
            visible: !frame.ends && frame.tool !== "lens"
            anchors { fill: parent; margins: -5 }
            color: "transparent"
            radius: Look.round(4)
            border { width: 1; color: Look.fade(Look.accent, 0.7) }
        }
        Rectangle { // to the handle that turns it
            visible: turner.visible
            x: parent.width / 2 - 0.5; y: -27; width: 1; height: 22; color: Look.fade(Look.accent, 0.7)
        }
        component Grip: Rectangle {
            id: grip
            property string name
            property int shape: Qt.SizeAllCursor
            width: 11; height: 11; radius: name === "turn" ? 6 : Look.round(6)
            color: grab.containsMouse || root.studio.way === name ? Look.accent : Look.ink
            border { width: 1.5; color: Look.accent }
            scale: grab.containsMouse ? 1.25 : 1
            Behavior on scale { enabled: Look.motion; Lively {} }
            MouseArea {
                id: grab
                objectName: "grip " + grip.name
                anchors { fill: parent; margins: -6 }
                hoverEnabled: true; preventStealing: true
                cursorShape: grip.shape
                function there(m) { const q = mapToItem(root, m.x, m.y); return root.point(q.x, q.y) }
                onPressed: m => { root.forceActiveFocus(Qt.MouseFocusReason); root.studio.grab(grip.name, there(m)) }
                onPositionChanged: m => { if (pressed) root.studio.drag(there(m), 1 / root.zoom, m.modifiers) }
                onReleased: m => root.studio.release(there(m), 1 / root.zoom)
            }
        }
        Repeater {
            model: Tools.boxed(frame.tool) ? ["nw", "n", "ne", "e", "se", "s", "sw", "w"] : []
            Grip {
                required property string modelData
                name: modelData
                shape: ["nw", "se"].includes(name) ? Qt.SizeFDiagCursor : ["ne", "sw"].includes(name) ? Qt.SizeBDiagCursor : ["n", "s"].includes(name) ? Qt.SizeVerCursor : Qt.SizeHorCursor
                x: (name.includes("w") ? -5 : name.includes("e") ? frame.width + 5 : frame.width / 2) - width / 2
                y: (name.includes("n") ? -5 : name.includes("s") ? frame.height + 5 : frame.height / 2) - height / 2
            }
        }
        Grip { id: turner; name: "turn"; visible: Tools.turns(frame.tool); x: frame.width / 2 - width / 2; y: -33 }
        Grip { name: "size"; visible: ["text", "stamp", "number"].includes(frame.tool); shape: Qt.SizeFDiagCursor; x: frame.width + 5 - width / 2; y: frame.height + 5 - height / 2 }
        // Those with two ends stand in the picture's own place, whatever the frame does.
        Repeater {
            model: frame.ends || frame.tool === "lens" ? ["a", "b"] : []
            Grip {
                required property string modelData
                readonly property var p: modelData === "a" ? root.mark?.at[0] : root.mark?.at[(root.mark?.at.length ?? 1) - 1]
                name: modelData
                x: ((p?.[0] ?? 0) - (root.hold?.x ?? 0)) * root.zoom - width / 2
                y: ((p?.[1] ?? 0) - (root.hold?.y ?? 0)) * root.zoom - height / 2
            }
        }
        Grip { name: "size"; visible: frame.tool === "lens"; shape: Qt.SizeHorCursor; x: frame.width - width / 2; y: frame.height / 2 - height / 2 }
    }

    // ---- typing: Qt has the cursor, Rust the letters ----

    Item {
        visible: root.studio.typing && !root.still
        readonly property var h: root.studio.shown?.hold ?? null
        readonly property real big: (root.mark?.size ?? 24) * root.zoom
        x: root.at.x + (h?.x ?? root.mark?.at[0][0] ?? 0) * root.zoom; y: root.at.y + (h?.y ?? root.mark?.at[0][1] ?? 0) * root.zoom
        width: Math.max(input.contentWidth, (h?.w ?? 0) * root.zoom); height: Math.max(input.contentHeight, big)
        rotation: h?.turn ?? 0
        Rectangle { anchors { fill: parent; margins: -6 } color: "transparent"; radius: Look.round(6); border { width: 1; color: Look.fade(Look.accent, 0.55) } }
        TextEdit {
            id: input
            objectName: "typing"
            width: Math.max(contentWidth, 4)
            color: "transparent"; selectedTextColor: "transparent"; selectionColor: Look.fade(Look.accent, 0.35)
            font { family: root.mark?.mono ? Look.mono : Look.font; pixelSize: Math.max(1, parent.big); bold: true; kerning: false; preferShaping: false; hintingPreference: Font.PreferNoHinting }
            renderType: Text.QtRendering
            cursorDelegate: Rectangle {
                width: 2; color: Look.accent
                SequentialAnimation on opacity { running: Look.motion && input.activeFocus; loops: Animation.Infinite; PauseAnimation { duration: 500 } NumberAnimation { to: 0; duration: Look.quick } PauseAnimation { duration: 300 } NumberAnimation { to: 1; duration: Look.quick } }
            }
            Accessible.name: "Words on the picture"
            onTextChanged: root.studio.write(text)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) { root.studio.cancel(); root.forceActiveFocus(); event.accepted = true }
                else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) { root.studio.finish(); root.forceActiveFocus(); event.accepted = true }
            }
        }
        Frame {
            anchors { top: parent.bottom; topMargin: 14 }
            small: true; solid: 0.94
            width: how.implicitWidth + 22; height: 27
            Small { id: how; anchors.centerIn: parent; text: "Enter: done · Shift Enter: another line"; color: Look.dim }
        }
    }
    Connections {
        target: root.studio
        enabled: !root.still
        function onTyped() { input.text = root.studio.draft?.words ?? ""; input.cursorPosition = input.length; input.forceActiveFocus() }
    }
}
