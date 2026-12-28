pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import "CodexFormat.js" as Format

CodexCard {
    id: card
    required property var snapshot
    property var pending: null
    property bool busy: false
    property string error: ""
    readonly property var current: snapshot?.modelSettings
    readonly property var models: snapshot?.availableModels ?? []
    readonly property var draft: pending ?? current
    readonly property var choice: models.find(m => m.id === draft?.model)
    readonly property bool valid: !!choice && choice.efforts.includes(draft.reasoningEffort)
        && (!pending || pending.provider === snapshot.providerId)
    title: "New chat defaults"
    detail: [current?.shortModelName, current?.reasoningLabel].filter(Boolean).join(" · ")
    accent: Theme.mint

    function stage(model, effort) {
        error = ""
        pending = model === current.model && effort === current.reasoningEffort && current.explicit
            ? null : {model, reasoningEffort: effort, provider: snapshot.providerId}
    }
    function save() {
        if (!valid || !pending || busy) return
        busy = true
        ZcodeUsage.act({op: "save", provider: pending.provider, model: pending.model,
                        effort: pending.reasoningEffort}, (ok, message) => {
            busy = false
            if (ok) pending = null
            error = ok ? "" : message
        })
    }
    Label {
        visible: !card.models.length
        Layout.fillWidth: true
        track: 0
        wrapMode: Text.Wrap
        text: "Select a GLM connection in ZCode, then refresh to load its models."
    }
    GridLayout {
        Layout.fillWidth: true
        enabled: !card.busy
        visible: card.models.length > 0
        columns: Math.max(1, Math.min(card.models.length, Math.floor(width / 112)))
        Repeater {
            model: card.models
            CodexButton {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.id.replace(/^glm-/i, "")
                Accessible.name: modelData.id
                accent: card.accent
                selected: modelData.id === card.draft?.model
                onClicked: card.stage(modelData.id, modelData.efforts.includes(card.draft?.reasoningEffort)
                    ? card.draft.reasoningEffort : modelData.efforts[modelData.efforts.length - 1])
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.choice
        Label { Layout.fillWidth: true; text: "Reasoning effort"; track: 0 }
        Label {
            visible: !!card.choice?.context
            text: Format.compact(card.choice?.context) + " context"
            track: 0
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: Math.max(1, Math.min(card.choice?.efforts.length ?? 0, Math.floor(width / 94)))
        enabled: !card.busy
        visible: !!card.choice
        Repeater {
            model: card.choice?.efforts ?? []
            CodexButton {
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                selected: modelData === card.draft?.reasoningEffort
                accent: card.accent
                onClicked: card.stage(card.choice.id, modelData)
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.current || !!card.pending
        Label {
            Layout.fillWidth: true
            track: 0
            text: card.pending ? "Unsaved changes" : card.current?.explicit ? "Saved in ZCode" : "Plan default"
        }
        CodexButton {
            text: "Discard"
            visible: !!card.pending
            enabled: !card.busy
            onClicked: { card.pending = null; card.error = "" }
        }
        CodexButton {
            text: "Save"
            accent: card.accent
            selected: enabled
            enabled: !!card.pending && card.valid && !card.busy
            onClicked: card.save()
        }
    }
    Label {
        Layout.fillWidth: true
        visible: !!text
        text: card.error || (card.draft && !card.valid ? "Select an available model and effort." : "")
        color: Theme.amber
        track: 0
        wrapMode: Text.Wrap
    }
}
