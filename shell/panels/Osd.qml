import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.core
import qs.parts
import qs

// Volume and brightness on the charge ring. Never takes a click.
Scope {
    id: root
    property bool shown: false
    property bool armed: false
    property string kind: "volume"
    readonly property real value: kind === "volume" ? (Audio.muted ? 0 : Audio.volume) : Sys.light
    function flash(k) { if (!armed || GlobalStates.sidebarRightOpen) return; kind = k; shown = true; hide.restart() }
    Timer { interval: 2500; running: true; onTriggered: root.armed = true } // ignore start-up values
    Timer { id: hide; interval: Config.options.osd.timeout; onTriggered: root.shown = false }
    Connections { target: Audio; function onVolumeChanged() { root.flash("volume") } function onMutedChanged() { root.flash("volume") } }
    Connections { target: Sys; function onLightChanged() { root.flash("light") } }
    LazyLoader {
        active: root.shown
        PanelWindow {
            screen: Quickshell.screens.find(s => s.name === Ui.focused) ?? null
            anchors.bottom: true
            margins.bottom: 90
            implicitWidth: 150; implicitHeight: 150
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "furarchy-osd"
            Surface {
                anchors.fill: parent
                radius: 75
                unfold: true
                duration: Math.min(220, Motion.panelMs, Config.options.osd.timeout / 3)
                Ring { anchors.fill: parent; anchors.margins: 12; segments: 24; thickness: 4; value: root.value }
                Column {
                    anchors.centerIn: parent
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(root.value * 100); font.pixelSize: 32; font.weight: Font.Light; track: 0; color: Theme.fg }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.kind === "light" ? "LIGHT" : Audio.muted ? "MUTED" : "VOLUME"; font.pixelSize: 9; track: 2 }
                }
            }
        }
    }
}
