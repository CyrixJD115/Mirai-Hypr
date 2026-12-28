pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import "CodexFormat.js" as Format

CodexCard {
    id: card
    required property var snapshot
    signal requested(string mode)
    readonly property bool linked: !!snapshot?.linked
    readonly property bool linking: !!snapshot?.linking
    readonly property var resets: snapshot?.resets
    readonly property var rows: resets?.rows ?? []
    readonly property var api: snapshot?.api
    readonly property bool direct: !!snapshot?.usage?.viaApi
    readonly property bool connectApi: !!api?.canEdit && !api.source
    property bool showAll: false
    accent: Theme.mint
    title: direct ? "ZCode reset cards" : linked && snapshot.usage?.limits?.length ? "Reset cards" : "ZCode · Coding Plan"
    detail: linking ? "Connecting…" : resets ? rows.length + " available" : linked ? "Status unavailable"
        : direct ? "App required" : api?.error ? "API unavailable" : "Local only"

    Repeater {
        model: card.showAll ? card.rows : card.rows.slice(0, 3)
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            Label { text: modelData.name; color: card.accent; track: 0; font.bold: true }
            Label {
                Layout.fillWidth: true
                text: "Expires " + Format.timestamp(modelData.expires, Settings.o.clock24)
                horizontalAlignment: Text.AlignRight
                color: modelData.expires - ZcodeUsage.now < 3600 ? Theme.amber : Theme.fg
                track: 0
            }
        }
    }
    Label {
        Layout.fillWidth: true
        track: 0
        wrapMode: Text.Wrap
        text: card.api?.error && !card.linked ? card.api.error
            : card.direct && !card.resets ? "The API reports limits. Sign in to ZCode to check and use reset cards."
            : !card.snapshot?.installed && card.connectApi ? "Connect your Coding Plan API key for limits. Reset cards require ZCode Desktop."
            : !card.snapshot?.installed ? "Install ZCode Desktop to see live limits and reset cards."
            : card.linking ? "Waiting for ZCode. If it was already running, quit it fully and launch from here."
            : !card.linked && card.connectApi ? "Connect a " + card.api.name + " key to check limits with ZCode closed, or launch ZCode here for limits and reset cards."
            : !card.linked ? "Launch ZCode here for live limits and reset cards. Quit any running copy first."
            : !card.resets ? "Sign in to a Coding Plan in ZCode and refresh to check your cards."
            : card.rows.some(row => row.name === "Weekly") ? "A weekly reset also refills the five-hour quota. Choose Reset in ZCode to review."
            : card.rows.length ? "Choose Reset on a quota in ZCode. Confirming spends one card, oldest received first."
            : "ZCode checks off-peak usage and a daily cap. The qualifying hours and threshold can change."
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!card.snapshot?.installed || card.connectApi
        CodexButton {
            visible: card.connectApi
            enabled: !ZcodeUsage.pending && !ZcodeUsage.refreshing
            text: "Connect API"
            accent: card.accent
            onClicked: ZcodeUsage.manageKey("connect")
        }
        CodexButton {
            visible: card.rows.length > 3
            text: card.showAll ? "Show less" : "Show all"
            onClicked: card.showAll = !card.showAll
        }
        Item { Layout.fillWidth: true }
        CodexButton {
            visible: !!card.snapshot?.installed
            text: card.linked ? (card.rows.length ? "Review in ZCode" : "Check in ZCode") : "Launch ZCode"
            enabled: !card.linking
            selected: true
            accent: card.accent
            onClicked: card.requested(card.linked ? "review" : "link")
        }
    }
}
