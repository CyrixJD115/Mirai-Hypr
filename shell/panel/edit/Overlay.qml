import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.menu
import qs.panel

// One screen while the panels are edited. Clicks pass except on what is drawn.
PanelWindow {
    id: root
    required property var modelData
    readonly property string name: modelData.name
    readonly property bool here: Panels.editScreen === name || (!Quickshell.screens.some(s => s.name === Panels.editScreen) && modelData === Quickshell.screens[0])
    readonly property bool busy: !!Panels.drag || !!Edit.carried
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "furarchy-panel-edit"
    // The menu has the keys while it is open.
    WlrLayershell.keyboardFocus: here && Menus.rows.length === 0 ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region {
        Region { item: root.here ? drawer : null }
        Region { item: root.here && card.shown ? card : null }
        Region { item: root.here && !root.busy && ruler.shown ? ruler : null }
        Region { item: tools.shown ? tools : null }
    }

    FocusScope {
        id: keys
        Component.onCompleted: Edit.stages = [...Edit.stages, { screen: root.modelData, item: keys }]
        Component.onDestruction: Edit.stages = Edit.stages.filter(s => s.item !== keys)
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            // What a text field leaves over at its ends is not for the parts.
            const typing = keys.Window.activeFocusItem instanceof TextInput
            if (!typing || (e.modifiers & Qt.ControlModifier) || e.key === Qt.Key_Escape || e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) Edit.key(e)
        }
        Item { id: rest; focus: true }
        Connections {
            target: Edit
            enabled: root.here
            function onFind(text) { drawer.find(text) }
            function onLeaveField() { rest.forceActiveFocus() }
        }

        Loader { // here a panel would go
            anchors.fill: parent
            active: root.here || !!Edit.carried
            sourceComponent: Landing { screenName: root.name }
        }
        Ruler {
            id: ruler
            objectName: "ruler"
            screenName: root.name
            shown: root.here && !!frame && !root.busy
        }
        Card {
            id: card
            objectName: "card"
            screenName: root.name
            fromLeft: root.here && !Edit.rightSide ? drawer.x + drawer.width : 0
            fromRight: root.here && Edit.rightSide ? parent.width - drawer.x : 0
            shown: root.here && !!Edit.frame && !root.busy
        }
        Drawer {
            id: drawer
            objectName: "drawer"
            screenName: root.name
            screenAt: Qt.point(root.modelData.x, root.modelData.y)
            // The ruler goes on past it.
            readonly property string by: Edit.panel ? Panels.panelOpt(Edit.panel, "edge") : ""
            property real above: Edit.inset(root.name, "top") + (by === "top" ? 32 : 0)
            property real below: Edit.inset(root.name, "bottom") + (by === "bottom" ? 32 : 0)
            Behavior on above { enabled: drawer.open > 0.6; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            Behavior on below { enabled: drawer.open > 0.6; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            y: above
            width: Edit.wide
            height: parent.height - above - below
            x: Edit.rightSide ? parent.width - width - Edit.inset(root.name, "right") : Edit.inset(root.name, "left")
            shown: root.here
        }
        HoverBar { id: tools; objectName: "tools"; screenName: root.name; at: Qt.point(root.modelData.x, root.modelData.y) }
        Ghost { objectName: "ghost"; screenAt: root.modelData }
    }
}
