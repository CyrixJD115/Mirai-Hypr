import QtQuick
import Rt

// The hologram in kitty: a sample of it, how it stands, and a kitty to try.
Column {
    id: root
    property var win
    readonly property var o: Rt.state.terminal ?? ({ themes: [], own: [], version: null, wrong: null, worn: false, busy: false })
    readonly property var values: Rt.state.values ?? ({})
    function v(name) { return values["desktop:kitty" + name]?.v }
    /// A strength as it is in Kitty: less where the desktop's style has less, unless it was chosen here.
    function strong(name) { return (v(name) ?? 1) * (o.shares?.[name] ?? 1) }
    readonly property bool on: v("Holo") === true
    /// Without the desktop's hologram there is none in kitty either.
    readonly property bool can: Look.hologram && Look.effects
    spacing: 12

    // ---- one clock for the sample. It rests when there is nothing left to show ----
    readonly property var when: { const from = (Look.motion ? v("Open") ?? 0 : 0) + 0.35; return [from, from + 1.0, from + 2.4] }
    readonly property real end: when[2] + 3.5
    property real since: 0
    property real until: 0
    readonly property real at: Look.motion ? pulse.now - since : 1e3
    readonly property alias clock: pulse
    Pulse { id: pulse; wanted: root.win.active && root.can && (root.at < root.end || now < root.until) }
    function play() { since = pulse.now }
    property real bell: 0
    NumberAnimation { id: ring; target: root; property: "bell"; from: 1; to: 0; duration: 280 }
    // What was changed is shown again once it is settled.
    readonly property string timing: ["Style", "Open", "Write", "Pace", "Trail"].map(v).join()
    readonly property string light: ["Frame", "Dots", "Light", "Glow"].map(strong).join() + v("Back")
    readonly property string bits: String(v("Erase"))
    readonly property var styles: o.styles ?? []
    readonly property int style: Math.max(0, styles.findIndex(s => s[0] === v("Style")))
    property real gone: 0
    onBitsChanged: if (ready && Look.motion) wipe.restart()
    /// The list goes as erased text does, and is written again.
    SequentialAnimation {
        id: wipe
        PauseAnimation { duration: 250 }
        ScriptAction { script: { root.since = pulse.now - root.when[2] - 1.2; root.until = pulse.now + 1.5 } }
        NumberAnimation { target: root; property: "gone"; from: 1; to: 0.001; duration: 420 / Look.speed }
        ScriptAction { script: { root.gone = 0; root.play() } }
    }
    readonly property string alarm: String(v("Bell"))
    onTimingChanged: if (ready) again.restart()
    onLightChanged: if (ready) until = pulse.now + 4
    onAlarmChanged: if (ready && Look.motion) chime.restart()
    property bool ready: false
    Component.onCompleted: Qt.callLater(() => ready = true)
    Timer { id: again; interval: 450; onTriggered: root.play() }
    Timer { id: chime; interval: 250; onTriggered: { root.until = pulse.now + 1; ring.restart() } }

    Item {
        id: screen
        objectName: "sample"
        readonly property int pad: 24
        readonly property int lines: root.o.themes.length + 2
        readonly property string prompt: "~ \u276F "
        readonly property string command: "den theme list"
        width: parent.width; height: lines * probe.height + 2 * pad
        opacity: Look.ramp(0, 0.5, root.win.part(1))
        TextMetrics { id: letter; font: probe.font; text: "MMMMMMMMMM" }
        Words { id: probe; mono: true; visible: false; text: "M"; lineHeight: 1.18 }
        readonly property real step: letter.advanceWidth / 10
        component Said: Words { mono: true; renderType: Text.CurveRendering; property int col; property int line; x: screen.pad + col * screen.step; y: screen.pad + line * probe.height; lineHeight: probe.lineHeight }
        Item {
            id: text
            anchors.fill: parent
            visible: !root.can
            Said { col: 0; line: 0; text: screen.prompt; color: Look.accent }
            Said { col: screen.prompt.length; line: 0; text: screen.command }
            Repeater {
                model: root.o.themes.length
                Item {
                    id: one
                    required property int index
                    readonly property var t: root.o.themes[index] ?? ({ title: "", accent: "transparent", worn: false })
                    Said { col: 2; line: one.index + 1; text: "\u25CF"; color: one.t.accent }
                    Said { col: 5; line: one.index + 1; text: one.t.title; color: one.t.worn ? one.t.accent : Look.fg }
                    Said { visible: one.t.worn; col: 7 + one.t.title.length; line: one.index + 1; text: "worn"; color: Look.dim }
                }
            }
            Said { col: 0; line: screen.lines - 1; text: screen.prompt; color: Look.accent }
        }
        Frame { anchors.fill: parent; z: -1; visible: !root.can }
        Loader {
            anchors.fill: parent
            active: root.can && screen.width > 0
            sourceComponent: ShaderEffect {
                component Soft: Behavior { enabled: Look.motion; NumberAnimation { duration: Look.quick } }
                property real frame: root.strong("Frame")
                property real dots: Look.o.grid ? root.strong("Dots") : 0
                property real mist: root.strong("Light")
                property real glow: root.strong("Glow")
                Soft on frame {}
                Soft on dots {}
                Soft on mist {}
                Soft on glow {}
                property real time: pulse.scene
                property vector2d size: Qt.vector2d(width, height)
                property vector2d cell: Qt.vector2d(screen.step, probe.height)
                property vector4d look: Qt.vector4d(frame, dots, mist, glow)
                property vector4d moves: Look.motion ? Qt.vector4d(root.v("Open") ?? 0, root.v("Write") ?? 0, (root.v("Pace") ?? 1) * Look.speed, root.v("Trail") ?? 0) : Qt.vector4d(0, 0, 1, 0)
                property vector4d when: Qt.vector4d(...root.when, screen.prompt.length)
                property vector4d cursor: Qt.vector4d(screen.prompt.length + screen.command.length, 0, screen.prompt.length, screen.lines - 1)
                property real at: root.at
                property real bell: root.bell * (root.v("Bell") ?? 0)
                property real pad: screen.pad
                property real kind: root.style
                property real behind: Math.max(0, (root.o.backs ?? []).indexOf(root.v("Back")))
                property real rate: (root.styles[root.style]?.[1] ?? 2.4) * (root.v("Pace") ?? 1) * Look.speed
                property real gone: root.gone
                property real erase: root.v("Erase") ?? 0
                property real corner_: 16 * (root.o.shares?.Cut ?? 1)
                property color accent: Look.accent
                property color second: Look.second
                property color danger: Look.danger
                property color back: Look.bg
                property var words: ShaderEffectSource { sourceItem: text; mipmap: true; smooth: true }
                fragmentShader: "qrc:/qml/terminal.frag.qsb"
            }
        }
    }

    Item {
        width: parent.width; height: Math.max(says.height, 32)
        opacity: Look.ramp(0.3, 0.9, root.win.part(2))
        Words {
            id: says
            objectName: "kitty says"
            anchors.verticalCenter: parent.verticalCenter
            x: 18; width: parent.width - buttons.width - 36
            wrapMode: Text.WordWrap; lineHeight: 1.3; size: 12
            color: root.o.wrong ? Look.danger : Look.dim
            readonly property string kitty: "Kitty " + root.o.version
            text: root.o.wrong ? root.o.wrong + "."
                : !Look.hologram ? "Hologram is off for the whole desktop, so Kitty stays plain."
                : root.o.busy && root.on ? "Getting it ready for " + kitty + "…"
                : root.on && root.o.worn ? "On in every window of " + kitty + (root.v("Own") && root.o.own.length ? ", together with " + root.o.own.join(", ") : "") + "."
                : "A sample. " + kitty + " stays as you set it up until you switch it on."
        }
        Row {
            id: buttons
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            Press { objectName: "replay"; visible: root.can; enabled: Look.motion; words: "Replay"; glyph: "\u{F044E}"; onClicked: root.play() }
            Press { objectName: "open kitty"; enabled: !!root.o.version; words: "Open Kitty"; glyph: "\u{F018D}"; tone: "main"; onClicked: root.win.ask("kitty") }
        }
    }
}
