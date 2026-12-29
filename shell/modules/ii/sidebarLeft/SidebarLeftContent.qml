import qs
import qs.core
import qs.parts as Parts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

Item {
    id: root
    required property var scopeRoot
    property int sidebarPadding: 10
    anchors.fill: parent
    property bool aiChatEnabled: Config.options.policies.ai !== 0
    property bool translatorEnabled: Config.options.sidebar.translator.enable
    property bool animeEnabled: Config.options.policies.weeb !== 0
    property bool animeCloset: Config.options.policies.weeb === 2
    property var tabButtonList: [
        ...(root.aiChatEnabled ? [{"icon": "neurology", "name": Translation.tr("AI")}] : []),
        ...(root.translatorEnabled ? [{"icon": "translate", "name": Translation.tr("Translator")}] : []),
        ...((root.animeEnabled && !root.animeCloset) ? [{"icon": "bookmark_heart", "name": Translation.tr("Anime")}] : [])
    ]
    property int tabCount: swipeView.count

    property var provider: CodexUsage
    property bool showChat: false
    readonly property bool aiVisible: GlobalStates.sidebarLeftOpen && aiChatEnabled && swipeView.currentIndex === 0

    // Repeaters can create the last page first. Select the first tab once
    // all pages exist, then keep the user's selection across sidebar opens.
    Component.onCompleted: swipeView.setCurrentIndex(0)

    readonly property bool usageOpen: aiVisible && !showChat && !GlobalStates.screenLocked
    Binding { target: CodexUsage; property: "dashboardOpen"; value: root.usageOpen && root.provider === CodexUsage }
    Binding { target: ClaudeUsage; property: "dashboardOpen"; value: root.usageOpen && root.provider === ClaudeUsage }
    Binding { target: ZcodeUsage; property: "dashboardOpen"; value: root.usageOpen && root.provider === ZcodeUsage }
    Connections {
        target: CodexUsage
        function onShowDashboard() { root.openDashboard(CodexUsage) }
    }
    Connections {
        target: ClaudeUsage
        function onShowDashboard() { root.openDashboard(ClaudeUsage) }
    }
    Connections {
        target: ZcodeUsage
        function onShowDashboard() { root.openDashboard(ZcodeUsage) }
    }
    Connections {
        target: GlobalStates
        function onShowAiChat() {
            if (!root.aiChatEnabled) return
            root.selectAiView(true)
            swipeView.setCurrentIndex(0)
            GlobalStates.sidebarLeftOpen = true
        }
    }
    function openDashboard(source) {
        if (!aiChatEnabled) return
        selectAiView(false, source)
        swipeView.setCurrentIndex(0)
        GlobalStates.sidebarLeftOpen = true
    }
    function selectAiView(chat, source) {
        if (source) root.provider = source
        root.showChat = chat
        // Clicking the already-selected button also takes focus from its page.
        Qt.callLater(root.focusActiveItem)
    }
    function focusActiveItem() {
        if (!GlobalStates.sidebarLeftOpen) return
        const page = swipeView.currentItem
        if (root.aiVisible) page?.focusPage?.()
        else page?.inputField?.forceActiveFocus()
    }
    onAiVisibleChanged: if (aiVisible) Qt.callLater(root.focusActiveItem)

    Keys.onPressed: (event) => {
        if (event.modifiers === Qt.ControlModifier) {
            if (root.aiVisible && event.key === Qt.Key_Tab) {
                root.selectAiView(!root.showChat)
                event.accepted = true
            }
            else if (event.key === Qt.Key_PageDown) {
                swipeView.incrementCurrentIndex()
                event.accepted = true;
            }
            else if (event.key === Qt.Key_PageUp) {
                swipeView.decrementCurrentIndex()
                event.accepted = true;
            }
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: sidebarPadding
        }
        spacing: sidebarPadding

        Toolbar {
            visible: tabButtonList.length > 0
            Layout.alignment: Qt.AlignHCenter
            enableShadow: false
            ToolbarTabBar {
                id: tabBar
                Layout.alignment: Qt.AlignHCenter
                tabButtonList: root.tabButtonList
                currentIndex: swipeView.currentIndex
                onActivated: Qt.callLater(root.focusActiveItem)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: swipeView.implicitWidth
            implicitHeight: swipeView.implicitHeight
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1

            SwipeView { // Content pages
                id: swipeView
                anchors.fill: parent
                spacing: 10
                currentIndex: tabBar.currentIndex

                // Basic's SwipeView slides its ListView even on a tab click.
                // Snap to the new controls immediately, while still allowing drags.
                Binding {
                    target: swipeView.contentItem
                    property: "highlightMoveDuration"
                    value: 0
                }

                clip: true
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: swipeView.width
                        height: swipeView.height
                        radius: Appearance.rounding.small
                    }
                }

                // Each delegate has its own lifetime. Changing the translator
                // or anime policy must not recreate an active chat or its draft.
                Repeater { model: root.aiChatEnabled ? 1 : 0; delegate: aiChat }
                Repeater { model: root.translatorEnabled ? 1 : 0; delegate: translator }
                Repeater { model: root.tabButtonList.length ? 0 : 1; delegate: placeholder }
                Repeater { model: root.animeEnabled ? 1 : 0; delegate: anime }
            }
        }

        Component {
            id: aiChat
            ColumnLayout {
                id: aiPane
                spacing: 0

                function focusPage() {
                    if (root.showChat) chat.item?.inputField.forceActiveFocus()
                    else activeUsage.item?.forceActiveFocus()
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 10
                    spacing: 4
                    Repeater {
                        model: [CodexUsage, ClaudeUsage, ZcodeUsage]
                        CodexButton {
                            required property var modelData
                            Layout.preferredWidth: modelData === ClaudeUsage ? 76 : 72
                            text: modelData.client
                            brand: modelData.client.toLowerCase()
                            Accessible.name: modelData.client + " usage"
                            accent: modelData === ClaudeUsage ? Theme.amber : modelData === ZcodeUsage ? Theme.mint : Theme.neon
                            selected: !root.showChat && root.provider === modelData
                            onClicked: root.selectAiView(false, modelData)
                        }
                    }
                    CodexButton {
                        text: Translation.tr("Chat")
                        selected: root.showChat
                        onClicked: root.selectAiView(true)
                    }
                    Item { Layout.fillWidth: true }
                    Parts.Label {
                        visible: !root.showChat
                        Layout.maximumWidth: Math.max(0, aiPane.width - 335)
                        track: 0.4
                        color: root.provider.stale || !root.provider.connected ? Theme.amber : Theme.mint
                        text: root.provider.refreshing ? "Refreshing…" : root.provider.status
                    }
                    Parts.Glyph {
                        visible: !root.showChat
                        enabled: !root.provider.refreshing && root.provider.enabled
                        symbol: "refresh"
                        Accessible.name: "Refresh usage (R)"
                        Accessible.role: Accessible.Button
                        onClicked: root.provider.refreshNow()
                    }
                }

                // Load each view on first use, then keep chat drafts and
                // dashboard filters intact while switching between them.
                readonly property Item activeUsage: root.provider === ZcodeUsage ? zcode : root.provider === ClaudeUsage ? claude : codex
                Loader {
                    id: codex
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !root.showChat && aiPane.activeUsage === codex
                    active: false
                    sourceComponent: CodexDashboard {}
                }
                Loader {
                    id: claude
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !root.showChat && aiPane.activeUsage === claude
                    active: false
                    sourceComponent: CodexDashboard { provider: ClaudeUsage }
                }
                Loader {
                    id: zcode
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !root.showChat && aiPane.activeUsage === zcode
                    active: false
                    sourceComponent: CodexDashboard { provider: ZcodeUsage }
                }
                Loader {
                    id: chat
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.showChat
                    active: false
                    sourceComponent: AiChat {}
                }
                function loadPage() {
                    if (!root.aiVisible) return
                    if (root.showChat) {
                        chat.active = true
                        if (!KeyringStorage.loaded) KeyringStorage.fetchKeyringData()
                    } else activeUsage.active = true
                }
                onActiveUsageChanged: if (activeUsage && !root.showChat) loadPage()
                Component.onCompleted: loadPage()
                Connections {
                    target: root
                    function onShowChatChanged() { aiPane.loadPage() }
                    function onAiVisibleChanged() { aiPane.loadPage() }
                }
            }
        }
        Component {
            id: translator
            Translator {}
        }
        Component {
            id: anime
            Anime {}
        }
        Component {
            id: placeholder
            Item {
                StyledText {
                    anchors.centerIn: parent
                    text: root.animeCloset ? Translation.tr("Nothing") : Translation.tr("Enjoy your empty sidebar...")
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
