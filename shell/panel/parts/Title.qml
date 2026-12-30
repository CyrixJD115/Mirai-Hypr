import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.parts as Mirai
import qs.services

// The window one works in: its app and its title. On a screen that is not in
// use, the largest window there.
BitPart {
    id: root
    readonly property var monitor: Hyprland.monitorFor(host.screen)
    readonly property int workspace: monitor?.activeWorkspace?.id ?? 1
    readonly property var active: ToplevelManager.activeToplevel
    readonly property bool here: HyprlandData.activeWorkspace?.monitor === host.screenName && (active?.activated ?? false)
    readonly property var largest: HyprlandData.biggestWindowForWorkspace(workspace)
    readonly property bool used: !!largest || here
    readonly property string appId: !largest ? "" : here ? active.appId : largest.class
    readonly property string app: !largest ? "Desktop" : (DesktopEntries.heuristicLookup(appId)?.name || appId)
    readonly property string title: (!largest ? "" : here ? active.title : largest.title) || "Workspace " + workspace
    readonly property string about: appId + (here ? active.HyprlandToplevel?.address ?? "" : largest?.address ?? "") + workspace
    readonly property bool named: opt("app")
    readonly property bool two: named && host.thick >= 34 * host.textScale
    readonly property real most: Math.min(opt("most"), room)
    readonly property real along: Math.min(most, Math.ceil(two ? Math.max(name.wide, words.wide) : words.wide + (named ? name.wide + 10 : 0)) + 2)
    implicitWidth: vertical ? lines.height : along
    implicitHeight: vertical ? along : lines.height
    Accessible.role: Accessible.StaticText
    Accessible.name: app + ", " + title
    onClicked: button => { if (button === Qt.LeftButton) ask() }
    Item { // on its side in an upright panel, read from the screen's inside
        id: lines
        anchors.centerIn: parent
        width: root.along; height: root.two ? name.height + words.height - 2 : Math.max(name.height, words.height)
        rotation: root.vertical ? (root.host.far ? 90 : -90) : 0
        BitSwap {
            id: name
            visible: root.named
            y: root.two ? 0 : (parent.height - height) / 2
            width: root.two ? parent.width : Math.min(implicitWidth, parent.width * 0.4)
            text: root.app; size: root.two ? root.small : root.mid; track: 0.8; color: root.tone; moving: root.awake
        }
        BitSwap {
            id: words
            x: root.two || !root.named ? 0 : name.width + 10
            y: root.two ? name.height - 2 : (parent.height - height) / 2
            width: parent.width - x
            text: root.title; about: root.about; size: root.mid; color: Theme.fg; moving: root.awake
        }
    }
    BitTip { target: root; host: root.host; text: root.app + "\n" + root.title; wanted: root.curious && words.wide > words.width + 1 }
}
