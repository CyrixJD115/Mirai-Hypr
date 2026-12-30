import QtQuick
import qs.core
import qs.parts as Mirai
import qs.services as II

// Only where there is one.
BitPart {
    id: root
    readonly property var b: II.Battery
    readonly property color ink: b.isCharging ? Theme.mint : tone
    wanted: b.available
    implicitWidth: gauge.implicitWidth
    implicitHeight: gauge.implicitHeight
    onClicked: button => { if (button === Qt.LeftButton) ask() }
    function words(s) { const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60); return (h ? h + " h " : "") + m + " min" }
    BitGauge {
        id: gauge
        anchors.centerIn: parent
        symbol: root.b.isCharging ? "bolt" : root.b.isLow ? "battery_alert" : "battery_android_full"
        value: Math.round(root.b.percentage * 100) / 100
        alarm: root.b.isLowAndNotCharging
        tone: root.ink
        vertical: root.vertical; moving: root.awake
        size: Math.round(Math.min(root.host.thick - 8, 22 * root.unit)); letters: root.vertical ? root.small : root.mid
    }
    BitPopup {
        target: root; wanted: root.curious && root.wanted; tone: root.ink
        Column {
            spacing: 4
            Mirai.Title { width: 230; text: "Battery"; side: Math.round(root.b.percentage * 100) + "%"; tone: root.ink }
            BitLine { readonly property real span: root.b.isCharging ? root.b.timeToFull : root.b.timeToEmpty; visible: span > 0 && root.b.energyRate > 0.01; width: 230; symbol: "schedule"; tone: root.ink; text: root.b.isCharging ? "Full in" : "Empty in"; value: root.words(span) }
            BitLine { visible: root.b.energyRate > 0; width: 230; symbol: "bolt"; tone: root.ink; text: root.b.isCharging ? "Charging" : "Using"; value: root.b.energyRate.toFixed(1) + " W" }
            BitLine { visible: root.b.health > 0; width: 230; symbol: "heart_check"; tone: root.ink; text: "Health"; value: Math.round(root.b.health) + "%" }
        }
    }
}
