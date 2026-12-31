import QtQuick
import qs.modules.common
import qs.core
import qs.parts

// One setting. The host supplies the metadata and keeps ownership of the value.
Item {
    id: root
    property var about: ({})
    property var value
    property bool roomy: false // for fingers
    readonly property real small: roomy ? 32 : 0
    signal changed(var value)
    readonly property bool number: about.kind === "number"
    readonly property bool tone: about.kind === "tone"
    readonly property bool tall: about.kind === "choice" || tone || about.kind === "text"
    implicitHeight: tall ? 32 + Math.max(pills.implicitHeight, editor.visible ? editor.height : 0) : Math.max(36, name.implicitHeight + 8)
    opacity: enabled ? 1 : 0.45

    Label {
        id: name
        y: root.tall ? 2 : 0
        height: root.tall ? 22 : parent.height
        width: root.tall ? parent.width : parent.width - (root.number ? 192 : editor.visible ? editor.width + 10 : 56)
        text: root.about.title ?? ""
        wrapMode: root.tall ? Text.NoWrap : Text.Wrap
        font.pixelSize: 12; track: 0.2; color: Theme.fg
    }

    Item {
        visible: root.about.kind === "switch"
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 44; height: 18
        Rectangle { radius: Style.between(0, 5); anchors.fill: parent; color: Qt.alpha(Theme.neon, root.value === true ? 0.22 : 0.04); border { width: 1; color: Qt.alpha(Theme.neon, root.value === true ? 0.9 : 0.3) } }
        Rectangle { y: 3; height: 12; width: 18; x: root.value === true ? 23 : 3; color: root.value === true ? Theme.neon : Theme.dim; Behavior on x { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } } }
        MouseArea { anchors { fill: parent; topMargin: root.roomy ? -7 : 0; bottomMargin: anchors.topMargin } cursorShape: Qt.PointingHandCursor; onClicked: { root.forceActiveFocus(); Sounds.play(root.value === true ? "off" : "on"); root.changed(root.value !== true) } }
    }

    Item {
        id: slider
        visible: root.number
        anchors { right: editor.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        width: 96; height: Math.max(26, root.small)
        readonly property real low: root.about.min ?? 0
        readonly property real high: root.about.max ?? 1
        readonly property real step: root.about.step || 0.01
        readonly property real fraction: high > low ? (Number(root.value) - low) / (high - low) : 0
        function snap(n) {
            const rounded = low + Math.round((n - low) / step) * step
            return Math.max(low, Math.min(high, +rounded.toFixed(4)))
        }
        Repeater {
            model: root.number ? 14 : 0
            Rectangle {
                radius: Style.between(0, 2)
                required property int index
                x: index * slider.width / 14; y: (slider.height - height) / 2
                width: slider.width / 14 - 2; height: 12
                color: index / 14 < slider.fraction ? Theme.neon : Qt.alpha(Theme.neon, 0.13)
                opacity: index / 14 < slider.fraction ? 0.45 + 0.55 * index / 14 : 1
            }
        }
        MouseArea {
            anchors.fill: parent; preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function at(x) {
                const v = slider.snap(slider.low + Math.max(0, Math.min(1, x / width)) * (slider.high - slider.low))
                if (v !== root.value) root.changed(v)
            }
            onPressed: e => { root.forceActiveFocus(); at(e.x) }
            onPositionChanged: e => { if (pressed) at(e.x) }
        }
    }

    Flow {
        id: pills
        visible: root.about.kind === "choice" || root.tone
        y: 26
        width: parent.width - (root.tone ? editor.width + 6 : 0)
        spacing: 5
        Repeater {
            model: root.about.kind === "choice" ? root.about.of : root.tone ? ["accent", "second", "text", "amber", "red", "green", "violet"].map(t => [t, ""]) : []
            Rectangle {
                radius: Style.between(0, 8)
                required property var modelData
                readonly property bool on: root.value === modelData[0]
                width: root.tone ? 24 : Math.min(pills.width, word.implicitWidth + 20); height: Math.max(24, root.small)
                color: Qt.alpha(Theme.neon, on ? 0.2 : over.containsMouse ? 0.1 : 0.03)
                border { width: 1; color: Qt.alpha(Theme.neon, on ? 0.95 : 0.25) }
                Rectangle { visible: root.tone; anchors.centerIn: parent; width: 12; height: 12; color: ({ accent: Theme.neon, second: Theme.peri, text: Theme.fg, amber: Theme.amber, red: Theme.rose, green: Theme.mint, violet: Theme.violet })[parent.modelData[0]] ?? "transparent" }
                Label { id: word; anchors.centerIn: parent; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; text: parent.modelData[1]; color: parent.on ? Theme.neon : Theme.fg; track: 0.3 }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { root.forceActiveFocus(); Sounds.play("press"); root.changed(parent.modelData[0]) } }
            }
        }
    }

    Rectangle {
        id: editor
        radius: Style.between(0, 9)
        readonly property bool hex: root.about.kind === "color" || root.tone
        visible: hex || root.number || root.about.kind === "text"
        anchors.right: parent.right
        y: root.tall ? 26 : (parent.height - height) / 2
        width: hex ? 120 : root.number ? 80 : parent.width
        height: Math.max(26, root.small)
        color: Qt.alpha(Theme.neon, field.activeFocus ? 0.1 : 0.03)
        border { width: 1; color: field.dirty && !field.valid ? Theme.rose : Qt.alpha(Theme.neon, field.activeFocus ? 0.9 : 0.25) }
        Rectangle {
            radius: Style.between(0, 3)
            visible: editor.hex && field.valid
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            width: 12; height: 12
            color: visible ? (field.text.length === 9 ? "#" + field.text.slice(7) + field.text.slice(1, 7) : field.text) : "transparent"
        }
        Label {
            id: unit
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            text: root.about.unit ?? ""; track: 0; width: Math.min(30, implicitWidth)
        }
        TextInput {
            id: field
            anchors { fill: parent; leftMargin: editor.hex ? 26 : 8; rightMargin: 8 + unit.width }
            verticalAlignment: Text.AlignVCenter; horizontalAlignment: root.number ? Text.AlignRight : Text.AlignLeft
            clip: true; selectByMouse: true; activeFocusOnTab: true
            color: root.number ? Theme.neon : Theme.fg; font { family: Appearance.font.family[root.number ? "numbers" : "main"]; pixelSize: 12 }

            // Keep unfinished input local while another setting or widget changes.
            readonly property string saved: root.tone && !String(root.value).startsWith("#") ? "" : String(root.value ?? "")
            readonly property bool valid: editor.hex ? /^#[\da-f]{6}([\da-f]{2})?$/i.test(text)
                : !root.number || (/^-?(\d+(\.\d*)?|\.\d+)$/.test(text) && Number(text) >= slider.low && Number(text) <= slider.high)
            property bool dirty: false
            onSavedChanged: if (!dirty) text = saved
            Component.onCompleted: text = saved
            onTextEdited: dirty = true
            onEditingFinished: {
                if (dirty && valid) {
                    const v = root.number ? slider.snap(Number(text)) : editor.hex ? text.toUpperCase() : text
                    if (v !== root.value) root.changed(v)
                }
                dirty = false
                text = saved
            }
            Keys.onEscapePressed: { dirty = false; text = saved; root.forceActiveFocus() }
            Keys.onPressed: e => {
                if (!root.number || (e.key !== Qt.Key_Up && e.key !== Qt.Key_Down)) return
                const start = valid ? Number(text) : Number(root.value)
                dirty = false
                root.changed(slider.snap(start + (e.key === Qt.Key_Up ? slider.step : -slider.step)))
                text = saved
                e.accepted = true
            }
            Label { anchors.fill: parent; visible: !field.text; text: editor.hex ? "#RRGGBB" : root.about.hint ?? ""; opacity: 0.6; track: 0 }
        }
    }
}
