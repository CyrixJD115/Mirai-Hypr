import QtQuick
import Rt
import ".."

// A theme in its own colours: cover, emblem, name, what is in it. A press wears it.
Tap {
    id: root
    property var win
    property var t: ({ title: "", colors: ({}), bits: [] })
    property real a: 1
    readonly property var c: t.colors ?? ({})
    readonly property bool busy: hovered || tools.used || activeFocus && root.focusReason !== Qt.MouseFocusReason
    property real near: busy ? 1 : 0
    Behavior on near { enabled: Look.motion; Lively {} }
    Accessible.role: Accessible.RadioButton
    Accessible.name: t.title + ", " + t.about
    Accessible.checked: t.worn
    onClicked: { if (!activeFocus) forceActiveFocus(Qt.MouseFocusReason); if (!t.worn) win.wear(t.key) }
    property int index: 0
    onActiveFocusChanged: if (activeFocus) GridView.view.currentIndex = index
    function edit(copy) { win.studio("studio.open", [t.key, copy]) }
    function remove() {
        const win = root.win, t = root.t;
        win.confirm({ title: "Delete " + t.title + "?", text: "It goes to the trash together with its wallpapers.", yes: "Delete", glyph: "\u{F0A7A}", danger: true })
            .then(yes => yes ? win.ask("themes.delete", t.key) : null).then(done => { if (done) win.say("It's in the trash.") });
    }
    Keys.onDeletePressed: if (t.mine && !t.worn) remove()

    Frame {
        id: frame
        a: root.a
        width: parent.width; height: parent.height
        y: -4 * root.near
        tone: root.c.accent ?? Look.accent
        ground: root.c.bg ?? Look.bg
        solid: 0.92
        lit: root.t.worn ? 1 : Math.max(0.75 * root.near, root.activeFocus ? 0.5 : 0)
        Cover {
            id: cover
            x: 5; y: 5
            width: parent.width - 10; height: parent.height - 67
            visible: root.t.cover !== ""
            file: root.t.cover ?? ""
            radius: Look.round(18); within: frame
            zoom: 1 + 0.06 * Math.max(0, root.near)
        }
        Row { // a palette without pictures
            x: 5; y: 5
            visible: !cover.visible
            Repeater { model: root.t.bits.length; Rectangle { required property int index; width: cover.width / root.t.bits.length; height: cover.height; color: root.t.bits[index] ?? "transparent" } }
        }
        Mark { id: mark; x: 14; y: parent.height - 48; logo: root.t.logo ?? ""; tone: root.c.accent ?? Look.accent; ground: root.c.ink ?? Look.ink }
        Column {
            anchors { left: mark.right; leftMargin: 11; right: bits.visible ? bits.left : parent.right; rightMargin: 12; verticalCenter: mark.verticalCenter }
            spacing: 3
            Words { width: parent.width; elide: Text.ElideRight; caps: true; text: root.t.title; color: root.c.fg ?? Look.fg }
            Words { width: parent.width; elide: Text.ElideRight; text: root.t.about ?? ""; color: root.c.dim ?? Look.dim; font.pixelSize: 10 }
        }
        Row {
            id: bits
            anchors { right: parent.right; rightMargin: 14; verticalCenter: mark.verticalCenter }
            visible: root.width > 250
            spacing: 5
            Repeater { model: 4; Rectangle { required property int index; width: 10; height: 10; radius: Look.round(5); color: root.t.bits[index] ?? "transparent" } }
        }
        Rectangle { // worn
            x: 13; y: 13; width: 26; height: 26; radius: Look.round(13)
            color: root.c.accent ?? Look.accent
            opacity: root.t.worn ? 1 : 0
            scale: root.t.worn ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: Look.slow } }
            Behavior on scale { enabled: Look.motion; Lively {} }
            Glyph { anchors.centerIn: parent; text: "\u{F012C}"; color: root.c.ink ?? Look.ink; size: 15 }
        }
        Rectangle {
            id: tools
            readonly property bool used: change.activeFocus || copy.activeFocus || trash.activeFocus || change.hovered || copy.hovered || trash.hovered
            anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
            width: inside.width + 4; height: inside.height + 4
            radius: Look.round(16)
            color: Look.fade(Look.ink, 0.82)
            opacity: Math.max(0, Math.min(1, root.near))
            visible: opacity > 0.02 || root.GridView.isCurrentItem
            Row {
                id: inside
                x: 2; y: 2
                Press { id: change; objectName: "edit " + root.t.key; visible: root.t.mine ?? false; activeFocusOnTab: root.GridView.isCurrentItem || activeFocus; glyph: "\u{F03EB}"; hint: "Edit"; Accessible.name: "Edit " + root.t.title; onClicked: root.edit(false) }
                Press { id: copy; objectName: "copy " + root.t.key; activeFocusOnTab: root.GridView.isCurrentItem || activeFocus; glyph: "\u{F018F}"; hint: "Edit a copy"; Accessible.name: "Edit a copy of " + root.t.title; onClicked: root.edit(true) }
                Press { id: trash; objectName: "delete " + root.t.key; visible: (root.t.mine && !root.t.worn) ?? false; activeFocusOnTab: root.GridView.isCurrentItem || activeFocus; tone: hot ? "danger" : "quiet"; glyph: "\u{F0A7A}"; hint: "Delete"; Accessible.name: "Delete " + root.t.title; onClicked: root.remove() }
            }
        }
    }
}
