import QtQuick
import qs.modules.common
import qs.core
import qs.parts
import qs.modules.common.widgets as C

// Shared by Arrange, the spread overlay and the compact panel. Adding
// always makes a new instance. Counts refer to the destination surface.
Item {
    id: root
    required property string screenName
    signal add(string kind)
    signal dismiss()
    property real limit: 380
    property bool mine: false
    readonly property int columns: Math.max(1, Math.floor(width / 180))
    readonly property var results: {
        const words = search.text.toLowerCase().trim().split(/\s+/)
        return Object.values(Widgets.types).filter(t => {
            const haystack = [t.name, t.title, t.help, t.category, ...(t.keywords ?? [])].join(" ").toLowerCase()
            return (!mine || t.own) && words.every(s => haystack.includes(s))
        })
    }
    readonly property var selected: results[grid.currentIndex] ?? null
    implicitHeight: 108 + Math.max(1, Math.floor((limit - 108) / 52)) * 52
    function start() { search.forceActiveFocus(); Widgets.learn() }
    function choose(t) { if (t && !t.broken) root.add(t.name) }
    function step(delta) {
        grid.currentIndex = Math.max(0, Math.min(results.length - 1, grid.currentIndex + delta))
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
    }
    onResultsChanged: { grid.currentIndex = results.length ? 0 : -1; grid.positionViewAtBeginning() }

    Rectangle {
        radius: Style.between(0, 10)
        height: 34; anchors { left: parent.left; right: actions.left; rightMargin: 10 }
        color: Qt.alpha(Theme.neon, 0.045)
        border.color: Qt.alpha(Theme.neon, search.activeFocus ? 0.7 : 0.25)
        C.MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; x: 9; text: "search"; color: Theme.neon; iconSize: 17 }
        TextInput {
            id: search
            anchors { fill: parent; leftMargin: 34; rightMargin: 10 }
            verticalAlignment: TextInput.AlignVCenter; selectByMouse: true; clip: true
            color: Theme.fg; font { family: Appearance.font.family.main; pixelSize: 12 }
            Label { anchors.fill: parent; text: "Find a widget"; visible: !search.text; track: 0 }
            Keys.onDownPressed: root.step(1)
            Keys.onUpPressed: root.step(-1)
            Keys.onEscapePressed: { if (text) clear(); else root.dismiss() }
            onAccepted: root.choose(root.selected)
        }
    }
    Row {
        id: actions
        anchors.right: parent.right; y: 3
        TextButton { text: "Mine"; size: 10; on: root.mine; onClicked: root.mine = !root.mine }
        Glyph { symbol: "refresh"; size: 16; onClicked: Widgets.refresh() }
    }
    GridView {
        id: grid
        anchors { top: parent.top; topMargin: 46; bottom: details.top; left: parent.left; right: parent.right }
        model: root.results
        cellWidth: width / root.columns; cellHeight: 52
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlightFollowsCurrentItem: false
        clip: true
        delegate: Item {
            id: tile
            required property int index
            required property var modelData
            readonly property int total: Widgets.list.filter(w => w.kind === modelData.name &&
                (root.screenName === "gamebar" ? w.screen === "gamebar" : !w.screen || w.screen === root.screenName)).length
            readonly property bool selected: grid.currentIndex === index
            readonly property bool branded: !modelData.own && ["codex", "claude", "zcode"].includes(modelData.name)
            readonly property color ink: modelData.broken ? Theme.rose : selected ? Theme.neon : Theme.fg
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle {
                radius: Style.between(0, 10)
                anchors { fill: parent; margins: 3 }
                color: Qt.alpha(tile.ink, hit.pressed ? 0.16 : tile.selected ? 0.09 : 0.035)
                border.color: Qt.alpha(tile.ink, tile.selected ? 0.6 : 0.1)
                Loader {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    active: tile.branded
                    sourceComponent: ProviderLogo { brand: tile.modelData.name; size: 20 }
                }
                C.MaterialSymbol {
                    visible: !tile.branded
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 20
                    text: tile.modelData.symbol || "widgets"
                    color: tile.ink
                }
                Label {
                    anchors { left: parent.left; leftMargin: 40; right: plus.left; rightMargin: 3; verticalCenter: parent.verticalCenter }
                    color: tile.ink; track: 0; text: tile.modelData.title
                }
                Label {
                    id: plus
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: tile.modelData.broken ? "!" : tile.total ? tile.total + " +" : "+"
                    color: tile.modelData.broken ? Theme.rose : tile.total ? Theme.amber : Theme.dim
                }
                MouseArea {
                    id: hit
                    anchors.fill: parent; hoverEnabled: true
                    cursorShape: tile.modelData.broken ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                    onPositionChanged: grid.currentIndex = tile.index
                    onClicked: root.choose(tile.modelData)
                }
            }
        }
        Label { anchors.centerIn: parent; visible: !grid.count; text: Widgets.catalogReady ? "No matching widgets" : "Loading widgets…" }
    }
    Label {
        id: details
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        height: 62; wrapMode: Text.Wrap; maximumLineCount: 3; track: 0
        color: root.selected?.broken || Widgets.problem ? Theme.rose : Theme.dim
        text: Widgets.problem || root.selected?.broken || (root.selected ?
            [root.selected.own ? "Local" : "", root.selected.category, root.selected.help || root.selected.name].filter(Boolean).join("  ·  ")
            : root.mine ? "Make a widget with den widget new" : "Search by name, category or keyword")
    }
}
