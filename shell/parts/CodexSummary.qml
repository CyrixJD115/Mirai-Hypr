import QtQuick
import qs.core
import "../modules/ii/sidebarLeft/CodexFormat.js" as Format

// Shared between the hover card and the desktop/game bar widget.
Column {
    id: root
    property var provider: CodexUsage
    property color tone: provider === ZcodeUsage ? Theme.mint : provider === ClaudeUsage ? Theme.amber : Theme.neon
    property bool details: true
    property bool model: true
    readonly property var usage: root.provider.usage
    readonly property var defaults: root.provider.snapshot?.modelSettings
    readonly property color level: root.provider.stale ? Theme.amber : root.provider.remaining <= 0.1 ? Theme.rose : root.provider.remaining <= 0.25 ? Theme.amber : tone
    readonly property double now: root.provider.preview ? (usage?.lastUpdatedAt || 0) : root.provider.now
    spacing: 8
    Row {
        width: parent.width
        spacing: 7
        ProviderLogo {
            id: logo
            anchors.verticalCenter: parent.verticalCenter
            brand: root.provider.client.toLowerCase()
            ink: root.tone
        }
        Title {
            width: parent.width - logo.width - parent.spacing
            text: root.provider === ClaudeUsage ? "Claude Code" : root.provider.client
            side: root.provider.status
            tone: root.tone
        }
    }
    Item {
        width: parent.width
        height: 64
        Ring {
            id: ring
            width: 64; height: 64; thickness: 4; segments: 36
            tone: root.level
            value: root.provider.available ? root.provider.remaining : 0
            Label {
                anchors.centerIn: parent
                text: root.provider.available ? Format.percent(root.provider.remaining) : "—"
                color: Theme.fg; font.pixelSize: 15; track: 0
            }
        }
        Column {
            anchors { left: ring.right; right: parent.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 5
            Label {
                width: parent.width; color: Theme.fg; track: 0; font.pixelSize: 13
                text: root.provider.available ? (root.provider !== CodexUsage ? (root.provider.usage?.limits?.[0]?.name || "Allowance") + " left" : "Remaining") : root.provider.status === "Estimated" ? "Local estimate" : "No allowance data"
            }
            Label {
                width: parent.width; track: 0; color: root.provider.available ? root.level : Theme.dim
                text: root.provider.available ? Format.reset(root.usage?.resetAt, root.now) : "Open " + root.provider.client + " usage"
            }
        }
    }
    Repeater {
        model: root.details && root.provider.available ? (root.usage?.limits ?? []).slice(0, 3) : []
        Item {
            required property var modelData
            width: root.width; height: 19
            Label { width: parent.width - 46; text: modelData.name; color: Theme.fg; track: 0 }
            Label { anchors.right: parent.right; color: root.tone; track: 0; text: Format.percent(modelData.percentRemaining) }
            Rectangle { width: parent.width; height: 2; anchors.bottom: parent.bottom; color: Qt.alpha(Theme.steel, 0.5)
                Rectangle { width: parent.width * Math.max(0, Math.min(1, modelData.percentRemaining ?? 0)); height: parent.height; color: root.tone }
            }
        }
    }
    Label {
        visible: root.details && !!text
        width: parent.width; track: 0; color: root.tone
        text: root.provider.snapshot?.resets?.summary || ""
    }
    Label {
        visible: root.details && root.usage?.todayUsedTokens != null
        width: parent.width; track: 0
        text: Format.compact(root.usage?.todayUsedTokens) + " tokens today"
    }
    Label {
        visible: root.model && !!text
        width: parent.width; track: 0; color: Theme.fg
        text: [root.defaults?.shortModelName || root.defaults?.model, root.defaults?.reasoningLabel || root.defaults?.reasoningEffort, root.defaults?.serviceTier].filter(Boolean).join(" · ")
    }
}
