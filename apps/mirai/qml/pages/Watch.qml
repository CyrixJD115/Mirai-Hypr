import QtQuick
import Rt

// A reading that goes on for as long as somebody can see it: a command that
// looks again and again until it is cancelled.
Item {
    id: root
    property var win
    property string name: ""
    property var args: null
    property bool on: true
    property var pending: null
    readonly property bool used: on && win.active
    /// What it tells between the beginning and the end.
    signal heard(var data)
    Connections { target: Rt; enabled: !!root.pending; function onProgress(request, data) { if (request === root.pending) root.heard(data) } }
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
