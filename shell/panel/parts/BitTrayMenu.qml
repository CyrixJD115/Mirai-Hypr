pragma Singleton
import QtQuick
import Quickshell
import qs.menu
import qs.services

// The menus of the tray's programs, shown like every other menu here. Their rows
// come over the bus one after the other, so an open menu is filled as they do.
Singleton {
    id: root
    property var item: null
    property var deep: [] // the menus gone into
    property var host: null
    property point at
    property int turn: -1

    /// `spot` is the middle of the thing pressed, on the screen.
    function open(from, spot, what) {
        deep = []; item = what; host = from; at = spot;
        Menus.open(host.screenName, at.x, at.y, (item.title || item.id).slice(0, 26), () => root.rows());
        turn = Menus.shownTimes;
        put();
    }
    function row(e) {
        const kind = e.buttonType;
        const base = { label: e.text.replace(/_(?=\S)/, ""), off: !e.enabled };
        if (e.hasChildren) return Object.assign(base, { glyph: "chevron_right", keep: true, run: () => { root.deep = root.deep.concat([e]) } });
        return Object.assign(base, kind === QsMenuButtonType.None ? {} : { checked: e.checkState === Qt.Checked }, { run: () => e.triggered() });
    }
    function rows() {
        const it = item;
        if (!it) return [];
        const list = entries.map(e => e.isSeparator ? { line: true } : row(e));
        const back = deep.length ? [{ label: "Back", glyph: "chevron_left", keep: true, run: () => { root.deep = root.deep.slice(0, -1) } }, { line: true }] : [];
        const own = deep.length ? [] : [...(list.length ? [{ line: true }] : []), { label: TrayService.isPinned(it.id) ? "Keep it folded away" : "Keep it in view", glyph: "push_pin", run: () => TrayService.togglePin(it.id) }];
        return [...back, ...list, ...own];
    }
    readonly property bool mine: Menus.rows.length > 0 && Menus.shownTimes === turn
    // Those above stay open too: without them the ones below are gone.
    Instantiator {
        id: openers
        model: ScriptModel { values: root.item ? [root.item.menu, ...root.deep] : [] }
        QsMenuOpener { required property var modelData; menu: modelData }
        onObjectAdded: root.count = count
        onObjectRemoved: root.count = count
    }
    property int count: 0
    readonly property var entries: count > deep.length ? openers.objectAt(deep.length)?.children?.values ?? [] : []
    onEntriesChanged: Qt.callLater(fill)
    onDeepChanged: Qt.callLater(fill)
    function fill() { if (mine) { Menus.again(); put() } }
    // Beside the panel, not over it: how tall it is only shows with its rows.
    function put() {
        const w = 248, h = 62 + Menus.rows.reduce((sum, r) => sum + (r.line ? 13 : 33), 0);
        const x = host.edge === "left" ? host.depth : host.edge === "right" ? host.screen.width - host.depth - w - 12 : at.x - w / 2;
        const y = host.edge === "top" ? host.depth : host.edge === "bottom" ? host.screen.height - host.depth - h - 12 : at.y - h / 2;
        Menus.at = Qt.point(x, y);
    }
    onMineChanged: if (!mine) { gone.restart() } else gone.stop()
    Timer { id: gone; interval: 1000; onTriggered: { root.item = null; root.deep = [] } }
}
