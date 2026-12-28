import QtQuick
import qs
import qs.core
import qs.parts
import qs.modules.common

Base {
    id: root
    required property var provider
    readonly property bool allowed: Config.options.policies.ai !== 0
    readonly property bool watching: allowed && seen
    property bool counted: false
    function count(on) {
        if (counted === on) return
        counted = on
        root.provider.meters += on ? 1 : -1
    }
    onWatchingChanged: count(watching)
    Component.onCompleted: count(watching)
    Component.onDestruction: count(false)
    implicitWidth: opt("width") ?? 270
    implicitHeight: allowed ? summary.implicitHeight : 24
    CodexSummary {
        id: summary
        provider: root.provider
        visible: root.allowed
        width: parent.width
        tone: root.tone
        details: root.opt("details") ?? true
        model: root.opt("model") ?? true
    }
    Label { visible: !root.allowed; text: "AI is disabled in Den" }
    TapHandler {
        enabled: root.allowed
        gesturePolicy: TapHandler.DragThreshold
        onTapped: {
            GlobalStates.overlayOpen = false
            root.provider.showDashboard()
        }
    }
}
