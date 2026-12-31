import QtQuick
import Rt

// A command in the background that goes on reading, for as long as somebody
// can see what it says.
QtObject {
    id: root
    property string name
    property bool wanted: false
    property var pending: null
    function set(on) {
        if (on === !!pending) return;
        if (!on) { Rt.cancel(pending); pending = null; return }
        const mine = pending = Rt.call(name);
        const over = () => { if (pending === mine) pending = null };
        mine.then(over, over);
    }
    onWantedChanged: set(wanted)
    Component.onCompleted: set(wanted)
    Component.onDestruction: set(false)
}
