pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs.modules.common
import qs.core
import qs.island
import qs.parts
import qs.services
import qs.modules.common.widgets

RowLayout {
    id: root
    spacing: 5
    height: 40
    readonly property var p: IslandState.prefix
    readonly property string q: IslandState.query
    readonly property bool large: IslandState.expanded
    property bool searchRequested: false
    // Leave a paused track resumable here even after the passive pill tucks away.
    readonly property bool resumable: Live.cfg.enable && Live.cfg.media
        && Live.player?.playbackState === MprisPlaybackState.Paused && !!Live.player.trackTitle
    readonly property bool nowPlaying: !large && (Live.hasSong || resumable)
        && !searchRequested && !input.text && !input.preeditText
    onLargeChanged: searchRequested = false
    onQChanged: searchRequested = false
    signal navigate(int key)
    signal run()
    signal complete()
    signal removeEntry()

    function forceFocus() {
        input.forceActiveFocus()
        input.cursorPosition = input.length
    }
    Connections {
        target: IslandState
        function onRefocus() { root.searchRequested = false; root.forceFocus() }
    }

    MaterialSymbol {
        visible: !root.nowPlaying
        Layout.preferredWidth: 36
        horizontalAlignment: Text.AlignHCenter
        iconSize: 23
        color: Theme.neon
        text: {
            if (IslandState.emojis) return "add_reaction"
            if (IslandState.clipboard) return "content_paste_search"
            if (root.q.startsWith(root.p.math)) return "calculate"
            if (root.q.startsWith(root.p.action)) return "settings_suggest"
            if (root.q.startsWith(root.p.app)) return "apps"
            if (root.q.startsWith(root.p.shellCommand)) return "terminal"
            if (root.q.startsWith(root.p.webSearch)) return "travel_explore"
            return "search"
        }
    }
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 38
        Layout.minimumWidth: 20
        Layout.preferredWidth: 200
        Layout.rightMargin: 8
        // Keep the input focused under the track so typing, paste and IME
        // composition reveal the same query without losing the first character.
        TextInput {
            id: input
            anchors.fill: parent
            opacity: root.nowPlaying ? 0 : 1
            focus: true
            clip: true
            text: LauncherSearch.query
            onTextEdited: LauncherSearch.query = text
            color: Theme.fg
            selectionColor: Theme.steel
            selectedTextColor: Theme.fg
            font.family: Appearance.font.family.main
            font.pixelSize: root.large ? 16 : 14
            verticalAlignment: TextInput.AlignVCenter
            Label {
                anchors.fill: parent
                visible: !input.text && !input.preeditText
                text: Translation.tr("Search, calculate or run")
                font: input.font
            }
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) IslandState.close()
                else if (e.key === Qt.Key_Down || e.key === Qt.Key_Up || e.key === Qt.Key_PageUp || e.key === Qt.Key_PageDown
                      || (IslandState.emojis && (e.key === Qt.Key_Right || e.key === Qt.Key_Left))) root.navigate(e.key)
                else if (e.key === Qt.Key_Delete && e.modifiers === Qt.ShiftModifier) root.removeEntry()
                else if (e.key === Qt.Key_Tab) root.complete()
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.run()
                else return
                e.accepted = true
            }
        }
        Loader {
            anchors.fill: parent
            active: root.nowPlaying
            sourceComponent: CompactTrack {
                onSearch: { root.searchRequested = true; root.forceFocus() }
            }
        }
    }
    IslandButton {
        visible: !root.large
        symbol: "add_reaction"; hint: "Emoji"
        selected: IslandState.emojis
        onClicked: IslandState.select(selected ? "home" : "emoji")
    }
    IslandButton {
        visible: !root.large
        symbol: "content_paste"; hint: "Clipboard history"
        selected: IslandState.clipboard
        onClicked: IslandState.select(selected ? "home" : "clipboard")
    }
    QuickTools { visible: !root.large }
    IslandButton {
        symbol: root.large ? "collapse_content" : "expand_content"
        hint: root.large ? "Compact island" : "Expand island"
        onClicked: IslandState.expanded = !IslandState.expanded
    }
    IslandButton { visible: root.large; symbol: "close"; hint: "Close"; tone: Theme.rose; onClicked: IslandState.close() }
}
