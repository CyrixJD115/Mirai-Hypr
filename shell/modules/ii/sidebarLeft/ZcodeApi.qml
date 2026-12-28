pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import "CodexFormat.js" as Format

CodexCard {
    id: card
    required property var api
    property bool confirming: false
    readonly property bool stored: api?.source === "Keyring"
    title: "Coding Plan API"
    detail: [api?.name, api?.source].filter(Boolean).join(" · ")
    accent: Theme.mint

    Label {
        Layout.fillWidth: true
        track: 0
        wrapMode: Text.Wrap
        color: card.confirming || card.api?.error ? Theme.amber : Theme.dim
        text: card.confirming ? "Remove this API key from the FurArchy keyring entry?"
            : card.api?.error || (card.api?.checkedAt
                ? "API checked " + Format.timestamp(card.api.checkedAt, Settings.o.clock24)
                : card.api?.source ? "Ready when desktop limits are unavailable. Refresh to check both."
                : card.api?.canEdit ? "Check limits while ZCode is closed. Your key is verified and stored in the desktop keyring."
                : "Set " + (card.api?.variable || "") + " in your shell environment to read plan limits.")
    }
    Repeater {
        model: card.api?.limits ?? []
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            Label { Layout.fillWidth: true; track: 0; text: modelData.name }
            Label { track: 0; color: card.accent; text: Format.percent(modelData.percentRemaining) + " left" }
        }
    }
    RowLayout {
        visible: card.api?.canEdit || !!card.api?.source
        enabled: !ZcodeUsage.pending && !ZcodeUsage.refreshing
        Layout.fillWidth: true
        CodexButton {
            visible: card.stored
            text: card.confirming ? "Cancel" : "Remove…"
            onClicked: card.confirming = !card.confirming
        }
        Item { Layout.fillWidth: true }
        CodexButton {
            visible: !!card.api?.canEdit
            text: card.confirming ? "Remove key" : card.stored ? "Change key" : "Connect API"
            accent: card.confirming ? Theme.rose : card.accent
            selected: true
            onClicked: {
                ZcodeUsage.manageKey(card.confirming ? "remove" : "connect")
                card.confirming = false
            }
        }
        CodexButton {
            visible: !card.confirming && !!card.api?.source
            text: "Refresh"
            onClicked: ZcodeUsage.refreshNow()
        }
    }
}
