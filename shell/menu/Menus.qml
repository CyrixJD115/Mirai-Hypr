pragma Singleton
import QtQuick
import Quickshell

// The right-click menu and the settings sheet of a widget. A row is
// { label, glyph, run, sub, checked, danger, keep, off } or { line: true }.
Singleton {
    id: root
    property string screen: ""
    property point at: Qt.point(0, 0)
    property string title: ""
    property var build: null // makes the rows anew after each choice that keeps the menu open
    property var rows: []
    property int shownTimes: 0
    property string sheet: ""  // id of the widget whose settings are open
    property rect beside: Qt.rect(0, 0, 0, 0)
    function open(screenName, x, y, name, make) {
        sheet = ""
        screen = screenName; at = Qt.point(x, y); title = name; build = make; rows = make()
        shownTimes++
    }
    function again() { if (build) rows = build() }
    function close() { rows = []; build = null; sheet = "" }
    function settings(screenName, id, box) { rows = []; build = null; screen = screenName; beside = box; sheet = id }
}
