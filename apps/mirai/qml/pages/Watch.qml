import QtQuick
import Rt

// A reading that goes on for as long as somebody can see it: a command that
// looks again and again until it is cancelled.
Item {
    id: root
    property var win
    property string name: ""
    property var args: null
    property var pending: null
    readonly property bool used: win.active
    onUsedChanged: turn(used)
    Component.onCompleted: turn(used)
    Component.onDestruction: turn(false)
    function turn(on) {
        if (on === !!pending) return;
        if (!on) { Rt.cancel(pending); pending = null; return }
        const mine = pending = Rt.call(name, args);
        const over = () => { if (pending === mine) pending = null };
        mine.then(over, over);
    }
}
