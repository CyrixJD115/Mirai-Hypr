import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts
import qs.widgets
import qs.modules.common
import qs.modules.ii.background.widgets.clock as Dial

Base {
    id: root
    readonly property string design: opt("design")
    implicitWidth: face.item?.implicitWidth ?? 200; implicitHeight: face.item?.implicitHeight ?? 100
    hears: design === "wave" && opt("moves") === "sound"
    reads: design === "wave" && !hears
    readonly property string own: opt("line")
    Loader { id: face; sourceComponent: ({ big, side, ring, dial, wave })[root.design] ?? big }
    // Width and roundness only show in fonts that can do it, like Google Sans Flex.
    readonly property var axes: { const a = {}; if ((opt("wide") ?? 100) !== 100) a.wdth = opt("wide"); if (opt("rounded") > 0) a.ROND = opt("rounded"); return a }
    function lineUp(own) { const a = opt("align"); return a === "left" ? 0 : a === "right" ? 1 : a === "center" ? 0.5 : a === "place" ? (entry.x < 0.36 ? 0 : entry.x > 0.64 ? 1 : 0.5) : own }
    component Digits: Label {
        id: dig
        property string time
        text: time
        font.family: root.opt("font") || Appearance.font.family.title; font.weight: root.opt("weight"); font.variableAxes: root.axes
        // One width for all digits only where they run.
        font.features: root.opt("font") ? ({}) : Style.letters(Appearance.font.family.title, root.opt("seconds"))
        // The old ones slide out as the new ones slide in.
        property bool once: false
        onTimeChanged: if (once && root.opt("flip") && Motion.allowed && !root.still) slip.restart(); else once = true
        transform: Translate { id: moved }
        ParallelAnimation {
            id: slip
            NumberAnimation { target: moved; property: "y"; from: dig.font.pixelSize * 0.12; to: 0; duration: 380; easing.type: Easing.OutCubic }
            NumberAnimation { target: dig; property: "opacity"; from: 0.15; to: 1; duration: 380 }
        }
    }
    // The dials end-4 gave each sort of picture. Den tells them apart by colour; nothing is sent anywhere.
    property string sort: ""
    readonly property bool suits: design === "dial" && opt("suits") === true
    readonly property var suited: {
        const d = ({ abstract: [9, "none", "fill", "medium", "dot", "bubble"], space: [23, "full", "hollow", "thin", "classic", "bubble"], city: [23, "full", "hollow", "thin", "classic", "bubble"], minimalist: [6, "none", "fill", "bold", "dot", "hide"],
            landscape: [14, "full", "hollow", "medium", "classic", "bubble"], plants: [9, "dots", "fill", "bold", "dot", "border"] })[suits ? sort : ""]
        return d ? { sides: d[0], numbers: d[1], hours: d[2], minutes: d[3], sweep: d[4], day: d[5] } : {}
    }
    Process {
        id: teller
        property string picture: root.suits ? Theme.wallpaper : ""
        onPictureChanged: { running = false; if (picture) { command = ["den", "wall", "sort", picture]; running = true } }
        stdout: StdioCollector { onStreamFinished: root.sort = text.trim() }
    }
    component Own: Label { visible: !!text; text: root.own; font.pixelSize: 14; color: Theme.dim }

    Component {
        id: big
        Column {
            spacing: root.opt("stacked") ? -root.opt("size") * 0.22 : 4
            component Big: Digits { x: (parent.width - width) * root.lineUp(0.5); font.pixelSize: root.opt("size"); track: 2; color: root.tone }
            Big { time: Clock.hour + (root.opt("stacked") ? "" : ":" + Clock.minute + (root.opt("seconds") ? ":" + Clock.second : "")) }
            Big { visible: root.opt("stacked"); time: Clock.minute; color: Theme.fg }
            Label { visible: root.opt("date"); topPadding: root.opt("stacked") ? 30 : 0; x: (parent.width - width) * root.lineUp(0.5); text: Qt.formatDate(Clock.now, "dddd, d MMMM"); font.pixelSize: 20; track: 3; color: Theme.dim }
            Own { x: (parent.width - width) * root.lineUp(0.5) }
        }
    }
    Component {
        id: side
        Column {
            readonly property color light: Qt.tint(root.tone, Qt.alpha("#ffffff", 0.45))
            spacing: -4
            Digits { x: (parent.width - width) * root.lineUp(0); time: Clock.hour + (root.opt("stacked") ? "\n" : ":") + Clock.minute + (root.opt("seconds") ? ":" + Clock.second : ""); lineHeight: 0.85; font.pixelSize: Math.round(root.opt("size") * 0.763); track: 0; color: parent.light }
            Label { x: (parent.width - width) * root.lineUp(0); visible: root.opt("date"); text: Qt.formatDate(Clock.now, "ddd d MMM"); font.pixelSize: 20; track: 0; color: parent.light }
            Own { x: (parent.width - width) * root.lineUp(0) }
        }
    }
    Component {
        id: ring // hours, minutes and seconds as rings, each as far as it is
        Item {
            implicitWidth: 260; implicitHeight: 260
            Ring { anchors.fill: parent; segments: 60; thickness: 4; value: Clock.now.getSeconds() / 60; tone: Qt.alpha(root.tone, 0.8) }
            Ring { anchors { fill: parent; margins: 16 } segments: 60; thickness: 7; value: (Clock.now.getMinutes() + 1) / 60; tone: root.tone }
            Ring { anchors { fill: parent; margins: 34 } segments: 24; thickness: 4; value: (Clock.now.getHours() + 1) / 24; tone: Theme.peri }
            Label { anchors.centerIn: parent; text: Clock.hour + ":" + Clock.minute; font.pixelSize: 44; font.weight: root.opt("weight"); track: 1; color: Theme.fg }
            Label { visible: root.opt("date"); y: 158; anchors.horizontalCenter: parent.horizontalCenter; sign: true; text: Qt.formatDate(Clock.now, "ddd d MMM"); track: 2; color: root.tone }
        }
    }
    Component {
        id: wave // as Jarvis would show it
        Item {
            id: w
            implicitWidth: 320; implicitHeight: 320
            property real level: 0
            readonly property real open: beat.built
            Pulse { id: beat; buildSeconds: 1; behind: root.still; onBeat: s => { const v = Readings.level(root.opt("moves")); w.level += (v - w.level) * Math.min(1, s * (v > w.level ? 16 : 5)) } }
            ShaderEffect {
                anchors.fill: parent
                property real t: beat.t
                property real level: w.level
                property real open: w.open
                property real px: 1.7 / width
                property color colA: root.tone
                property color colB: Theme.peri
                fragmentShader: Qt.resolvedUrl("../../shaders/voice.frag.qsb")
            }
            Column {
                anchors.centerIn: parent; opacity: w.open
                Label { anchors.horizontalCenter: parent.horizontalCenter; sign: true; text: Qt.formatDate(Clock.now, "dddd"); visible: root.opt("date"); font.pixelSize: 10; track: 3; color: root.tone }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Clock.hour + ":" + Clock.minute; font.pixelSize: 50; font.weight: root.opt("weight"); track: 0; color: Theme.fg }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.opt("seconds") ? Clock.second : Qt.formatDate(Clock.now, "d MMMM"); visible: root.opt("seconds") || root.opt("date"); font.pixelSize: 12; track: 1.5; color: Theme.dim }
            }
        }
    }
    Component {
        id: dial
        Dial.CookieClock {
            Component.onCompleted: {
                const from = { sides: "sides", useSineCookie: "wavy", constantlyRotate: "turning", dialNumberStyle: "numbers", hourHandStyle: "hours", minuteHandStyle: "minutes", secondHandStyle: "sweep", dateStyle: "day", timeIndicators: "digits", hourMarks: "marks", seconds: "seconds" }
                for (const k in from) Dial.DialLook[k] = Qt.binding(() => root.suited[from[k]] ?? root.opt(from[k]))
            }
        }
    }
}
