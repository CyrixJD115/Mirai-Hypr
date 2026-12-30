import QtQuick
import qs
import qs.core
import qs.parts as Mirai
import qs.modules.common
import "../../modules/ii/sidebarLeft/CodexFormat.js" as Format

// What is left of an agent's allowance, or of a daily goal of one's own.
BitPart {
    id: root
    required property var provider
    readonly property string brand: provider.client.toLowerCase()
    readonly property string style: opt("style")
    readonly property bool talks: !vertical && ["model", "cards"].includes(style)
    readonly property real budget: opt("budget") * 1000000
    readonly property var used: provider.usage?.todayUsedTokens
    readonly property bool known: budget > 0 ? typeof used === "number" : provider.available
    readonly property real level: !known ? 0 : budget > 0 ? Math.max(0, Math.min(1, 1 - used / budget)) : provider.remaining
    readonly property var defaults: provider.snapshot?.modelSettings
    readonly property string model: [defaults?.shortModelName || defaults?.model, defaults?.reasoningLabel].filter(Boolean).join(" · ")
    readonly property int resets: provider.snapshot?.resets?.rows?.length ?? 0
    readonly property color usual: opt("tone") !== "accent" ? tone : brand === "zcode" ? Theme.mint : brand === "claude" ? Theme.amber : Theme.neon
    readonly property color ink: !known ? Theme.dim : provider.stale ? Theme.amber : level <= 0.1 ? Theme.rose : level <= 0.25 ? Theme.amber : usual
    readonly property string description: (budget > 0 ? "Local goal" : "Allowance") + " · " + (known ? Format.percent(level) + " left" : provider.status)
    readonly property var cards: [
        known ? Format.percent(level) + (budget > 0 ? " of goal left" : " left") : provider.status,
        provider.snapshot?.resets?.summary || "",
        used != null ? Format.compact(used) + " tokens today" : "",
        model,
        provider.usage?.resetAt ? Format.reset(provider.usage.resetAt, provider.preview ? provider.usage.lastUpdatedAt : provider.now) : "",
        provider.usage?.creditsBalance != null ? provider.usage.creditsBalance + " credits" : ""
    ].filter(Boolean)
    property int card: 0
    readonly property real size: Math.round(Math.min(host.thick - 6, 28 * unit))
    wanted: Config.options.policies.ai !== 0
    implicitWidth: size + (talks ? 8 + 142 * unit : 0)
    implicitHeight: size
    Accessible.role: Accessible.Button
    Accessible.name: provider.client + " " + description
    Accessible.onPressAction: provider.showDashboard()

    // The provider looks more often while somebody can see it.
    property bool counted: false
    function count() { const now = awake; if (now !== counted) { provider.meters += now ? 1 : -1; counted = now } }
    onAwakeChanged: count()
    Component.onCompleted: count()
    Component.onDestruction: if (counted) provider.meters--

    onClicked: button => { if (button === Qt.LeftButton) { Sounds.play("press"); provider.showDashboard() } }
    onScrolled: up => { if (talks && cards.length > 1) card = (card + (up ? cards.length - 1 : 1)) % cards.length }
    Timer {
        interval: Math.max(2, root.opt("every")) * 1000; repeat: true
        running: root.awake && root.talks && root.style === "cards" && root.cards.length > 1 && !root.pointed && Settings.o.motion && !Motion.resting && !GlobalStates.screenLocked
        onTriggered: root.card = (root.card + 1) % root.cards.length
    }
    Mirai.Ring {
        id: ring
        anchors.verticalCenter: parent.verticalCenter
        x: root.talks ? 0 : (parent.width - width) / 2
        width: root.size; height: root.size; thickness: Math.max(2, root.size / 14)
        value: Math.round(root.level * 100) / 100
        segments: root.style === "segments" ? 24 : 0
        tone: root.ink
        track: Qt.alpha(root.known ? root.ink : Theme.steel, root.pointed ? 0.4 : 0.2)
        Mirai.ProviderLogo {
            anchors.centerIn: parent
            visible: !number.visible
            brand: root.brand
            size: Math.round(root.size * (root.brand === "zcode" ? 0.56 : 0.62))
            ink: root.pointed ? Theme.fg : Theme.neon
        }
        BitRoll { id: number; anchors.centerIn: parent; visible: root.style === "percent" && root.known; text: Math.round(root.level * 100); size: root.size * (root.level >= 0.995 ? 0.3 : 0.38); moving: root.awake }
        Rectangle { // how often it can be reset
            readonly property bool there: root.resets > 0
            scale: there ? 1 : 0; visible: scale > 0
            Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack } }
            anchors { right: parent.right; top: parent.top; margins: -2 }
            height: Math.round(root.size * 0.44); width: Math.max(height, badge.implicitWidth + 5); radius: height / 2
            color: Theme.mint
            Mirai.Label { id: badge; anchors.centerIn: parent; text: root.resets; color: Theme.bg; track: 0; font { pixelSize: Math.round(root.size * 0.32); bold: true } }
        }
    }
    BitSwap {
        visible: root.talks
        x: root.size + 8; width: Math.max(0, root.width - x)
        anchors.verticalCenter: parent.verticalCenter
        size: root.mid; moving: root.awake
        text: root.style === "model" ? root.model || root.provider.status : root.cards[root.card % root.cards.length] ?? ""
        about: root.style === "model" ? text : String(root.card)
    }
    BitPopup {
        target: root; wanted: root.curious && !GlobalStates.sidebarLeftOpen; tone: root.usual
        Column {
            spacing: 8
            Mirai.CodexSummary { width: 250; provider: root.provider }
            Mirai.Label { visible: root.budget > 0; width: 250; track: 0; color: root.ink; text: root.description + " of " + Format.compact(root.budget) }
        }
    }
}
