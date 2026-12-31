import QtQuick
import Quickshell
import qs
import qs.core
import qs.parts as Mirai
import qs.services
import qs.modules.common

// The time, here or elsewhere, each clock in its own words.
BitPart {
    id: root
    readonly property string zone: opt("zone").trim()
    readonly property string format: {
        const f = opt("format") || Config.options.time.format;
        return opt("seconds") && !/s/.test(f.replace(/'[^']*'/g, "")) ? f.replace(/m+/, "$&:ss") : f;
    }
    readonly property bool quick: /s/.test(format.replace(/'[^']*'/g, ""))
    readonly property string dateFormat: opt("dateFormat") || Config.options.time.dateFormat
    readonly property var there: BitZones.at(zone, clock.date)
    readonly property bool lost: zone !== "" && BitZones.offsets[zone] === null
    readonly property string time: there ? BitZones.say(there, format) : "--:--"
    readonly property string day: there && opt("date") ? BitZones.say(there, dateFormat) : ""
    readonly property string label: opt("label")
    readonly property string about: [label, day].filter(Boolean).join(" · ")
    implicitWidth: vertical ? stack.implicitWidth : deep ? two.implicitWidth + 4 : one.implicitWidth
    implicitHeight: vertical ? stack.implicitHeight : two.implicitHeight
    Accessible.role: Accessible.Clock
    Accessible.name: time + " " + about

    property string counted: ""
    onZoneChanged: count()
    Component.onCompleted: count()
    Component.onDestruction: BitZones.drop(counted)
    function count() { if (counted === zone) return; BitZones.drop(counted); counted = zone; BitZones.use(zone) }
    SystemClock { id: clock; enabled: root.awake; precision: root.quick ? SystemClock.Seconds : SystemClock.Minutes }

    onClicked: button => { if (button === Qt.LeftButton) ask() }
    property int month: 0 // from this one, while the details are open
    onScrolled: up => { if (details.open) month += up ? -1 : 1 }

    readonly property color ink: lost ? Theme.rose : opt("tone") === "accent" ? Theme.fg : tone
    Column { // one above the other
        id: two
        visible: !root.vertical && root.deep
        anchors.centerIn: parent
        spacing: -Math.round(root.big * 0.16)
        BitRoll { anchors.horizontalCenter: parent.horizontalCenter; text: root.time; size: root.big; color: root.ink; moving: root.awake; quick: root.quick }
        BitSwap { visible: root.about !== ""; anchors.horizontalCenter: parent.horizontalCenter; align: Text.AlignHCenter; text: root.about; size: root.small; track: 0.6; color: root.tone; moving: root.awake }
    }
    Row {
        id: one
        visible: !root.vertical && !root.deep
        anchors.centerIn: parent
        spacing: 7
        BitRoll { anchors.verticalCenter: parent.verticalCenter; text: root.time; size: root.big; color: root.ink; moving: root.awake; quick: root.quick }
        BitSwap { visible: root.about !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.about; size: root.small; color: root.tone; moving: root.awake }
    }
    Column { // hours over minutes, as wide as the panel lets them
        id: stack
        visible: root.vertical
        anchors.centerIn: parent
        readonly property var lines: root.time.split(/[\s:.,]+/).filter(Boolean)
        readonly property var words: root.day.toUpperCase().split(/[\s,/.]+/).filter(Boolean)
        readonly property real room: root.host.thick - 8
        spacing: -Math.round(digits * 0.18)
        readonly property real digits: Math.round(Math.min(room / 1.3, 22 * root.unit))
        Mirai.Label { visible: root.label !== ""; anchors.horizontalCenter: parent.horizontalCenter; width: stack.room; horizontalAlignment: Text.AlignHCenter; text: root.label; font.pixelSize: root.small; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9; track: 0.4; color: root.tone; bottomPadding: 4 }
        Repeater {
            model: stack.lines.length
            BitRoll {
                required property int index
                readonly property string line: stack.lines[index] ?? ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: line; moving: root.awake; quick: root.quick
                size: line.length > 2 || /\D/.test(line) ? root.small : stack.digits
                color: index === 1 && root.ink === Theme.fg ? root.tone : root.ink
            }
        }
        Item { width: 1; height: root.day ? Math.round(stack.digits * 0.36) : 0 }
        Repeater {
            model: stack.words.length
            Mirai.Label {
                required property int index
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, stack.room)
                text: stack.words[index] ?? ""
                font.pixelSize: root.small; track: 0.4
                bottomPadding: Math.round(stack.digits * 0.12)
            }
        }
    }

    BitPopup {
        id: details
        target: root; tone: root.tone
        wanted: root.opt("details") ? root.curious : root.asked
        onGoneChanged: if (gone) root.month = 0
        Column {
            id: more
            spacing: 10
            readonly property var now: root.there ?? BitZones.at("", clock.date)
            readonly property date first: new Date(now.y, now.o + root.month, 1, 12)
            Item {
                width: 7 * 34; height: 40
                Mirai.Label { text: BitZones.say(more.now, "dddd"); font.pixelSize: 11; track: 2; color: root.tone }
                Mirai.Label { y: 16; text: BitZones.say(more.now, "d MMMM yyyy"); font.pixelSize: 17; track: 0; color: Theme.fg }
                Mirai.Label { anchors.right: parent.right; y: 2; text: root.zone ? BitZones.apart(root.zone, clock.date) : "Up " + DateTime.uptime; track: 0 }
            }
            Mirai.Trace { width: parent.width; tone: root.tone }
            Item {
                width: parent.width; height: 24
                BitSwap { anchors.verticalCenter: parent.verticalCenter; text: Qt.locale().toString(more.first, "MMMM yyyy"); color: Theme.fg; size: 12 }
                Mirai.Glyph { anchors.right: later.left; symbol: "chevron_left"; size: 14; onClicked: root.month-- }
                Mirai.Glyph { id: later; anchors.right: parent.right; symbol: "chevron_right"; size: 14; onClicked: root.month++ }
            }
            Grid {
                id: days
                columns: 7
                readonly property int firstDay: Qt.locale().firstDayOfWeek
                readonly property int lead: (more.first.getDay() - firstDay + 7) % 7
                Repeater {
                    model: 7
                    Mirai.Label { required property int index; width: 34; height: 20; horizontalAlignment: Text.AlignHCenter; track: 0; font.pixelSize: 10; text: Qt.locale().standaloneDayName((days.firstDay + index) % 7, Locale.ShortFormat) }
                }
                Repeater {
                    model: 42
                    Item {
                        required property int index
                        readonly property date day: new Date(more.first.getFullYear(), more.first.getMonth(), 1 - days.lead + index, 12)
                        readonly property bool mine: day.getMonth() === more.first.getMonth()
                        readonly property bool today: day.getDate() === more.now.d && day.getMonth() === more.now.o && day.getFullYear() === more.now.y
                        width: 34; height: 25
                        Rectangle { radius: Style.between(0, 9); visible: parent.today; anchors.fill: parent; anchors.margins: 1; color: Qt.alpha(root.tone, 0.2); border { width: 1; color: root.tone } }
                        Mirai.Label { anchors.centerIn: parent; text: parent.day.getDate(); track: 0; font.pixelSize: 12; color: parent.today ? root.tone : Theme.fg; opacity: parent.mine ? 1 : 0.28 }
                    }
                }
            }
            Column { // the clocks of other places
                readonly property var others: BitZones.zones.filter(z => z !== root.zone && BitZones.offsets[z] !== null)
                visible: others.length > 0 || root.zone !== ""
                width: parent.width
                BitLine { visible: root.zone !== ""; width: parent.width; symbol: "home"; text: "Here"; value: BitZones.say(BitZones.at("", clock.date), Config.options.time.format) }
                Repeater {
                    model: parent.others
                    BitLine {
                        required property string modelData
                        readonly property var at: BitZones.at(modelData, clock.date)
                        width: parent.width; symbol: "public"; tone: root.tone
                        text: modelData.split("/").pop().replace(/_/g, " "); value: at ? BitZones.say(at, Config.options.time.format) + "  " + BitZones.apart(modelData, clock.date).split(" · ")[0] : "–"
                    }
                }
            }
            Column {
                readonly property var open: Todo.list.filter(t => !t.done)
                visible: open.length > 0
                width: parent.width
                Repeater {
                    model: parent.open.slice(0, 5)
                    BitLine { required property var modelData; width: 7 * 34; symbol: "check_box_outline_blank"; text: modelData.content; tone: Theme.dim }
                }
                Mirai.Label { visible: parent.open.length > 5; x: 24; text: "and " + (parent.open.length - 5) + " more"; track: 0 }
            }
        }
    }
}
