import QtQuick
import qs.core
import qs.parts as Mirai
import qs.services as II
import qs.modules.common
import qs.modules.common.widgets

// The weather of one place; a click goes to the next, a middle click looks again.
BitPart {
    id: root
    readonly property var now: II.Weather.data
    readonly property int places: II.Weather.places.length
    readonly property string symbol: Icons.getWeatherIcon(now.wCode) ?? "cloud"
    readonly property string temp: now.temp.replace(/[CF]$/, "")
    readonly property bool named: !vertical && opt("city") && now.city !== ""
    wanted: places > 0
    implicitWidth: vertical ? tall.implicitWidth : wide.implicitWidth
    implicitHeight: vertical ? tall.implicitHeight : wide.implicitHeight
    function step(by) { if (places > 1) Config.options.bar.weather.selected = (II.Weather.current + by + places) % places }
    onClicked: button => { if (button === Qt.LeftButton) { step(1); ask() } else II.Weather.getData() }
    onScrolled: up => step(up ? -1 : 1)
    Row {
        id: wide
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: Math.round(6 * root.unit)
        BitSign { anchors.verticalCenter: parent.verticalCenter; symbol: root.symbol; size: Math.round(20 * root.unit); color: root.tone }
        BitRoll { visible: !both.visible; anchors.verticalCenter: parent.verticalCenter; text: root.temp; size: root.mid; moving: root.awake }
        Column {
            id: both
            visible: root.named && root.deep
            anchors.verticalCenter: parent.verticalCenter
            spacing: -2
            BitRoll { text: root.temp; size: root.mid; moving: root.awake }
            BitSwap { width: Math.min(implicitWidth, 130 * root.unit); text: root.now.city; size: root.small; color: Theme.dim; moving: root.awake }
        }
        BitSwap { visible: root.named && !root.deep; width: Math.min(implicitWidth, 130 * root.unit); anchors.verticalCenter: parent.verticalCenter; text: root.now.city; size: root.small; color: Theme.dim; moving: root.awake }
    }
    Column {
        id: tall
        visible: root.vertical
        anchors.centerIn: parent
        spacing: 1
        BitSign { anchors.horizontalCenter: parent.horizontalCenter; symbol: root.symbol; size: Math.round(Math.min(root.host.thick - 10, 22 * root.unit)); color: root.tone }
        BitRoll { anchors.horizontalCenter: parent.horizontalCenter; text: root.temp; size: Math.min(root.mid, root.host.thick / 3); moving: root.awake }
        Mirai.Label { visible: root.opt("city") && root.host.thick >= 60; width: root.host.thick - 8; horizontalAlignment: Text.AlignHCenter; anchors.horizontalCenter: parent.horizontalCenter; text: root.now.city; track: 0; font.pixelSize: root.small; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9 }
    }
    BitPopup {
        target: root; wanted: root.curious && root.wanted; tone: root.tone
        Column {
            spacing: 8
            Repeater { model: II.Weather.all; Mirai.WeatherRow { required property var modelData; required property int index; place: modelData; chosen: index === II.Weather.current } }
            Mirai.Trace { width: 330; tone: root.tone }
            Grid {
                columns: 2; columnSpacing: 20
                Repeater {
                    model: [["thermostat", "Feels like", "tempFeelsLike"], ["wb_sunny", "UV index", "uv"], ["air", "Wind", "wind"], ["rainy_light", "Rain", "precip"], ["humidity_low", "Humidity", "humidity"], ["visibility", "Sight", "visib"], ["readiness_score", "Pressure", "press"], ["wb_twilight", "Sunrise", "sunrise"], ["bedtime", "Sunset", "sunset"], ["update", "Looked", "lastRefresh"]]
                    BitLine { required property var modelData; width: 155; symbol: modelData[0]; text: modelData[1]; tone: root.tone; value: (modelData[2] === "wind" ? root.now.windDir + " " : "") + root.now[modelData[2]] }
                }
            }
        }
    }
}
