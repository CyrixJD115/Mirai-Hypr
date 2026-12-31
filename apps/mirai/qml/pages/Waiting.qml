import QtQuick
import Rt
import ".."

// Something that takes a while: what it is, moving a little, and a way to stop it.
Row {
    id: root
    property string words: ""
    property bool on: false
    signal stopped()
    spacing: 4
    opacity: on ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Look.quick } }
    Words {
        anchors.verticalCenter: parent.verticalCenter
        text: root.words; color: Look.dim; font.pixelSize: 12
        SequentialAnimation on opacity {
            running: root.on && Look.motion && root.visible; loops: Animation.Infinite; alwaysRunToEnd: true
            NumberAnimation { to: 0.45; duration: Look.slow * 2; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: Look.slow * 2; easing.type: Easing.InOutSine }
        }
    }
    Press { objectName: "stop"; enabled: root.on; words: "Stop"; onClicked: root.stopped() }
}
