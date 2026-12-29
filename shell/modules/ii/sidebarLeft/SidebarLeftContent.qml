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
    property bool showAgents: false
    readonly property bool showUsage: !showChat && !showAgents
    readonly property bool aiVisible: GlobalStates.sidebarLeftOpen && aiChatEnabled && swipeView.currentIndex === 0

    // Repeaters can create the last page first. Select the first tab once
    // all pages exist, then keep the user's selection across sidebar opens.
    Component.onCompleted: swipeView.setCurrentIndex(0)

    readonly property bool usageOpen: aiVisible && showUsage && !GlobalStates.screenLocked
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
        function onShowAgents() {
            if (!root.aiChatEnabled) return
            root.selectAiView(false, undefined, true)
            swipeView.setCurrentIndex(0)
            GlobalStates.sidebarLeftOpen = true
        }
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
    function selectAiView(chat, source, agents) {
        if (source) root.provider = source
        root.showChat = chat
        root.showAgents = !!agents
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
                    // Usage, agents, chat and round again.
                root.selectAiView(root.showAgents, undefined, root.showUsage)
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
                    else if (root.showAgents) agents.item?.focusPage()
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
                            selected: root.showUsage && root.provider === modelData
                            onClicked: root.selectAiView(false, modelData)
                        }
                    }
                    CodexButton {
                        text: Translation.tr("Agents")
                        selected: root.showAgents
                        onClicked: root.selectAiView(false, undefined, true)
                    }
                    CodexButton {
                        text: Translation.tr("Chat")
                        selected: root.showChat
                        onClicked: root.selectAiView(true)
                    }
                    Item { Layout.fillWidth: true }
                    Parts.Glyph {
                        visible: root.showUsage
                        enabled: !root.provider.refreshing && root.provider.enabled
                        symbol: "refresh"
                        Accessible.name: "Refresh usage (R)"
                        Accessible.role: Accessible.Button
                        onClicked: root.provider.refreshNow()
                    }
                }

                Parts.Label {
                    visible: root.showUsage
                    Layout.alignment: Qt.AlignRight
                    Layout.rightMargin: 12
                    Layout.topMargin: -8
                    Layout.maximumWidth: aiPane.width - 24
                    track: 0.4
                    color: root.provider.stale || !root.provider.connected ? Theme.amber : Theme.mint
                    text: root.provider.refreshing ? "Refreshing…" : root.provider.status
                }

                // Load each view on first use, then keep chat drafts and
                // dashboard filters intact while switching between them.
                readonly property Item activeUsage: root.provider === ZcodeUsage ? zcode : root.provider === ClaudeUsage ? claude : codex
                Loader {
                    id: codex
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.showUsage && aiPane.activeUsage === codex
                    active: false
                    sourceComponent: CodexDashboard {}
                }
                Loader {
                    id: claude
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.showUsage && aiPane.activeUsage === claude
                    active: false
                    sourceComponent: CodexDashboard { provider: ClaudeUsage }
                }
                Loader {
                    id: zcode
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.showUsage && aiPane.activeUsage === zcode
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
                Loader {
                    id: agents
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.showAgents
                    active: false
                    sourceComponent: AgentsPage {
                        seen: root.aiVisible && root.showAgents && !GlobalStates.screenLocked
                        onChat: root.selectAiView(true)
                    }
                }
                function loadPage() {
                    if (!root.aiVisible) return
                    if (root.showChat) {
                        chat.active = true
                        if (!KeyringStorage.loaded) KeyringStorage.fetchKeyringData()
                    } else if (root.showAgents) agents.active = true
                    else activeUsage.active = true
                }
                onActiveUsageChanged: if (activeUsage && root.showUsage) loadPage()
                Component.onCompleted: loadPage()
                Connections {
                    target: root
                    function onShowChatChanged() { aiPane.loadPage() }
                    function onShowAgentsChanged() { aiPane.loadPage() }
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
