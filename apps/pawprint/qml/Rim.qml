import QtQuick
import "../den"

// Round what is filmed, on one screen, and never in it. Before it begins: the count.
Item {
    id: root
    property Filming reel
    property var screen
    readonly property var r: reel.place
    readonly property bool touched: r !== null && r.x < screen.x + screen.w && screen.x < r.x + r.w && r.y < screen.y + screen.h && screen.y < r.y + r.h
    readonly property bool whole: r !== null && r.w >= screen.w && r.h >= screen.h
    property real a: touched && !reel.working ? 1 : 0
    Behavior on a { NumberAnimation { duration: Look.slow } }
    Reticle {
        visible: root.r !== null && !root.whole && opacity > 0
        opacity: root.a
        x: (root.r?.x ?? 0) - root.screen.x - 3; y: (root.r?.y ?? 0) - root.screen.y - 3
        width: (root.r?.w ?? 0) + 6; height: (root.r?.h ?? 0) + 6
        tone: root.reel.hold ? Look.tone("amber") : root.reel.counting ? Look.accent : Look.danger
        Behavior on tone { ColorAnimation { duration: Look.slow } }
        strong: 0.9
    }
    // In the middle of it, on the screen that has the middle.
    readonly property point middle: Qt.point((r?.x ?? 0) + (r?.w ?? 0) / 2 - screen.x, (r?.y ?? 0) + (r?.h ?? 0) / 2 - screen.y)
    Item {
        visible: root.reel.counting && root.middle.x >= 0 && root.middle.x < root.screen.w && root.middle.y >= 0 && root.middle.y < root.screen.h
        x: root.middle.x - 70; y: root.middle.y - 70; width: 140; height: 140
        Frame {
            anchors.fill: parent; solid: 0.86
            Small {
                id: number
                anchors.centerIn: parent
                text: root.reel.count; mono: true; px: 72; font.weight: Font.Light; color: Look.accent
                // Each second comes in, and goes with it.
                onTextChanged: if (Look.motion) beat.restart()
                SequentialAnimation { id: beat; ParallelAnimation { NumberAnimation { target: number; property: "scale"; from: 1.5; to: 1; duration: Look.slow; easing.type: Easing.OutCubic } NumberAnimation { target: number; property: "opacity"; from: 0; to: 1; duration: Look.quick } } }
            }
        }
    }
}
