import QtQuick
import qs
import qs.core
import qs.parts as Mirai
import qs.services
import qs.modules.common

// The theme's emblem. It opens the left sidebar, a middle click the launcher.
BitPart {
    id: root
    readonly property real size: Math.round(Math.min(host.thick - 8, 28 * unit))
    property bool ping: false
    wanted: Config.options.policies.ai !== 0 || Config.options.sidebar.translator.enable || Config.options.policies.weeb !== 0
    implicitWidth: size + 6
    implicitHeight: size + 6
    ownInput: true
    onClicked: button => { if (button === Qt.MiddleButton) Ui.toggleLauncher(host.screenName) }
    function finished() { if (!GlobalStates.sidebarLeftOpen) ping = true }
    Connections { target: Ai; function onResponseFinished() { root.finished() } }
    Connections { target: Booru; function onResponseFinished() { root.finished() } }
    Connections { target: GlobalStates; function onSidebarLeftOpenChanged() { root.ping = false } }
    BitButton {
        id: button
        host: root.host
        anchors.centerIn: parent
        width: root.size + 6; height: root.size + 6
        on: GlobalStates.sidebarLeftOpen; tone: root.tone
        tip: GlobalStates.sidebarLeftOpen ? "" : root.ping ? "There is an answer" : "Left sidebar"
        onAct: GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
        Mirai.HoloIcon {
            anchors.centerIn: parent
            width: root.size; height: root.size; implicitSize: root.size
            source: Theme.logo
            lit: button.lit
            scale: 1 + 0.06 * button.lit
        }
        Rectangle {
            visible: scale > 0.01
            scale: root.ping ? 1 : 0
            Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack } }
            anchors { right: parent.right; bottom: parent.bottom; margins: 2 }
            width: Math.round(root.size * 0.28); height: width; rotation: 45; antialiasing: true
            color: Theme.amber
            border { width: 1; color: Theme.bg }
        }
    }
}
