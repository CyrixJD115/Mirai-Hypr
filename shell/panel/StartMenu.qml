pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as C
import Quickshell
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.core
import qs.parts
import qs.services as II
import qs.modules.common.widgets as W

Item {
    id: root
    signal dismissed()
    signal edits() // the user wants to edit the panels
    readonly property bool compact: height < 383
    readonly property int inset: width < 420 ? 12 : 22
    readonly property int columns: Math.max(1, Math.floor((width - 2 * inset) / 98))
    readonly property string query: input.text.trim().toLowerCase()
    readonly property var installed: Array.from(DesktopEntries.applications.values)
        .filter(a => !a.noDisplay).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var pinned: {
        const byId = new Map(installed.map(a => [a.id, a]))
        return II.TaskbarApps.pins.map(id => byId.get(id)).filter(Boolean)
    }
    property bool all: false
    readonly property bool list: all || query !== ""
    readonly property var apps: query ? search(query) : all ? installed : pinned
    property int choice: 0
    onAppsChanged: { choice = 0; view.positionViewAtBeginning() }

    function search(what) {
        const rank = a => {
            const n = a.name.toLowerCase()
            if (n === what) return 4
            if (n.startsWith(what)) return 3
            if (n.includes(what)) return 2
            const words = [a.id, a.genericName, a.comment, ...a.keywords].join(" ").toLowerCase()
            return words.includes(what) ? 1 : 0
        }
        return installed.map(a => ({ app: a, score: rank(a) })).filter(m => m.score)
            .sort((a, b) => b.score - a.score).map(m => m.app)
    }
    function reset() {
        all = false
        input.clear()
        choice = 0
        view.positionViewAtBeginning()
        input.forceActiveFocus()
    }
    function switchPage() {
        // Search can begin on either page. Back returns to that page.
        if (query) input.clear()
        else all = !all
        input.forceActiveFocus()
    }
    function launch(app) {
        if (!app) return
        II.TaskbarApps.launch(app)
        dismissed()
    }
    function pin(app) {
        if (!app) return
        II.TaskbarApps.togglePin(app.id)
        input.forceActiveFocus()
    }
    function run(command) { Quickshell.execDetached(command); dismissed() }
    function navigate(e) {
        if (input.inputMethodComposing) return
        const stride = list ? 1 : columns
        const row = Math.max(1, Math.floor(view.height / view.cellHeight))
        let by = 0
        if (e.key === Qt.Key_Escape) dismissed()
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) switchPage()
        else if (e.key === Qt.Key_Enter || e.key === Qt.Key_Return) launch(apps[choice])
        else if (e.key === Qt.Key_P && (e.modifiers & Qt.ControlModifier)) pin(apps[choice])
        else if (e.key === Qt.Key_Down) by = stride
        else if (e.key === Qt.Key_Up) by = -stride
        else if (e.key === Qt.Key_PageDown) by = stride * row
        else if (e.key === Qt.Key_PageUp) by = -stride * row
        else if (!list && e.key === Qt.Key_Right) by = 1
        else if (!list && e.key === Qt.Key_Left) by = -1
        else return
        if (by && apps.length) {
            choice = Math.max(0, Math.min(apps.length - 1, choice + by))
            view.positionViewAtIndex(choice, GridView.Contain)
        }
        e.accepted = true
    }

    component Action: Rectangle {
        id: action
        required property string symbol
        required property string title
        property color tone: Theme.neon
        property bool filled: false
        property bool iconOnly: false
        signal clicked()
        implicitWidth: glyph.implicitWidth + (iconOnly ? 0 : caption.implicitWidth + 8) + 24
        implicitHeight: 34
        color: Qt.alpha(tone, hit.pressed ? 0.22 : hit.containsMouse ? 0.14 : filled ? 0.065 : 0)
        radius: 8
        Accessible.role: Accessible.Button
        Accessible.name: title
        Accessible.onPressAction: clicked()
        W.MaterialSymbol {
            id: glyph
            x: action.iconOnly ? (parent.width - width) / 2 : 12
            anchors.verticalCenter: parent.verticalCenter
            text: action.symbol; iconSize: 18; color: action.tone
        }
        Label {
            id: caption
            anchors { left: glyph.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
            visible: !action.iconOnly; text: action.title; font.pixelSize: 12; track: 0
            color: hit.containsMouse ? action.tone : Theme.fg
        }
        MouseArea {
            id: hit
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: action.clicked()
        }
    }

    Rectangle {
        id: field
        anchors { left: parent.left; right: parent.right; margins: root.inset }
        y: root.compact ? 12 : 20; height: root.compact ? 36 : 44; radius: 11
        color: Qt.alpha(Theme.neon, 0.05)
        border { width: 1; color: Qt.alpha(Theme.neon, input.activeFocus ? 0.55 : 0.25) }
        W.MaterialSymbol { x: 13; anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 21; color: Theme.neon }
        TextInput {
            id: input
            anchors { fill: parent; leftMargin: 46; rightMargin: 44 }
            focus: true; clip: true; selectByMouse: true
            font.family: Appearance.font.family.main; font.pixelSize: 14
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.fg; selectionColor: Theme.steel
            Accessible.name: "Search applications"
            Label { anchors.fill: parent; visible: !input.displayText; text: "Search applications"; font: input.font; track: 0 }
            Keys.onPressed: event => root.navigate(event)
        }
        Glyph {
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            visible: !!input.text; symbol: "close"; size: 16
            onClicked: { input.clear(); input.forceActiveFocus() }
        }
    }
    Item {
        id: heading
        anchors { left: field.left; right: field.right; top: field.bottom }
        height: root.compact ? 37 : 48
        Title {
            anchors { left: parent.left; right: flip.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            text: root.query ? "Results" : root.all ? "All apps" : "Pinned"
            side: root.list ? String(root.apps.length) : ""
        }
        Action {
            id: flip
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            title: root.list ? "Back" : "All apps"; symbol: root.list ? "arrow_back" : "apps"
            onClicked: root.switchPage()
        }
    }

    GridView {
        id: view
        anchors { left: field.left; right: field.right; top: heading.bottom; bottom: shortcuts.top }
        clip: true; boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.max(1, Math.floor(width / (root.list ? 1 : root.columns)))
        // Show complete rows above the footer, also on shorter displays.
        readonly property int rows: Math.max(1, Math.round(height / (root.list ? 50 : 88)))
        cellHeight: Math.max(root.list ? 43 : 60, Math.floor(height / rows))
        model: root.apps; currentIndex: root.choice
        highlightMoveDuration: 0
        C.ScrollIndicator.vertical: C.ScrollIndicator {}
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool chosen: root.choice === index
            readonly property bool pinned: II.TaskbarApps.isPinned(modelData.id)
            width: view.cellWidth; height: view.cellHeight
            ThemeTile {
                anchors.fill: parent; anchors.margins: 2; radius: 10
                selected: true; visible: cell.chosen
            }
            HoloIcon {
                id: icon
                lit: cell.chosen ? 1 : 0
                implicitSize: root.list ? 30 : Math.min(38, cell.height - 34)
                x: root.list ? 13 : (parent.width - width) / 2
                y: (parent.height - height - (root.list ? 0 : 20)) / 2
                source: Quickshell.iconPath(cell.modelData.icon || "application-x-executable", "application-x-executable")
                mipmap: true
            }
            Label {
                x: root.list ? 56 : 6; y: root.list ? parent.height / 2 - 18 : parent.height - 27
                width: parent.width - x - (root.list ? pinButton.width + 12 : 6)
                horizontalAlignment: root.list ? Text.AlignLeft : Text.AlignHCenter
                text: cell.modelData.name; track: 0; font.pixelSize: root.list ? 13 : 11
                color: cell.chosen ? Theme.neon : Theme.fg
            }
            Label {
                visible: root.list; x: 56; y: parent.height / 2 + 1; width: Math.max(0, parent.width - x - pinButton.width - 12)
                text: cell.modelData.genericName || cell.modelData.comment || cell.modelData.id
                track: 0; font.pixelSize: 10
            }
            MouseArea {
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPositionChanged: root.choice = cell.index
                // Out of the menu, onto a panel.
                drag.target: ghost
                Item {
                    id: ghost
                    Drag.active: parent.drag.active
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "application/x-mirai-app": cell.modelData.id })
                    Drag.imageSource: Quickshell.iconPath(cell.modelData.icon, true)
                    Drag.imageSourceSize: Qt.size(40, 40)
                    Drag.onDragFinished: { x = 0; y = 0 }
                }
                onClicked: e => e.button === Qt.RightButton ? root.pin(cell.modelData) : root.launch(cell.modelData)
            }
            Action {
                id: pinButton
                visible: root.list || cell.chosen
                title: cell.pinned ? "Unpin" : "Pin"; symbol: cell.pinned ? "keep_off" : "keep"
                iconOnly: !root.list || view.width < 315
                width: iconOnly ? 26 : 82; height: iconOnly ? 26 : 32
                x: parent.width - width - 5; y: root.list ? (parent.height - height) / 2 : 5
                tone: cell.pinned ? Theme.amber : Theme.peri
                onClicked: root.pin(cell.modelData)
            }
        }
        Label {
            anchors.centerIn: parent; width: parent.width - 12
            visible: !root.apps.length
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            text: root.query ? "No apps match your search." : root.all ? "No applications found." : "Use All apps to pin an app to your panels."
        }
    }

    Item {
        id: shortcuts
        anchors { left: field.left; right: field.right; bottom: foot.top }
        height: root.list || root.height < 240 ? 0 : root.compact ? 44 : 128
        visible: height > 0
        Title { visible: !root.compact; y: 8; text: "Quick access" }
        Grid {
            id: links
            y: root.compact ? 4 : 36
            columns: root.compact ? 4 : 2; spacing: 6
            component Shortcut: Action {
                width: (shortcuts.width - (links.columns - 1) * links.spacing) / links.columns
                height: root.compact ? 34 : 38; filled: true
                iconOnly: width < (root.compact ? 110 : 142)
            }
            Shortcut {
                title: "Files"; symbol: "folder_open"; tone: Theme.amber
                onClicked: {
                    const files = DesktopEntries.byId("org.furarchy.FyzenExplorer")
                    if (files) root.launch(files)
                    else root.run(["xdg-open", Quickshell.env("HOME")])
                }
            }
            Shortcut { title: "Terminal"; symbol: "terminal"; tone: Theme.mint; onClicked: root.run([Settings.o.terminal]) }
            Shortcut { title: root.compact ? "Panels" : "Edit panels"; symbol: "dashboard_customize"; tone: Theme.peri; onClicked: { root.dismissed(); root.edits() } }
            Shortcut { title: "Gaming"; symbol: "sports_esports"; tone: Theme.violet; onClicked: root.run(["den", "open", "Gaming"]) }
        }
    }
    Item {
        id: foot
        anchors { left: field.left; right: field.right; bottom: parent.bottom }
        height: root.compact ? 46 : 66
        Trace { width: parent.width; strength: 0.6 }
        HoloIcon {
            id: mark
            anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 30; mipmap: true
            source: Theme.logo; sourceSize: Qt.size(60, 60)
        }
        Label {
            anchors { left: mark.right; leftMargin: 10; right: actions.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            text: Quickshell.env("USER") || "Mirai"; color: Theme.fg; font.pixelSize: 12; track: 0
        }
        Row {
            id: actions
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            Action { title: "Settings"; symbol: "settings"; iconOnly: foot.width < 360; onClicked: root.run(["den"]) }
            Action { title: "Session"; symbol: "power_settings_new"; tone: Theme.rose; iconOnly: foot.width < 360; onClicked: { root.dismissed(); GlobalStates.sessionOpen = true } }
        }
    }
}
