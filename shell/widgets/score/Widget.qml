import QtQuick
import qs.core
import qs.parts
import qs.widgets

// Both scores are ordinary options. The sheet, the compact page and a
// clickable pin see each other's changes, even before Den saves the layout.
Base {
    id: root
    readonly property int goal: opt("target") ?? 0
    readonly property bool passive: host?.surface === "gamebar" && !host?.barOpen && entry.through
    function resetScores() { updateOption("a", 0); updateOption("b", 0) }
    function swap() {
        const a = opt("a"), home = opt("home")
        updateOption("a", opt("b"))
        updateOption("b", a)
        updateOption("home", opt("guest"))
        updateOption("guest", home)
    }
    actions: [
        { label: "Switch sides", glyph: "swap_horiz", run: () => root.swap() },
        { label: "Reset scores", glyph: "replay", enabled: !!(opt("a") || opt("b")), run: () => root.resetScores() }
    ]
    implicitWidth: passive ? 212 : 284
    implicitHeight: passive ? 72 : 126

    component Team: Item {
        id: team
        required property string key
        required property string name
        required property color ink
        readonly property int points: root.opt(key) ?? 0
        readonly property bool won: root.goal > 0 && points >= root.goal
        width: (root.width - 20) / 2; height: root.height
        Label {
            width: parent.width; height: 20; sign: true
            color: team.ink; text: team.name; horizontalAlignment: Text.AlignHCenter
        }
        Label {
            width: parent.width; y: 20; height: 48; horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 36; font.weight: Font.Light; color: team.won ? Theme.amber : Theme.fg
            text: team.points
        }
        Rectangle {
            radius: Style.between(0, 1)
            width: parent.width; y: 70; height: 2; color: Qt.alpha(team.ink, 0.16)
            Rectangle {
                radius: Style.between(0, 1)
                height: parent.height; width: parent.width * (root.goal ? Math.min(1, team.points / root.goal) : 1)
                color: team.won ? Theme.amber : team.ink
            }
        }
        Row {
            visible: !root.passive; y: 84; anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
            Glyph { symbol: "remove"; enabled: team.points > 0; onClicked: root.updateOption(team.key, team.points - 1) }
            Glyph { symbol: "add"; tone: team.ink; on: true; enabled: team.points < 999; onClicked: root.updateOption(team.key, team.points + 1) }
        }
    }

    Team { key: "a"; name: root.opt("home") ?? ""; ink: root.tone }
    Team { anchors.right: parent.right; key: "b"; name: root.opt("guest") ?? ""; ink: Theme.peri }
    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 31; text: "∶"; font.pixelSize: 20; track: 0 }
    Glyph {
        visible: !root.passive; size: 16; anchors.horizontalCenter: parent.horizontalCenter; y: 86
        symbol: "replay"; enabled: !!(root.opt("a") || root.opt("b"))
        onClicked: root.resetScores()
    }
}
