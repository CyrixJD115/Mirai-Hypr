import QtQuick
import Quickshell
import Quickshell.Hyprland

// Our panels unfold by themselves, so Hyprland must not slide them as well.
Scope {
    readonly property bool own: Settings.o.motion && (Style.hologram || Style.reveal !== "fade")
    function tell() { Quickshell.execDetached(["hyprctl", "eval", "hl.layer_rule({ name = 'furarchy-unfolds', match = { namespace = '^(furarchy-|quickshell:).*' }, no_anim = true, enabled = " + own + " })"]) }
    onOwnChanged: tell()
    Component.onCompleted: tell()
    Connections { target: Hyprland; function onRawEvent(event) { if (event.name === "configreloaded") tell() } }
}
