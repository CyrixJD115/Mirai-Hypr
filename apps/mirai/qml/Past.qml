import QtQuick
import Rt

// What was changed, newest first. Any of it can be taken back by itself.
Column {
    id: root
    property var win
    property var all: []
    width: parent.width
    spacing: 12
    function look() { Rt.call("past").then(a => all = a) }
    Component.onCompleted: look()
    readonly property string last: Rt.state.undo ?? ""
    onLastChanged: look()
    function when(at) {
        const s = Date.now() / 1000 - at, d = new Date(at * 1000);
        return s < 60 ? "just now" : s < 3600 ? Math.floor(s / 60) + " min ago" : s < 86400 ? Math.floor(s / 3600) + " h ago" : d.toLocaleDateString(Qt.locale("en_GB"), "d MMM");
    }
    Words { caps: true; text: "What was changed"; color: Look.second }
    ListView {
        width: parent.width; height: Math.min(contentHeight, Math.max(120, root.win.height - 260))
        clip: true; boundsBehavior: Flickable.StopAtBounds
        model: root.all
        delegate: Item {
            id: one
            required property var modelData
            width: ListView.view.width; height: 44
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Look.fade(Look.line, 0.3) }
            Column {
                anchors.verticalCenter: parent.verticalCenter; width: parent.width - 100; spacing: 2
                Words { width: parent.width; elide: Text.ElideRight; text: one.modelData.name }
                Words { width: parent.width; elide: Text.ElideRight; font.pixelSize: 10; color: Look.dim; text: root.when(one.modelData.at) + (one.modelData.was && one.modelData.now ? " · " + one.modelData.was + " → " + one.modelData.now : "") }
            }
            Press { visible: !one.modelData.name.startsWith("Back: "); anchors { right: parent.right; verticalCenter: parent.verticalCenter } words: "Back"; onClicked: root.win.ask("back", [one.modelData.key, one.modelData.at]).then(w => { if (w) root.win.say(w); root.look() }) }
        }
    }
    Words { visible: !root.all.length; text: "Nothing yet."; color: Look.dim }
}
