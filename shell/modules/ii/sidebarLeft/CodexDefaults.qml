pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import qs.modules.common.widgets

// Stage all three choices together. Only Save updates the CLI configuration,
// including when the helper refreshes the catalog while a choice is pending.
CodexCard {
    id: card
    required property var snapshot
    readonly property var current: snapshot?.modelSettings
    readonly property var catalog: snapshot?.availableModels ?? []
    readonly property var families: [...new Set(catalog.map(m => m.family))]
    readonly property var draft: pending ?? current
    readonly property string tier: draft?.serviceTier === "priority" ? "fast" : draft?.serviceTier ?? ""
    readonly property var selectedModel: catalog.find(m => m.id === draft?.model)
    readonly property var variants: catalog.filter(m => m.family === selectedModel?.family)
    readonly property var efforts: selectedModel?.efforts ?? []
    readonly property var speeds: ["", ...tiers(selectedModel)]
    readonly property bool valid: !!selectedModel && efforts.includes(draft?.reasoningEffort) && speeds.includes(tier)
    property var pending: null
    property bool busy: false
    property string error: ""

    title: "New chat defaults"
    detail: current ? [current.shortModelName || current.model, current.reasoningLabel, current.speedTierLabel].filter(Boolean).join(" · ") : ""
    visible: !!current || !!catalog.length

    function tiers(model) {
        return model?.speedTiers ?? (model?.supportsFast ? ["fast"] : [])
    }
    function choose(model) {
        if (!model || selectedModel?.id === model.id) return
        const supported = model.efforts ?? []
        update(model.id, supported.includes(draft?.reasoningEffort) ? draft.reasoningEffort : model.defaultEffort || supported[0],
               tiers(model).includes(tier) ? tier : "")
    }
    function update(model, effort, tier) {
        error = ""
        pending = model === current?.model && effort === current?.reasoningEffort && tier === (current?.serviceTier ?? "")
                ? null : { model: model, reasoningEffort: effort, serviceTier: tier }
    }
    function save() {
        if (!pending || !valid || busy) return
        busy = true
        CodexUsage.setModel(pending.model, pending.reasoningEffort, pending.serviceTier, (ok, message) => {
            busy = false
            if (ok) pending = null
            else error = message || "Could not save defaults."
        })
    }

    ModelFamilies {
        families: card.families
        current: card.selectedModel?.family ?? ""
        enabled: !card.busy
        onChosen: family => card.choose(card.catalog.find(m => m.family === family))
    }

    component Choices: GridLayout {
        id: options
        required property var choices
        required property string value
        signal chosen(string key)

        Layout.fillWidth: true
        enabled: !card.busy
        columns: Math.max(1, Math.min(choices.length, Math.floor(width / 85)))
        Repeater {
            model: options.choices
            CodexButton {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.name
                selected: modelData.key === options.value
                onClicked: options.chosen(modelData.key)
            }
        }
    }

    Choices {
        visible: card.variants.length > 1
        choices: card.variants.map(m => ({ key: m.id, name: m.id.match(/^gpt-([\d.]+)-/)?.[1] || m.displayName || m.id }))
        value: card.selectedModel?.id ?? ""
        onChosen: key => card.choose(card.catalog.find(m => m.id === key))
    }
    Label { visible: !!card.efforts.length; text: "Reasoning effort"; track: 0 }
    Choices {
        visible: !!card.efforts.length
        choices: card.efforts.map(e => ({ key: e, name: e === "xhigh" ? "XHigh" : e.charAt(0).toUpperCase() + e.slice(1) }))
        value: card.draft?.reasoningEffort ?? ""
        onChosen: key => card.update(card.draft.model, key, card.tier)
    }
    RowLayout {
        Layout.fillWidth: true
        visible: card.speeds.length > 1
        Label { text: "Speed"; track: 0 }
        Choices {
            choices: card.speeds.map(s => ({ key: s, name: !s ? "Standard" : s.charAt(0).toUpperCase() + s.slice(1) }))
            value: card.tier
            onChosen: key => card.update(card.draft.model, card.draft.reasoningEffort, key)
        }
    }
    Label {
        Layout.fillWidth: true
        text: card.error || (card.pending && !card.valid ? "Choose an available model, effort and speed." : "")
        visible: !!text
        wrapMode: Text.Wrap
        color: Theme.amber
        track: 0
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.pending
        Label { Layout.fillWidth: true; text: "Codex CLI defaults"; track: 0 }
        CodexButton {
            text: "Cancel"
            enabled: !card.busy
            onClicked: { card.pending = null; card.error = "" }
        }
        CodexButton {
            text: card.busy ? "Saving…" : "Save"
            selected: true
            enabled: card.valid && !card.busy && CodexUsage.connected && !CodexUsage.preview
            onClicked: card.save()
        }
    }
}
