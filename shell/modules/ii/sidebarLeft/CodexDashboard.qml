pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import qs
import qs.core
import qs.parts
import qs.modules.common.widgets
import "CodexFormat.js" as Format

// The same snapshot serves the desktop meters and this inspector. Only
// instantiate the visible page and use the time of the most recent poll.
ColumnLayout {
    id: root
    property var provider: CodexUsage
    readonly property bool claude: provider === ClaudeUsage
    readonly property bool zcode: provider === ZcodeUsage
    readonly property bool local: claude || zcode
    spacing: 8
    // A bar meter can keep polling when the panel is hidden. Keep the
    // last frame through close and only rebuild the inspector on return.
    property var snapshot: null
    Binding {
        target: root
        property: "snapshot"
        when: root.provider.dashboardOpen
        value: root.provider.snapshot
        restoreMode: Binding.RestoreNone
    }
    readonly property var usage: snapshot?.usage ?? ({})
    readonly property var stats: snapshot?.analytics ?? ({})
    readonly property var telemetry: snapshot?.telemetry ?? ({})
    readonly property var counts: snapshot?.counts ?? ({})
    readonly property double now: root.provider.preview && usage.lastUpdatedAt ? usage.lastUpdatedAt : root.provider.now
    // Overview cards keep their provider color even when moved to another page.
    readonly property color providerAccent: zcode ? Theme.mint : claude ? Theme.amber : Theme.neon
    readonly property color accent: [providerAccent, Theme.peri, Theme.mint, Theme.amber][page]
    readonly property string notice: {
        if (root.provider.statusMessage) return root.provider.statusMessage
        if (root.zcode) return healthPage.error || ZcodeUsage.apiMessage || ZcodeUsage.refreshError
        if (root.claude) {
            if (healthPage.error) return healthPage.error
            if (ClaudeUsage.refreshError) return ClaudeUsage.refreshError
            if (usage.warning) return usage.warning
            if (snapshot?.indexing) return "Reading local Claude Code activity…"
            if (snapshot && !snapshot.installed) return "Claude Code was not found on PATH."
            if (root.provider.stale) return "Last known limits. Press R to refresh with Claude Code."
            if (snapshot && !root.provider.available) return "Local activity only. Press R to check plan limits."
            return ""
        }
        if (root.provider.status === "Waiting") return ""
        if (root.provider.status === "Signed out") return "Run codex login in a terminal, then refresh."
        if (root.provider.status === "Estimated") return "Local token estimate. Account limits are unavailable."
        if (usage.warning) return usage.warning
        if (root.provider.stale && root.snapshot) return "Showing the last reading. Check your Codex sign-in."
        return ""
    }
    CodexLayout { id: cards; page: root.page; setting: root.zcode ? "zcodeCards" : root.claude ? "claudeCards" : "codexCards" }
    property bool editing: false
    property int page: 0
    property int period: 1
    property string modelFilter: ""
    property string effortFilter: ""
    property var offsets: [0, 0, 0, 0]

    function navigate(next) {
        if (!editing) offsets[page] = scroll.contentY
        page = next
        scroll.position(editing ? 0 : offsets[page])
    }

    function sendToPage(id, target) {
        cards.transfer(id, target)
        navigate(target)
    }

    // A direct request for Usage should show the data, even if the sidebar
    // was last closed in the editor. Edits are already saved as they happen.
    Connections {
        target: root.provider
        function onShowDashboard() {
            if (root.editing) root.toggleEditor()
        }
    }

    function toggleEditor() {
        if (!editing) offsets[page] = scroll.contentY
        editing = !editing
        scroll.position(editing ? 0 : offsets[page])
        forceActiveFocus()
    }

    Keys.onPressed: event => {
        if (event.modifiers !== Qt.NoModifier) return
        switch (event.key) {
        case Qt.Key_E: toggleEditor(); break
        case Qt.Key_Escape:
            if (!editing) return
            toggleEditor()
            break
        case Qt.Key_Right: navigate((page + 1) % 4); break
        case Qt.Key_Left: navigate((page + 3) % 4); break
        case Qt.Key_1: case Qt.Key_2: case Qt.Key_3: case Qt.Key_4: navigate(event.key - Qt.Key_1); break
        case Qt.Key_R: if (!root.provider.refreshing && root.provider.enabled) root.provider.refreshNow(); break
        case Qt.Key_PageUp: scroll.position(scroll.contentY - scroll.height * 0.9); break
        case Qt.Key_PageDown: scroll.position(scroll.contentY + scroll.height * 0.9); break
        case Qt.Key_Home: scroll.position(0); break
        case Qt.Key_End: scroll.position(scroll.contentHeight); break
        case Qt.Key_Up: scroll.position(scroll.contentY - 40); break
        case Qt.Key_Down: scroll.position(scroll.contentY + 40); break
        default: return
        }
        event.accepted = true
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        spacing: 0
        Repeater {
            model: cards.titles
            CodexButton {
                required property int index
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                tab: true
                text: modelData
                accent: root.accent
                selected: index === root.page
                onClicked: if (selected) scroll.position(0); else root.navigate(index)
            }
        }
    }
    Label {
        visible: !!text
        text: root.notice
        Layout.fillWidth: true
        Layout.leftMargin: 12
        Layout.rightMargin: 12
        color: Theme.amber
        wrapMode: Text.Wrap
        track: 0
    }

    Flickable {
        id: scroll
        Layout.fillHeight: true
        Layout.fillWidth: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: panel.height
        flickableDirection: Flickable.VerticalFlick
        Controls.ScrollBar.vertical: StyledScrollBar {}

        function position(y) {
            cancelFlick()
            contentY = Math.max(0, Math.min(y, contentHeight - height))
        }
        Loader {
            id: panel
            x: 10
            width: Math.max(0, scroll.width - 20)
            sourceComponent: root.editing ? editor : !root.snapshot ? waiting : cardList
        }
        Label {
            visible: !!panel.item && panel.height === 0 && !root.editing
            x: 12
            width: scroll.width - 24
            text: "No visible cards. Choose Edit to show more."
            track: 0
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 12
        Layout.rightMargin: 12
        Layout.bottomMargin: 6
        Label {
            Layout.fillWidth: true
            track: 0
            text: root.usage.lastUpdatedAt ? "Updated " + Format.timestamp(root.usage.lastUpdatedAt, Settings.o.clock24)
                                          : root.zcode ? "ZCode · Local activity" : root.snapshot ? "Account reading unavailable" : root.claude ? "Claude Code" : "Codex CLI"
        }
        CodexButton {
            visible: root.claude && !root.editing
            text: "/usage"
            Accessible.name: "Open /usage in Claude Code"
            enabled: healthPage.canLaunch
            onClicked: healthPage.launch("", "usage")
        }
        CodexButton {
            text: root.editing ? "Done" : "Edit"
            Accessible.name: root.editing ? "Finish editing cards" : "Edit cards (E)"
            selected: root.editing
            onClicked: root.toggleEditor()
        }
        CodexButton {
            visible: scroll.contentHeight > scroll.height
            text: scroll.atYEnd ? "Back to top" : "More ↓"
            onClicked: scroll.position(scroll.atYEnd ? 0 : scroll.contentY + scroll.height * 0.9)
        }
    }

    Component {
        id: editor
        CodexCard {
            title: "Arrange cards"
            detail: "Saved automatically"
            accent: root.accent
            Repeater {
                model: cards.order
                ColumnLayout {
                    id: entry
                    required property int index
                    required property string modelData
                    readonly property string name: cards.labels[modelData] ?? ""
                    readonly property bool shown: cards.shown(modelData)
                    Layout.fillWidth: true
                    property bool choosing: false
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: entry.name
                            color: entry.shown ? Theme.fg : Theme.dim
                            track: 0
                            font.pixelSize: 12
                        }
                        CodexButton {
                            text: "↑"
                            Accessible.name: "Move " + entry.name + " up"
                            enabled: entry.index > 0
                            onClicked: cards.move(entry.index, -1)
                        }
                        CodexButton {
                            text: "↓"
                            Accessible.name: "Move " + entry.name + " down"
                            enabled: entry.index + 1 < cards.order.length
                            onClicked: cards.move(entry.index, 1)
                        }
                        CodexButton {
                            text: entry.shown ? "Hide" : "Show"
                            Accessible.name: text + " " + entry.name
                            selected: !entry.shown
                            onClicked: cards.toggle(entry.modelData)
                        }
                        CodexButton {
                            text: entry.choosing ? "Cancel" : "Move…"
                            Accessible.name: "Move " + entry.name + " to another page"
                            selected: entry.choosing
                            onClicked: entry.choosing = !entry.choosing
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: entry.choosing
                        Repeater {
                            model: cards.titles
                            CodexButton {
                                required property int index
                                required property string modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                text: modelData
                                enabled: index !== root.page
                                onClicked: root.sendToPage(entry.modelData, index)
                            }
                        }
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                text: "Cards appear when their data is available."
                wrapMode: Text.Wrap
                track: 0
            }
            RowLayout {
                Layout.fillWidth: true
                CodexButton { text: "Restore this page"; enabled: cards.changed; onClicked: cards.restore() }
                Item { Layout.fillWidth: true }
                CodexButton { text: "Restore all"; enabled: cards.customized; onClicked: cards.restoreAll() }
            }
        }
    }

    component Metrics: RowLayout {
        id: metrics
        required property var items
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: metrics.items
            Rectangle {
                id: reading
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 55
                radius: 6
                color: Qt.alpha(root.accent, 0.075)
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 4
                    spacing: 3
                    Label {
                        text: reading.modelData[1] ?? "—"
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        color: Theme.fg
                        font.pixelSize: 14
                        font.bold: true
                        track: 0
                    }
                    Label {
                        text: reading.modelData[0]
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: 11
                        track: 0
                    }
                }
            }
        }
    }

    Component {
        id: waiting
        CodexCard {
            title: root.provider.status === "Waiting" ? "Fetching usage…" : root.zcode ? "ZCode Usage" : root.claude ? "Claude Usage" : "Codex Usage"
            Label {
                Layout.fillWidth: true
                track: 0
                wrapMode: Text.Wrap
                text: root.zcode ? "Reading the GLM model catalog and local ZCode activity."
                    : root.claude ? "Reading Claude Code's local settings, plan limits and activity."
                    : "This dashboard reads account limits and local activity from codex-usage-helper. Sign in with the Codex CLI and refresh when the helper is running."
            }
            RowLayout {
                CodexButton {
                    text: "Start helper"
                    visible: !root.local && !root.provider.connected && root.provider.enabled
                    onClicked: CodexUsage.startHelper()
                }
                CodexButton {
                    text: "Refresh"
                    enabled: !root.provider.refreshing && root.provider.enabled
                    onClicked: root.provider.refreshNow()
                }
            }
        }
    }

    QtObject {
        id: summary
        readonly property var limits: root.usage.limits ?? []
        readonly property var pace: root.stats.quotaPace
        readonly property color tone: !root.provider.available || root.provider.stale ? Theme.amber :
                                       root.provider.remaining <= 0.1 ? Theme.rose : root.provider.remaining <= 0.25 ? Theme.amber : root.providerAccent
        readonly property bool estimated: root.usage.source === "Local activity estimate"
        readonly property var remaining: estimated && root.usage.budgetTokens > 0 ? root.usage.percentRemaining
                                         : root.provider.available ? root.provider.remaining : null
    }

    QtObject {
        id: activityPage
        readonly property var window: root.stats.windows?.[["today", "sevenDays", "thirtyDays"][root.period]]
        readonly property var days: (root.stats.daily ?? []).slice(-[1, 7, 30][root.period])
        readonly property var projects: window?.projects ?? (root.stats.projects ?? []).slice(0, 6)
        readonly property real projectPeak: projects.reduce((peak, row) => Math.max(peak, row.tokens), 1)
        readonly property var hours: Format.hourBuckets(window?.hourly ?? root.stats.hourly ?? [])
        readonly property var total: [root.stats.todayTokens, root.stats.last7DaysTokens, root.stats.last30DaysTokens][root.period]
    }

    QtObject {
        id: breakdown
        readonly property var rows: root.stats.models ?? []
        readonly property var choices: [...new Set(rows.map(row => row.model))]
        readonly property string filter: choices.includes(root.modelFilter) ? root.modelFilter : ""
        readonly property var byModel: rows.filter(row => !filter || row.model === filter)
        readonly property var efforts: [...new Set(byModel.map(row => row.reasoningEffort).filter(Boolean))]
        readonly property string effort: efforts.includes(root.effortFilter) ? root.effortFilter : ""
        readonly property var filtered: byModel.filter(row => !effort || row.reasoningEffort === effort)
        readonly property real total: filtered.reduce((sum, row) => sum + row.tokens, 0)
        readonly property var usage: root.telemetry.observedUsage
    }

    QtObject {
        id: healthPage
        readonly property var workspace: root.stats.workspaceHealth
        readonly property var sessions: root.snapshot?.sessions ?? []
        readonly property bool canLaunch: root.provider.connected && !root.provider.preview && !opening && (!root.local || !!root.snapshot?.installed)
        property bool opening: false
        property string error: ""
        function launch(id, mode) {
            if (!canLaunch) return
            error = ""
            opening = true
            root.provider.openSession(id, mode, (ok, message) => {
                opening = false
                if (!ok) error = message || "Could not open this chat."
                else if (root.zcode && root.provider.dashboardOpen) GlobalStates.sidebarLeftOpen = false
            })
        }
    }

    // Moving a card changes only which page loads it. Activity controls
    // follow the associated cards, and a hidden card has no running view.
    Component {
        id: cardList
        ColumnLayout {
            id: list
            spacing: 8
            readonly property var templates: ({
                allowance: allowanceCard, metrics: metricsCard, trend: trendCard,
                resets: resetsCard, pace: paceCard, context: contextCard,
                defaults: root.zcode ? zcodeDefaults : root.claude ? claudeDefaults : defaultsCard,
                daily: dailyCard, hourly: hourlyCard, projects: projectsCard, estimates: estimatesCard,
                catalog: catalogCard, mix: mixCard, samples: samplesCard, sessions: sessionsCard,
                api: apiCard, workspace: workspaceCard, sources: sourcesCard
            })
            function available(id) {
                if (root.snapshot?.indexing) return id === "allowance" || id === "defaults"
                switch (id) {
                case "api": return !!root.snapshot?.api
                case "allowance": return !root.zcode || !!summary.limits.length
                case "trend": return (root.stats.daily ?? []).slice(-7).some(day => day.tokens > 0)
                case "defaults": return root.zcode || !!(root.snapshot?.modelSettings || root.snapshot?.availableModels?.length)
                case "pace": return !!summary.pace && !summary.estimated && root.provider.available
                case "context": return root.stats.contextPercent != null
                case "projects": return !!activityPage.projects.length
                case "estimates": return root.stats.dailyGoalTokens > 0 || activityPage.window?.cost != null
                case "samples": return !!breakdown.usage?.totalTokens
                case "workspace": return healthPage.workspace?.repositoryCount > 0
                default: return true
                }
            }
            RowLayout {
                visible: cards.visibleCards.some(id => id in cards.defaults.activity && list.available(id))
                Layout.fillWidth: true
                Repeater {
                    model: ["Today", "7 days", "30 days"]
                    CodexButton {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: modelData
                        selected: root.period === index
                        accent: root.accent
                        enabled: !!root.stats.windows || index === 1
                        onClicked: root.period = index
                    }
                }
            }
            Repeater {
                model: cards.visibleCards
                Loader {
                    required property string modelData
                    Layout.fillWidth: true
                    active: list.available(modelData)
                    visible: active
                    sourceComponent: list.templates[modelData]
                }
            }
        }
    }

    Component {
        id: allowanceCard
        CodexCard {
            accent: summary.tone
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.tint(Theme.bg, Qt.alpha(summary.tone, 0.17)) }
                GradientStop { position: 1; color: Qt.tint(Theme.bg, Qt.alpha(Theme.violet, 0.1)) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 15
                Ring {
                    Layout.preferredWidth: 86
                    Layout.preferredHeight: 86
                    value: summary.remaining ?? 0
                    tone: summary.tone
                    thickness: 5
                    segments: 48
                    Column {
                        anchors.centerIn: parent
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: Theme.fg
                            font.bold: true
                            font.pixelSize: 21
                            text: Format.percent(summary.remaining)
                            track: 0
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: summary.estimated ? "budget" : "left"; track: 0 }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label {
                        Layout.fillWidth: true
                        text: summary.estimated ? "Local budget" : [root.usage.planType?.toUpperCase(), summary.limits[0]?.name || "Account allowance"].filter(Boolean).join("  ·  ")
                        color: summary.tone
                        font.bold: true
                        track: 0.5
                    }
                    Label {
                        Layout.fillWidth: true
                        text: summary.estimated ? Format.compact(root.usage.windowUsedTokens) + " tokens used" : root.provider.available ? Format.reset(root.usage.resetAt, root.now) : "No account data"
                        font.bold: true
                        font.pixelSize: 18
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 12
                        color: Theme.fg
                        track: 0
                    }
                    Label {
                        Layout.fillWidth: true
                        text: summary.estimated ? Format.compact(root.usage.budgetTokens) + " token budget" : Format.timestamp(root.usage.resetAt, Settings.o.clock24)
                        track: 0
                    }
                    Label { Layout.fillWidth: true; visible: !!text; text: root.usage.resetCreditTitle || ""; color: Theme.amber; track: 0 }
                }
            }
            Repeater {
                model: summary.limits.slice(1)
                Meter {
                    required property var modelData
                    Layout.fillWidth: true
                    name: modelData.name + (modelData.resetAt ? "  ·  " + Format.reset(modelData.resetAt, root.now) : "")
                    value: modelData.percentRemaining
                    said: Format.percent(value) + " left"
                    tone: value <= 0.2 ? Theme.amber : root.providerAccent
                }
            }
        }
    }

    Component {
        id: metricsCard
        Metrics {
            items: [
                ...(root.usage.creditsBalance != null ? [["Credits", root.usage.creditsBalance]] : []),
                ...(!root.local || root.usage.windowUsedTokens != null ? [["Window", Format.compact(root.usage.windowUsedTokens)]] : []),
                ["Today", Format.compact(root.usage.todayUsedTokens)],
                [root.local ? "Turns · 30d" : "Tasks", root.counts.taskCount],
                ["Chats", root.counts.chatCount]
            ]
        }
    }

    Component {
        id: trendCard
        RowLayout {
            id: trend
            readonly property var days: (root.stats.daily ?? []).slice(-7)
            readonly property real peak: days.reduce((max, d) => Math.max(max, d.tokens), 0)
            readonly property var delta: root.stats.todayVsPreviousDay
            Layout.fillWidth: true
            spacing: 3
            Label { text: "Local tokens"; track: 0; Layout.rightMargin: 6 }
            Repeater {
                model: trend.days
                Rectangle {
                    required property var modelData
                    required property int index
                    Layout.alignment: Qt.AlignBottom
                    implicitWidth: 6
                    implicitHeight: Math.max(1, 18 * modelData.tokens / Math.max(trend.peak, 1))
                    radius: 1
                    color: Qt.alpha(root.providerAccent, index === trend.days.length - 1 ? 1 : 0.45)
                }
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: trend.delta == null ? "Last 7 days" : (trend.delta > 0 ? "+" : "") + Format.percent(trend.delta) + " vs yesterday"
                track: 0
            }
        }
    }

    Component {
        id: defaultsCard
        CodexDefaults {
            snapshot: root.snapshot
        }
    }

    Component {
        id: apiCard
        ZcodeApi { api: root.snapshot?.api }
    }

    Component {
        id: resetsCard
        ZcodeResets {
            snapshot: root.snapshot
            enabled: !healthPage.opening
            onRequested: mode => healthPage.launch("", mode)
        }
    }

    Component {
        id: zcodeDefaults
        ZcodeDefaults { snapshot: root.snapshot }
    }

    Component {
        id: claudeDefaults
        ClaudeDefaults { snapshot: root.snapshot }
    }

    Component {
        id: paceCard
        CodexCard {
            title: "Quota pace"
            detail: summary.pace?.willLastToReset == null ? "Estimating" : summary.pace.willLastToReset ? "On track" : "May run out"
            accent: summary.pace?.willLastToReset === false ? Theme.amber : root.providerAccent
            Metrics {
                items: [
                    ["Safe / hour", root.usage.resetAt > root.now ? (root.provider.remaining * 360000 / (root.usage.resetAt - root.now)).toFixed(1) + "%" : "—"],
                    ["Used / hour", summary.pace?.percentPerHour == null ? "—" : summary.pace.percentPerHour.toFixed(1) + "%"],
                    ["Tokens / min", Format.compact(root.stats.burnPerMinute)]
                ]
            }
        }
    }

    Component {
        id: contextCard
        CodexCard {
            title: "Context"
            accent: root.providerAccent
            detail: root.telemetry.currentModel ?? ""
            Meter {
                Layout.fillWidth: true
                name: "Latest turn"
                tone: root.providerAccent
                value: root.stats.contextPercent ?? 0
                said: Format.compact(root.telemetry.latestContextUsage?.totalTokens) + " / " + Format.compact(root.telemetry.latestContextWindow) + "  ·  " + Format.percent(value)
            }
            Meter {
                Layout.fillWidth: true
                visible: root.stats.peakContextPercent != null
                name: "Peak"
                value: root.stats.peakContextPercent ?? 0
                tone: Theme.peri
            }
        }
    }

    Component {
        id: dailyCard
        CodexChart {
            title: "Daily activity"
            detail: Format.compact(activityPage.total) + " local tokens"
            accent: root.accent
            rows: activityPage.days
        }
    }

    Component {
        id: hourlyCard
        CodexChart {
            title: "Hourly activity"
            detail: "Local time"
            accent: root.accent
            rows: activityPage.hours
            hourly: true
        }
    }

    Component {
        id: projectsCard
        CodexCard {
            title: "Projects"
            accent: root.accent
            detail: "Top " + activityPage.projects.length
            Repeater {
                model: activityPage.projects
                Meter {
                    required property var modelData
                    Layout.fillWidth: true
                    name: modelData.name
                    value: modelData.tokens / activityPage.projectPeak
                    said: Format.compact(modelData.tokens) + "  ·  " + modelData.eventCount + " turns"
                    tone: root.accent
                }
            }
        }
    }

    Component {
        id: estimatesCard
        CodexCard {
            title: "Local estimates"
            accent: root.accent
            detail: activityPage.window?.cost != null ? "API equivalent  $" + activityPage.window.cost.toFixed(2) : ""
            Meter {
                visible: root.stats.dailyGoalTokens > 0
                Layout.fillWidth: true
                name: "Today's goal"
                value: root.stats.todayTokens / (root.stats.dailyGoalTokens || 1)
                said: Format.compact(root.stats.todayTokens) + " / " + Format.compact(root.stats.dailyGoalTokens) + " tokens"
                tone: root.accent
            }
        }
    }

    Component {
        id: catalogCard
        CodexCard {
            title: "Available GLM models"
            detail: root.snapshot?.catalogSource ?? ""
            accent: root.accent
            Label {
                visible: !root.snapshot?.availableModels?.length
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                track: 0
                text: "Choose a GLM connection in ZCode and press R to refresh."
            }
            Repeater {
                model: root.snapshot?.availableModels ?? []
                ColumnLayout {
                    id: entry
                    required property var modelData
                    readonly property bool chosen: root.snapshot?.modelSettings?.model === modelData.id
                    Layout.fillWidth: true
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: entry.modelData.id + (entry.chosen ? "  ·  Default" : "")
                            color: entry.chosen ? Theme.mint : Theme.fg
                            font.pixelSize: 12
                            track: 0
                        }
                        Label {
                            visible: !!entry.modelData.context
                            text: Format.compact(entry.modelData.context) + " context"
                            track: 0
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: entry.modelData.efforts.map(level => level.charAt(0).toUpperCase() + level.slice(1)).join("  ·  ")
                        visible: !!text
                        track: 0
                    }
                }
            }
        }
    }

    Component {
        id: mixCard
        CodexCard {
            title: "Model mix"
            detail: "30 days  ·  " + Format.compact(breakdown.total) + " tokens"
            accent: root.accent
            Label {
                visible: !breakdown.rows.length
                text: "No model activity yet."
                track: 0
            }
            GridLayout {
                visible: breakdown.choices.length > 1
                Layout.fillWidth: true
                columns: Math.max(1, Math.floor(width / 130))
                Repeater {
                    model: ["", ...breakdown.choices]
                    CodexButton {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: modelData || "All models"
                        selected: breakdown.filter === modelData
                        accent: root.accent
                        onClicked: { root.modelFilter = modelData; root.effortFilter = "" }
                    }
                }
            }
            GridLayout {
                visible: breakdown.efforts.length > 1
                Layout.fillWidth: true
                columns: Math.max(1, Math.floor(width / 90))
                Repeater {
                    model: ["", ...breakdown.efforts]
                    CodexButton {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: modelData || "All efforts"
                        selected: breakdown.effort === modelData
                        accent: root.accent
                        onClicked: root.effortFilter = modelData
                    }
                }
            }
            Repeater {
                model: breakdown.filtered
                Meter {
                    required property var modelData
                    Layout.fillWidth: true
                    name: [modelData.model, modelData.reasoningEffort].filter(Boolean).join("  ·  ")
                    value: modelData.tokens / Math.max(1, breakdown.total)
                    said: Format.compact(modelData.tokens) + "  ·  " + Format.percent(value)
                    tone: root.accent
                }
            }
        }
    }

    Component {
        id: samplesCard
        CodexCard {
            title: "Recent samples"
            detail: "All models  ·  " + root.telemetry.eventCount + " events"
            accent: root.accent
            Metrics {
                items: [
                    ["Input", Format.compact(breakdown.usage?.inputTokens)],
                    ["Cached", Format.compact(breakdown.usage?.cachedInputTokens)],
                    ["Output", Format.compact(breakdown.usage?.outputTokens)],
                    ["Reasoning", Format.compact(breakdown.usage?.reasoningOutputTokens)]
                ]
            }
            Meter {
                Layout.fillWidth: true
                name: "Cached input"
                value: (breakdown.usage?.cachedInputTokens || 0) / (breakdown.usage?.inputTokens || 1)
                tone: root.accent
            }
        }
    }

    Component {
        id: sessionsCard
        CodexCard {
            title: "Recent chats"
            detail: root.counts.activeCount != null ? root.counts.activeCount + " active" : ""
            accent: root.accent
            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; track: 0; text: !healthPage.sessions.length ? "No indexed chats yet" : root.zcode ? "Recent GLM tasks" : "Resume in Konsole" }
                CodexButton {
                    text: root.zcode ? "Open ZCode" : root.claude ? "New Claude CLI" : "New Codex CLI"
                    enabled: healthPage.canLaunch
                    onClicked: healthPage.launch("", "new")
                }
            }
            Label {
                Layout.fillWidth: true
                text: healthPage.error
                visible: !!text && !root.local
                color: Theme.amber
                track: 0
                wrapMode: Text.Wrap
            }
            Repeater {
                model: healthPage.sessions
                RowLayout {
                    id: session
                    required property var modelData
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            Layout.fillWidth: true
                            text: session.modelData.title || session.modelData.projectName || "Untitled chat"
                            color: Theme.fg
                            font.pixelSize: 12
                            track: 0
                        }
                        Label {
                            Layout.fillWidth: true
                            text: session.modelData.projectName + "  ·  " + Format.timestamp(session.modelData.modifiedAt, Settings.o.clock24)
                            track: 0
                        }
                    }
                    CodexButton {
                        visible: !root.zcode
                        text: "Read"
                        enabled: healthPage.canLaunch
                        onClicked: healthPage.launch(session.modelData.id, "transcript")
                    }
                    CodexButton {
                        text: root.zcode ? "Open" : "Resume"
                        enabled: healthPage.canLaunch && (!root.zcode || !!root.snapshot?.linked)
                        onClicked: healthPage.launch(session.modelData.id, "resume")
                    }
                }
            }
        }
    }

    Component {
        id: workspaceCard
        CodexCard {
            title: "Workspace"
            detail: [healthPage.workspace?.activeProject, healthPage.workspace?.activeBranch].filter(Boolean).join("  ·  ")
            accent: root.accent
            Metrics {
                items: [
                    ["Repositories", healthPage.workspace?.repositoryCount],
                    ["Dirty repos", healthPage.workspace?.dirtyRepositoryCount],
                    ["Dirty files", healthPage.workspace?.dirtyFileCount]
                ]
            }
        }
    }

    Component {
        id: sourcesCard
        CodexCard {
            title: "Data sources"
            detail: root.snapshot?.helper?.version ? "Helper " + root.snapshot.helper.version : ""
            accent: root.accent
            Label {
                Layout.fillWidth: true
                text: root.usage.source ?? "No account data"
                track: 0
                wrapMode: Text.Wrap
            }
            Repeater {
                model: root.stats.sourceStatuses ?? []
                ColumnLayout {
                    id: source
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 2
                    Label {
                        Layout.fillWidth: true
                        text: source.modelData.title + "  ·  " + source.modelData.state
                        color: source.modelData.state === "Ready" ? Theme.mint : Theme.fg
                        track: 0
                    }
                    Label { Layout.fillWidth: true; text: source.modelData.detail; track: 0; wrapMode: Text.Wrap }
                }
            }
        }
    }
}
