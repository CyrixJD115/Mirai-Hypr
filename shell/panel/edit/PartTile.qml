import QtQuick
import qs.core
import qs.parts
import qs.panel
import qs.modules.common.widgets

// A kind of part to be dragged into a panel, or clicked into the edited one.
Item {
    id: root
    // One that is kept under a name is a kind and what is set of it.
    property var set: null
    property string own: ""
    property bool mine: false // it can be thrown away
    property string broken: ""
    objectName: own ? "own:" + own : "part:" + about.name
    required property var about
    required property point at // of this screen on the desktop
    readonly property bool branded: ["codex", "claude", "zcode"].includes(about.name)
    readonly property int used: Panels.layout.panels.reduce((n, p) => n + p.parts.filter(q => q.kind === about.name && (!own || q.set.saved === own)).length, 0)
    height: 62
    opacity: area.taken && Panels.drag ? 0.4 : 1
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    Rectangle {
        radius: Style.between(0, 10)
        anchors.fill: parent
        color: Qt.alpha(Theme.neon, area.pressed ? 0.18 : area.containsMouse ? 0.1 : 0.03)
        border { width: 1; color: Qt.alpha(Theme.neon, area.containsMouse ? 0.7 : 0.16) }
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Behavior on border.color { ColorAnimation { duration: Theme.fast } }
    }
    ProviderLogo { visible: root.branded; x: 9; y: 8; brand: root.branded ? root.about.name : "codex"; size: 17 }
    MaterialSymbol { visible: !root.branded; x: 8; y: 7; text: root.about.symbol; iconSize: 19; color: Theme.neon }
    Label { x: 34; y: 7; width: parent.width - 36 - (count.visible ? parent.width - count.x : root.mine ? 26 : 4); height: 19; text: root.about.title; color: Theme.fg; font.pixelSize: 12; track: 0.2 }
    Label { id: count; visible: root.used > 0; anchors { right: parent.right; rightMargin: root.mine ? 30 : 8 } y: 7; height: 19; text: root.used; color: Theme.amber; track: 0 }
    Label { x: 9; y: 28; width: parent.width - 16; height: 30; wrapMode: Text.Wrap; maximumLineCount: 2; verticalAlignment: Text.AlignTop; text: root.broken || (root.about.help ?? ""); color: root.broken ? Theme.rose : Theme.dim; font.pixelSize: 10; track: 0.1 }
    MouseArea {
        id: area
        enabled: !root.broken
        property point from
        property bool taken: false // dragged, until it is let go
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: taken ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onEntered: Sounds.play("hover")
        onPressed: e => {
            from = Qt.point(e.x, e.y); taken = false
            // A finger may scroll the list from here, up and down. A mouse has a wheel for it.
            preventStealing = e.source === Qt.MouseEventNotSynthesized
        }
        onPositionChanged: e => {
            if (!pressed) return
            if (!taken) {
                if (Math.hypot(e.x - from.x, e.y - from.y) <= 6) return
                taken = true; preventStealing = true
                Panels.grab(root.own ? { kind: root.about.name, title: root.about.title, symbol: root.about.symbol, set: JSON.parse(JSON.stringify(root.set)) } : { kind: root.about.name })
            }
            const p = mapToItem(null, e.x, e.y)
            if (Panels.drag) Panels.dragTo(root.at.x + p.x, root.at.y + p.y)
        }
        onReleased: {
            if (!taken) { Sounds.play("on"); Qt.callLater(Edit.add, root.about.name, root.own ? JSON.parse(JSON.stringify(root.set)) : {}) }
            else if (Panels.drag) Panels.land()
            taken = false
        }
        onCanceled: { if (taken && Panels.drag) Panels.letGo(); taken = false }
    }
    Glyph {
        objectName: "forget:" + root.own
        visible: root.mine
        anchors { right: parent.right; rightMargin: 1 }
        y: 1; implicitWidth: 28; implicitHeight: 28; symbol: "delete"; size: 14; danger: true
        onClicked: Own.forget(root.own)
    }
}
