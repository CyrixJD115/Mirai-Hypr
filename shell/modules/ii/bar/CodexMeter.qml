import QtQuick
import qs
import qs.core
import qs.parts
import qs.modules.common
import qs.modules.common.widgets
import "../sidebarLeft/CodexFormat.js" as Format

MouseArea {
    id: root
    property var provider: CodexUsage
    readonly property bool claude: provider === ClaudeUsage
    readonly property bool zcode: provider === ZcodeUsage
    readonly property string key: root.provider.client.toLowerCase()
    readonly property var config: Config.options.bar
    readonly property string style: config[key + "Meter"]
    readonly property bool extended: !config.vertical && ["model", "cards"].includes(style)
    readonly property real budget: config[key + "Budget"] * 1000000
    readonly property var used: root.provider.usage?.todayUsedTokens
    readonly property bool known: budget > 0 ? typeof used === "number" : root.provider.available
    readonly property real level: !known ? 0 : budget > 0 ? Math.max(0, Math.min(1, 1 - used / budget)) : root.provider.remaining
    readonly property string description: (budget > 0 ? "Local goal" : "Allowance") + " · " + (known ? Format.percent(level) + " left" : root.provider.status)
    readonly property var defaults: root.provider.snapshot?.modelSettings
    readonly property string model: [defaults?.shortModelName || defaults?.model, defaults?.reasoningLabel].filter(Boolean).join(" · ")
    readonly property var cards: [
        known ? Format.percent(level) + (budget > 0 ? " of goal left" : " left") : root.provider.status,
        root.provider.snapshot?.resets?.summary || "",
        used != null ? Format.compact(used) + " tokens today" : "",
        model,
        root.provider.usage?.resetAt ? Format.reset(root.provider.usage.resetAt, root.provider.preview ? root.provider.usage.lastUpdatedAt : root.provider.now) : "",
        root.provider.usage?.creditsBalance != null ? root.provider.usage.creditsBalance + " credits" : ""
    ].filter(Boolean)
    readonly property int resetCount: root.provider.snapshot?.resets?.rows?.length ?? 0
    property int card: 0
    implicitWidth: extended ? 172 : 30
    implicitHeight: 30
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: root.provider.client + " " + description + ", " + root.provider.status
    Component.onCompleted: root.provider.meters++
    Component.onDestruction: root.provider.meters--
    function show() {
        Sounds.play("press")
        root.provider.showDashboard()
    }
    Accessible.onPressAction: show()
    onClicked: show()
    Timer {
        interval: Math.max(2, root.config[root.key + "Seconds"]) * 1000
        repeat: true
        running: root.visible && !GlobalStates.screenLocked && root.extended && root.style === "cards"
            && root.cards.length > 1 && !root.containsMouse && Settings.o.motion && !Motion.resting
        onTriggered: root.card = (root.card + 1) % root.cards.length
    }
    Ring {
        id: ring
        x: 1; y: 1
        width: 28; height: 28; thickness: 2
        value: root.level
        segments: root.style === "segments" ? 24 : 0
        tone: (root.claude || root.zcode) && !root.known ? Theme.dim : root.provider.stale ? Theme.amber : value <= 0.1 ? Theme.rose : value <= 0.25 ? Theme.amber : root.zcode ? Theme.mint : root.claude ? Theme.amber : Theme.neon
        track: Qt.alpha(Theme.steel, root.containsMouse ? 1 : 0.6)
        ProviderLogo {
            anchors.centerIn: parent
            visible: !number.visible
            brand: root.key
            size: root.zcode ? 16 : 18
            ink: root.containsMouse ? Theme.fg : Theme.neon
        }
        Label {
            id: number
            visible: root.style === "percent" && root.known
            anchors.centerIn: parent
            font.pixelSize: root.level >= 0.995 ? 8 : 10
            track: 0
            text: Format.percent(root.level)
            color: Theme.fg
        }
    }
    Rectangle {
        visible: root.resetCount > 0
        x: 19; y: 0
        height: 12; width: Math.max(12, badge.implicitWidth + 4)
        radius: height / 2
        color: Theme.mint
        Label {
            id: badge
            anchors.centerIn: parent
            text: String(root.resetCount)
            color: Theme.bg
            font.pixelSize: 9; font.bold: true; track: 0
        }
    }
    Label {
        visible: root.extended
        x: 36; width: Math.max(0, root.width - x)
        anchors.verticalCenter: parent.verticalCenter
        track: 0; color: Theme.fg
        text: root.style === "model" ? root.model || root.provider.status : root.cards[root.card % root.cards.length]
    }
    StyledPopup {
        hoverTarget: root
        active: root.containsMouse && !GlobalStates.sidebarLeftOpen && !GlobalStates.screenLocked
        Column {
            anchors.centerIn: parent
            width: 250
            spacing: 8
            CodexSummary { width: parent.width; provider: root.provider }
            Label {
                visible: root.budget > 0
                width: parent.width; track: 0; color: ring.tone
                text: root.description + " of " + Format.compact(root.budget)
            }
        }
    }
}
