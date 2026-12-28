import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II
import qs.modules.common
import qs.modules.common.widgets

Base {
    id: root
    readonly property var p: II.Weather.all[Math.min(opt("place"), II.Weather.all.length) - 1] ?? null
    implicitWidth: opt("all") ? 330 : one.width; implicitHeight: opt("all") ? list.height : one.height
    Row {
        id: one
        visible: !root.opt("all") && !!root.p
        spacing: 20
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: Icons.getWeatherIcon(root.p?.wCode) ?? "cloud"; iconSize: 74; color: root.tone }
        Column {
            Label { text: root.p?.temp ?? ""; font.pixelSize: 46; font.weight: Font.ExtraLight; track: 0; color: Theme.fg }
            Label { text: (root.p?.city ?? "").toUpperCase(); track: 2; color: root.tone }
            Label { text: root.p?.ready ? root.p.description + "   " + root.p.low + " " + root.p.high : "waiting…"; track: 0 }
        }
    }
    Column { id: list; visible: root.opt("all"); spacing: 6; Repeater { model: root.opt("all") ? II.Weather.all : []; WeatherRow { required property var modelData; required property int index; place: modelData; chosen: index === II.Weather.current } } }
}
