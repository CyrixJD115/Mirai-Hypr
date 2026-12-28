pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.core
import qs.parts

// Centred app launcher, as a list or a grid. "=" does sums, ">" runs a command.
LazyLoader {
    id: loader
    readonly property string wanted: Ui.launcher
    onWantedChanged: if (wanted) at = wanted
    property string at: ""     // stays until the panel has folded up
    active: Ui.launcher !== "" || at !== ""
    Floating {
        id: root
        screen: Quickshell.screens.find(s => s.name === loader.at) ?? null
        shown: Ui.launcher !== ""
        onFolded: loader.at = ""
        implicitWidth: 720; implicitHeight: 580
        onDismissed: Ui.close()

        property int index: 0
        readonly property bool grid: Settings.o.launcherGrid
        readonly property int columns: 5
        readonly property string query: input.text.trim()
        readonly property var results: search(query)
        readonly property var current: results[index] ?? null

        function sum(text) {
            if (!/^[\d\s.+\-*/()%]+$/.test(text) || !/\d/.test(text)) return null
            try { const v = Function("return (" + text + ")")(); return typeof v === "number" && isFinite(v) ? String(+v.toPrecision(12)) : null } catch (e) { return null }
        }
        function search(q) {
            if (q.startsWith(">")) { const c = q.slice(1).trim(); return c ? [{ name: c, note: "run command", run: () => Quickshell.execDetached(["sh", "-c", c]) }] : [] }
            const calc = sum(q.startsWith("=") ? q.slice(1) : /[+\-*/%]/.test(q) ? q : "")
            const s = q.toLowerCase(), out = []
            if (calc !== null) out.push({ name: calc, note: "copy result", run: () => { Quickshell.clipboardText = calc } })
            const score = a => {
                const n = a.name.toLowerCase()
                if (!s) return 1
                if (n === s) return 100
                if (n.startsWith(s)) return 80
                if (n.split(/[\s\-_]+/).some(w => w.startsWith(s))) return 60
                if (n.includes(s)) return 40
                return (a.genericName + " " + a.keywords.join(" ") + " " + a.comment).toLowerCase().includes(s) ? 20 : 0
            }
            const apps = DesktopEntries.applications.values.filter(a => !a.noDisplay).map(a => ({ a, v: score(a) })).filter(e => e.v > 0)
                .sort((x, y) => y.v - x.v || x.a.name.localeCompare(y.a.name))
            for (const { a } of apps)
                out.push({ name: a.name, note: a.genericName || a.comment, icon: a.icon, run: () => a.runInTerminal
                    ? Quickshell.execDetached({ command: [Settings.o.terminal, "-e", ...a.command], workingDirectory: a.workingDirectory }) : a.execute() })
            return out
        }
        function pounce(item) { if (!item) return; Ui.close(); item.run() }
        function move(by) {
            const n = results.length
            if (!n) return
            index = Math.abs(by) === 1 ? (index + by + n) % n : Math.max(0, Math.min(n - 1, index + by))
        }
        onResultsChanged: index = 0

        // Header: the ring holds whatever is about to be caught.
        Item {
            id: head
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 24 }
            height: 92
            Ring { id: ring; width: 92; height: 92; segments: 24; thickness: 3; value: Math.min(24, root.query.length) / 24 }
            Image { anchors.centerIn: ring; visible: !root.current?.icon; width: 52; height: 52; source: Theme.logo; sourceSize: Qt.size(104, 104); mipmap: true }
            IconImage { anchors.centerIn: ring; visible: !!root.current?.icon; implicitSize: 48; source: root.current?.icon ? Quickshell.iconPath(root.current.icon, "application-x-executable") : "" }
            TextInput {
                id: input
                anchors { left: ring.right; leftMargin: 22; right: modes.left; rightMargin: 12; verticalCenter: ring.verticalCenter }
                height: 40; focus: true; clip: true
                color: Theme.fg; selectionColor: Theme.steel
                font.family: Theme.font; font.pixelSize: 18; font.letterSpacing: 1
                verticalAlignment: TextInput.AlignVCenter
                Label { anchors.fill: parent; visible: !input.text; text: "what are we hunting…"; font: input.font }
                Keys.onPressed: e => {
                    const flat = root.grid
                    if (e.key === Qt.Key_Escape) Ui.close()
                    else if (e.key === Qt.Key_Down) root.move(flat ? root.columns : 1)
                    else if (e.key === Qt.Key_Up) root.move(flat ? -root.columns : -1)
                    else if (e.key === Qt.Key_Right && flat) root.move(1)
                    else if (e.key === Qt.Key_Left && flat) root.move(-1)
                    else if (e.key === Qt.Key_PageDown) root.move(flat ? root.columns * 3 : 8)
                    else if (e.key === Qt.Key_PageUp) root.move(flat ? -root.columns * 3 : -8)
                    else if (e.key === Qt.Key_Tab) Settings.o.launcherGrid = !flat
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.pounce(root.current)
                    else return
                    e.accepted = true
                }
                Component.onCompleted: forceActiveFocus()
            }
            Trace { anchors { left: input.left; right: input.right; top: input.bottom } height: 2 }
            Row {
                id: modes
                anchors { right: parent.right; verticalCenter: input.verticalCenter }
                TextButton { text: "List"; size: 10; pad: 7; on: !root.grid; onClicked: Settings.o.launcherGrid = false }
                TextButton { text: "Grid"; size: 10; pad: 7; on: root.grid; onClicked: Settings.o.launcherGrid = true }
            }
        }

        Item {
            id: well
            anchors { top: head.bottom; topMargin: 16; left: parent.left; right: parent.right; bottom: foot.top; leftMargin: 24; rightMargin: 24; bottomMargin: 8 }
            ListView {
                anchors.fill: parent
                visible: !root.grid
                model: visible ? root.results : []; currentIndex: root.index; clip: true
                highlightMoveDuration: Theme.fast
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool chosen: index === root.index
                    width: ListView.view.width; height: 46
                    Rectangle { anchors.fill: parent; radius: 14; color: Qt.alpha(Theme.neon, 0.09); visible: row.chosen }
                    IconImage { id: small; anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } implicitSize: 26; source: row.modelData.icon ? Quickshell.iconPath(row.modelData.icon, "application-x-executable") : "" }
                    Column {
                        anchors { left: small.right; right: parent.right; leftMargin: 14; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: row.modelData.name; font.pixelSize: 13; color: row.chosen ? Theme.neon : Theme.fg }
                        Label { width: parent.width; text: row.modelData.note; font.pixelSize: 10; visible: text !== "" }
                    }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: root.index = row.index; onClicked: root.pounce(row.modelData) }
                }
            }
            GridView {
                anchors.fill: parent
                visible: root.grid
                model: visible ? root.results : []; currentIndex: root.index; clip: true
                cellWidth: Math.floor(width / root.columns); cellHeight: 112
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: Theme.fast
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool chosen: index === root.index
                    width: GridView.view.cellWidth; height: GridView.view.cellHeight
                    Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 18; color: Qt.alpha(Theme.neon, 0.09); border.width: 1; border.color: Qt.alpha(Theme.neon, 0.45); visible: cell.chosen }
                    Column {
                        anchors.centerIn: parent; spacing: 9; width: parent.width - 20
                        IconImage { anchors.horizontalCenter: parent.horizontalCenter; implicitSize: 46; source: cell.modelData.icon ? Quickshell.iconPath(cell.modelData.icon, "application-x-executable") : ""; scale: cell.chosen ? 1.1 : 1; Behavior on scale { NumberAnimation { duration: Theme.fast } } }
                        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: cell.modelData.name; font.pixelSize: 11; track: 0; color: cell.chosen ? Theme.neon : Theme.fg }
                    }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: root.index = cell.index; onClicked: root.pounce(cell.modelData) }
                }
            }
            Label { anchors.centerIn: parent; visible: root.query !== "" && !root.results.length; text: "nothing in the den by that name"; font.pixelSize: 13 }
        }
        Item {
            id: foot
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 24; rightMargin: 14; bottomMargin: 12 }
            height: 28
            Label { anchors.verticalCenter: parent.verticalCenter; text: "tab  list / grid     =  sums     >  command"; font.pixelSize: 10; color: Theme.steel }
            TextButton { anchors.right: parent.right; text: "Pounce  ›"; on: true; enabled: !!root.current; onClicked: root.pounce(root.current) }
        }
    }
}
