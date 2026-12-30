import QtQuick
import qs.core
import qs.parts
import qs.panel
import qs.modules.common.widgets

// What is dragged, under the pointer, on whichever screen that is.
Holo {
    id: root
    required property var screenAt
    readonly property var what: Panels.drag
    property var last: null // still there while it fades
    onWhatChanged: if (what) last = { kind: what.kind ?? Panels.part(what.id)?.kind ?? "", x: what.x ?? -999, y: what.y ?? -999 }
    readonly property var about: Panels.kind(last?.kind ?? "")
    readonly property bool lands: !!Panels.drop
    // Unfolds where the pointer is, never in a corner first.
    shown: !!what && what.x !== -1000
    open: 0
    duration: Math.min(200, Motion.panelMs)
    cut: 9; grid: 0; flat: true
    tone: lands || !what ? Theme.amber : Theme.neon
    lit: lands ? 0.8 : 0
    width: row.width + 34; height: 38
    x: Math.round((last?.x ?? 0) - screenAt.x - width / 2)
    y: Math.round((last?.y ?? 0) - screenAt.y - height / 2 + 30)
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 9
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: root.about?.symbol ?? "extension"; iconSize: 18; color: root.tone }
        Label { height: 20; text: root.about?.title ?? ""; font.pixelSize: 12; color: Theme.fg }
    }
}
