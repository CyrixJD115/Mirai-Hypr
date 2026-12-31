import QtQuick
import qs.core
import qs.parts
import qs.panel

// The edge a panel that is dragged along would go to.
Item {
    id: root
    required property string screenName
    readonly property var to: Edit.carried
    readonly property bool on: to?.screen === screenName
    property var last: null
    onToChanged: if (on) last = to
    onOnChanged: if (on) last = to
    readonly property string edge: last?.edge ?? "top"
    readonly property bool tall: edge === "left" || edge === "right"
    readonly property real thick: Math.max(24, last?.thick ?? 40)
    readonly property real part: last?.align ? 0.5 : 1
    readonly property real lead: ({ start: 0, end: 1 })[last?.align ?? ""] ?? 0.5
    Rectangle {
        id: box
        radius: Style.between(0, 12)
        property bool settled: false // it begins where it belongs
        width: root.tall ? root.thick : root.width * root.part
        height: root.tall ? root.height * root.part : root.thick
        x: root.tall ? (root.edge === "right" ? root.width - width : 0) : (root.width - width) * root.lead
        y: root.tall ? (root.height - height) * root.lead : root.edge === "bottom" ? root.height - height : 0
        opacity: root.on ? 1 : 0
        color: Qt.alpha(Theme.amber, 0.12)
        border { width: 1; color: Theme.amber }
        component Move: Behavior { enabled: box.opacity > 0.2; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        Move on x {}
        Move on y {}
        Move on width {}
        Move on height {}
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Label { anchors.centerIn: parent; rotation: root.tall ? -90 : 0; sign: true; text: root.edge; track: 3; color: Theme.amber }
    }
}
