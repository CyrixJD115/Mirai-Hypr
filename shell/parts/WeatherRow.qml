import QtQuick
import qs.core
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// One place on one line: icon, name, today's range, temperature now.
Item {
    id: root
    required property var place
    property bool chosen: false
    property real u: 1
    width: 330 * u; height: 38 * u
    MaterialSymbol { id: icon; anchors.verticalCenter: parent.verticalCenter; fill: 0; text: Icons.getWeatherIcon(root.place.wCode) ?? "cloud"; iconSize: 22 * root.u; color: root.chosen ? Theme.neon : Theme.peri }
    Column {
        anchors { left: icon.right; leftMargin: 12 * root.u; right: range.left; rightMargin: 8 * root.u; verticalCenter: parent.verticalCenter }
        Label { width: parent.width; text: root.place.city.toUpperCase(); track: 1.5; font.pixelSize: 12 * root.u; color: root.chosen ? Theme.neon : Theme.fg }
        Label { width: parent.width; text: [root.place.note, root.place.ready ? root.place.description : "waiting…"].filter(s => s).join(" · "); track: 0; font.pixelSize: 10 * root.u }
    }
    Label { id: range; anchors { right: temp.left; rightMargin: 12 * root.u; verticalCenter: parent.verticalCenter } text: root.place.low + " " + root.place.high; track: 0; font.pixelSize: 10 * root.u }
    Label { id: temp; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 48 * root.u; horizontalAlignment: Text.AlignRight; text: root.place.temp.slice(0, -1); track: 0; font.pixelSize: 19 * root.u; font.weight: Font.Light; color: Theme.fg }
}
