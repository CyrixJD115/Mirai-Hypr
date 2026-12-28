pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import "CodexFormat.js" as Format

// An alias follows Claude Code updates. Effort belongs to the exact model
// that alias currently resolves to, even when the user keeps the alias.
CodexCard {
    id: card
    required property var snapshot
    readonly property var current: snapshot?.modelSettings
    readonly property var catalog: snapshot?.availableModels ?? []
    readonly property var families: [...new Set(catalog.map(m => m.family))]
    property var pending: null
    property string error: ""
    property bool busy: false
    readonly property var draft: pending ?? current
    readonly property var selectedModel: catalog.find(m => m.id === draft?.resolvedModel)
    readonly property var variants: catalog.filter(m => m.family === selectedModel?.family)
    readonly property var latest: variants.find(m => m.alias)
    readonly property var efforts: selectedModel?.efforts ?? []
    readonly property bool valid: !!selectedModel && (!efforts.length || !draft.reasoningEffort || efforts.includes(draft.reasoningEffort))
    readonly property bool ready: ClaudeUsage.connected && !busy
    accent: Theme.amber
    title: "New chat defaults"
    detail: [current?.shortModelName, current?.reasoningLabel].filter(Boolean).join(" · ")

    function stage(model, resolvedModel, reasoningEffort) {
        error = ""
        pending = model === current.model && reasoningEffort === current.reasoningEffort
            ? null : { model, resolvedModel, reasoningEffort }
    }
    function choose(model, follow) {
        if (!model) return
        stage(follow ? model.alias : model.id, model.id, model.savedEffort || "")
    }
    function submit(launch) {
        if (!valid || !ready) return
        busy = true
        error = ""
        ClaudeUsage.act({op: launch ? "open" : "save", mode: "max", model: draft.model,
                         id: selectedModel.id, effort: draft.reasoningEffort}, (ok, message) => {
            busy = false
            if (ok && !launch) pending = null
            if (!ok) error = message
        })
    }

    ModelFamilies {
        families: card.families
        current: card.selectedModel?.family ?? ""
        enabled: card.ready
        onChosen: family => {
            const items = card.catalog.filter(m => m.family === family)
            const alias = items.find(m => m.alias)
            card.choose(alias || items[0], !!alias)
        }
    }
    GridLayout {
        Layout.fillWidth: true
        visible: !!card.selectedModel && (!!card.latest || card.variants.length > 1)
        enabled: card.ready
        columns: Math.max(1, Math.min(card.variants.length + (card.latest ? 1 : 0), Math.floor(width / 68)))
        CodexButton {
            visible: !!card.latest
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: "Latest"
            accent: card.accent
            selected: !!card.latest && card.draft?.model === card.latest.alias
            onClicked: card.choose(card.latest, true)
        }
        Repeater {
            model: card.variants
            CodexButton {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.displayName.replace(/^\S+\s+/, "")
                Accessible.name: modelData.displayName
                accent: card.accent
                selected: modelData.id === card.draft?.model
                onClicked: card.choose(modelData, false)
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.selectedModel
        Label {
            Layout.fillWidth: true
            track: 0
            text: (card.draft?.model ? "" : "Default · ") + (card.selectedModel?.displayName || "")
        }
        Label {
            visible: !!card.selectedModel?.context
            text: Format.compact(card.selectedModel?.context) + " context"
            track: 0
        }
    }
    Label {
        visible: !!card.efforts.length
        text: "Reasoning effort" + (card.selectedModel?.defaultEffort ? "  ·  Auto uses " + card.selectedModel.defaultEffort : "")
        track: 0
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.efforts.length
        enabled: card.ready
        spacing: 4
        Repeater {
            model: ["", ...card.efforts]
            CodexButton {
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData === "xhigh" ? "Extra" : modelData ? modelData.charAt(0).toUpperCase() + modelData.slice(1) : "Auto"
                accent: card.accent
                selected: card.draft?.reasoningEffort === modelData
                onClicked: card.stage(card.draft.model, card.selectedModel.id, modelData)
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.selectedModel?.supportsMax
        Label { Layout.fillWidth: true; track: 0; text: "Max applies to one session" }
        CodexButton {
            text: "Launch Max"
            accent: card.accent
            enabled: card.ready && card.valid && !!card.snapshot?.installed
            onClicked: card.submit(true)
        }
    }
    Label {
        Layout.fillWidth: true
        visible: !!text
        text: card.error || (!card.catalog.length ? "Run /model in Claude Code, then refresh the catalog."
            : !card.valid ? "Choose an available model and effort."
            : card.current?.overrides?.length ? "Shell override · " + card.current.overrides.join(", ") : "")
        color: Theme.amber
        track: 0
        wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.pending
        Label { Layout.fillWidth: true; track: 0; text: "Claude Code defaults" }
        CodexButton {
            text: "Cancel"
            enabled: !card.busy
            onClicked: { card.pending = null; card.error = "" }
        }
        CodexButton {
            text: card.busy ? "Saving…" : "Save"
            accent: card.accent
            selected: true
            enabled: card.valid && card.ready
            onClicked: card.submit(false)
        }
    }
}
