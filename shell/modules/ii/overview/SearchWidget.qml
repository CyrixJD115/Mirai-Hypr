pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.island
import qs.parts
import qs.services
import qs.modules.common
import qs.modules.common.functions

// Drawn inside the island's existing frame. Expanding never replaces the input.
Column {
    id: root
    required property var screen
    readonly property bool large: IslandState.expanded
    readonly property string tab: IslandState.tab
    readonly property bool searching: !!IslandState.query
    readonly property real maxHeight: Math.max(120, screen.height - (large ? 220 : 180) - (notice.active ? notice.height + 24 : 0))
    readonly property var p: IslandState.prefix
    width: Math.min(screen.width - 64, large ? (tab === "workspaces" ? 936 : 740) : 554)
    spacing: 10

    function focusSearchInput() { bar.forceFocus() }
    Component.onCompleted: focusSearchInput()

    SearchBar {
        id: bar
        width: parent.width
        onRun: {
            if (IslandState.emojis) emoji.item?.copy()
            else if (results.currentItem) results.currentItem.clicked()
            else if (!root.searching && !root.large) IslandState.expanded = true
        }
        onNavigate: key => {
            if (IslandState.emojis) { emoji.item?.move(key); return }
            if (!results.count) return
            const step = key === Qt.Key_PageUp || key === Qt.Key_PageDown ? Math.max(1, Math.floor(results.height / 48)) : 1
            const next = results.currentIndex + (key === Qt.Key_Up || key === Qt.Key_PageUp ? -step : step)
            results.currentIndex = (next % results.count + results.count) % results.count
        }
        onComplete: {
            if (IslandState.emojis) emoji.item?.copy()
            else if (results.currentItem) {
                LauncherSearch.query = results.currentItem.entry.name
                bar.forceFocus()
            }
        }
        onRemoveEntry: results.currentItem?.entry.actions.find(a => a.name === Translation.tr("Delete"))?.execute()
    }
    RowLayout {
        width: parent.width
        visible: root.large
        spacing: 5
        Repeater {
            model: [
                ["home", "space_dashboard", "Home"],
                ["workspaces", "grid_view", "Desktops"],
                ["emoji", "add_reaction", "Emoji"],
                ["clipboard", "content_paste", "Clipboard"]
            ]
            IslandButton {
                required property var modelData
                Layout.fillWidth: true
                visible: modelData[0] !== "workspaces" || Config.options.overview.enable
                symbol: modelData[1]
                text: root.width > 680 ? modelData[2] : ""
                hint: text ? "" : modelData[2]
                selected: root.tab === modelData[0]
                onClicked: IslandState.select(modelData[0])
            }
        }
        QuickTools {
            Layout.fillWidth: true
            expanded: true
            labels: root.width > 680
        }
    }
    Trace { width: parent.width; strength: 0.6; visible: !timeline.visible }
    TrackProgress {
        id: timeline
        width: parent.width
        visible: bar.nowPlaying && (Live.player?.length ?? 0) > 0
        timestamps: true
    }
    Loader {
        width: parent.width
        visible: active
        active: !root.searching
        sourceComponent: {
            if (!root.large) return home
            switch (root.tab) {
            case "music": return music
            case "lens": return lens
            case "workspaces": return desktops
            default: return home
            }
        }
    }
    Component {
        id: home
        Board { width: root.width; compact: !root.large }
    }
    Component { id: music; MusicSearch {} }
    Component { id: lens; ImageSearch {} }
    Component {
        id: desktops
        OverviewWidget {
            screen: root.screen
            availableWidth: root.width
            availableHeight: root.maxHeight
        }
    }
    Loader {
        id: emoji
        width: parent.width
        visible: active
        active: IslandState.emojis
        sourceComponent: EmojiGrid {
            height: Math.min(root.maxHeight, root.large ? 316 : 172)
        }
    }
    ListView {
        id: results
        visible: root.searching && !IslandState.emojis && count > 0
        width: parent.width
        height: Math.min(root.maxHeight, root.large ? 432 : 216, contentHeight)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: Theme.fast
        spacing: 2
        model: root.searching && !IslandState.emojis ? LauncherSearch.results : []
        // A clipboard refresh can deliver its rows after the model is attached.
        onModelChanged: currentIndex = 0
        onCountChanged: if (count && currentIndex < 0) currentIndex = 0
        delegate: SearchItem {
            required property var modelData
            entry: modelData
            width: results.width
            query: StringUtils.cleanOnePrefix(IslandState.query, [root.p.action, root.p.app, root.p.clipboard, root.p.math, root.p.shellCommand, root.p.webSearch])
        }
    }
    Label {
        visible: root.searching && !IslandState.emojis && !results.count
        width: parent.width; height: 56
        horizontalAlignment: Text.AlignHCenter
        text: IslandState.clipboard ? "No matching clipboard entries" : "No matches"
    }
    RowLayout {
        width: parent.width
        visible: root.large && root.tab === "home"
        spacing: 4
        Repeater {
            model: [[root.p.app,"Apps"], [root.p.math,"Calculate"], [root.p.webSearch,"Web"], [root.p.shellCommand,"Command"], [root.p.action,"Actions"]]
            IslandButton {
                required property var modelData
                Layout.fillWidth: true
                text: modelData[0] + " " + modelData[1]
                implicitHeight: 30
                onClicked: { LauncherSearch.query = modelData[0]; bar.forceFocus() }
            }
        }
    }
    // Keep notification actions reachable while the input owns the keyboard.
    Trace { width: parent.width; strength: 0.5; visible: notice.active }
    Loader {
        id: notice
        active: IslandState.open && Config.options.island.enable && !!Live.note
        visible: active
        width: root.width
        sourceComponent: Note { wide: root.width; compact: true }
    }
}
