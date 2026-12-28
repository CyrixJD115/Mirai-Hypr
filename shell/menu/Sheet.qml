import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets as W

// The same settings next to a desktop widget or either view of the game bar.
Holo {
    id: root
    property real limit: 800
    property string wid: ""
    property string tab: "Options"
    readonly property var entry: W.Widgets.list.find(w => w.id === wid) ?? null
    readonly property var type: W.Widgets.types[entry?.kind] ?? null
    readonly property bool gamebar: entry?.screen === "gamebar"
    readonly property var screens: [["", "Every screen"], ["gamebar", "Game Bar"], ...Quickshell.screens.map(s => [s.name, s.name])]
    onEntryChanged: if (!entry && Menus.sheet) Menus.close()
    onClosed: {
        root.forceActiveFocus()
        wid = ""
    }
    Connections {
        target: Menus
        function onSheetChanged() {
            root.forceActiveFocus() // finish the edit before changing widget
            if (!Menus.sheet) return
            root.wid = Menus.sheet
            root.tab = "Options"
            scroller.contentY = 0
            root.open = 0
            root.move()
        }
    }

    width: 372; height: Math.min(limit, body.height + 112)
    MouseArea { anchors.fill: parent; onClicked: root.forceActiveFocus() }
    Label {
        x: 22; y: 14; height: 24; width: parent.width - done.width - 48
        text: (root.type?.title ?? root.entry?.kind ?? "").toUpperCase()
        track: 3; font.pixelSize: 13; color: Theme.neon
    }
    TextButton { id: done; anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 12 } text: "Done"; onClicked: Menus.close() }
    Row {
        x: 22; y: 44; width: parent.width - 44
        Repeater {
            model: ["Options", "Position", "Style"]
            TextButton {
                required property string modelData
                width: parent.width / 3
                text: modelData; size: 10
                on: root.tab === modelData
                onClicked: {
                    root.forceActiveFocus()
                    root.tab = modelData
                    scroller.contentY = 0
                }
                Rectangle { visible: parent.on; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.neon }
            }
        }
    }
    Trace { x: 22; y: 72; width: parent.width - 44 }
    Flickable {
        id: scroller
        anchors { fill: parent; topMargin: 88; bottomMargin: 16; leftMargin: 22; rightMargin: 22 }
        contentHeight: body.height; clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: body
            width: parent.width

            SheetNote {
                visible: text.length > 0
                text: W.Widgets.problem
                color: Theme.rose
            }
            Column {
                visible: root.tab === "Options"
                width: parent.width
                SheetNote {
                    color: Theme.rose
                    visible: !!root.entry && (!root.type || !!root.type.broken)
                    text: root.type?.broken || "Widget not found. Check the folder for " + (root.entry?.kind ?? "") + "."
                }
                SheetNote {
                    visible: !!root.type && !root.type.broken && text.length > 0
                    text: root.type?.help || (root.type?.options?.length ? "" : "This widget has no extra options.")
                }
                Repeater {
                    // Keep delegates alive across edits. Rebuilding the model on every
                    // slider change loses the mouse grab and any unfinished text.
                    model: root.type?.broken ? [] : root.type?.options ?? []
                    Control {
                        required property var modelData
                        width: body.width
                        about: modelData
                        visible: !about.when || (root.entry?.set?.[about.when[0]] ?? root.type?.options?.find(p => p.key === about.when[0])?.default) === about.when[1]
                        value: root.entry?.set?.[about.key] ?? about.default
                        onChanged: v => W.Widgets.set(root.wid, about.key, v)
                    }
                }
                Row {
                    TextButton {
                        visible: !!root.type && !root.type.broken && Object.keys(root.entry?.set ?? {}).length > 0
                        text: confirm.running ? "Confirm reset" : "Reset options"
                        danger: confirm.running
                        onClicked: {
                            root.forceActiveFocus()
                            if (!confirm.running) { confirm.start(); return }
                            confirm.stop()
                            W.Widgets.run(["reset", root.wid])
                        }
                        onVisibleChanged: if (!visible) confirm.stop()
                        Timer { id: confirm; interval: 3000 }
                    }
                    TextButton {
                        visible: !!root.entry && (!root.type || root.type.own || !!root.type.broken)
                        text: "Reload"
                        onClicked: { root.forceActiveFocus(); W.Widgets.refresh(root.entry.kind) }
                    }
                }
            }

            Column {
                visible: root.tab === "Position"
                width: parent.width
                Control {
                    width: body.width
                    about: ({ title: "Show on", kind: "choice", of: root.screens })
                    value: root.entry?.screen ?? ""
                    onChanged: v => W.Widgets.set(root.wid, "screen", v)
                }
                Control {
                    width: body.width
                    about: ({ title: "Lock position", kind: "switch" })
                    value: root.entry?.locked ?? false
                    onChanged: v => W.Widgets.set(root.wid, "locked", v)
                }
                Repeater {
                    model: ["x", "y"]
                    Control {
                        required property string modelData
                        width: body.width
                        enabled: !root.entry?.locked
                        about: ({ title: modelData === "x" ? "Across" : "Down", kind: "number", min: 0, max: 100, step: 0.01, unit: "%" })
                        value: +((root.entry?.[modelData] ?? 0.5) * 100).toFixed(2)
                        onChanged: v => W.Widgets.set(root.wid, modelData, +(v / 100).toFixed(4))
                    }
                }
                Control {
                    visible: !root.gamebar
                    enabled: !root.entry?.locked
                    width: body.width
                    about: ({ title: "When the wallpaper changes", kind: "choice", of: [["free", "Stay here"], ["quiet", "Quiet area"], ["busy", "Busy area"]] })
                    value: root.entry?.spot ?? "free"
                    onChanged: v => W.Widgets.set(root.wid, "spot", v)
                }
                Repeater {
                    model: [
                        { key: "pin", title: "Stay over the game", kind: "switch" },
                        { key: "through", title: "Let clicks through while pinned", kind: "switch" },
                        { key: "away", title: "Hide window and pin", kind: "switch" }
                    ]
                    Control {
                        required property var modelData
                        width: body.width
                        visible: root.gamebar
                        enabled: about.key !== "through" || !!root.entry?.pin
                        about: modelData
                        value: root.entry?.[about.key] ?? false
                        onChanged: v => {
                            W.Widgets.set(root.wid, about.key, v)
                            if (about.key === "pin" && v && root.entry?.away) W.Widgets.set(root.wid, "away", false)
                        }
                    }
                }
                SheetNote {
                    visible: root.gamebar
                    text: "Position applies in the spread view and while pinned. Hidden widgets stay available in the compact bar."
                }
            }

            Column {
                visible: root.tab === "Style"
                width: parent.width
                Repeater {
                    model: [
                        { key: "tone", title: "Colour", kind: "tone" },
                        { key: "back", title: "Behind it", kind: "choice", of: [["none", "Nothing"], ["glass", "Hologram"], ["solid", "Solid"]] },
                        { key: "scale", title: "Size", kind: "number", min: 0.3, max: 4, step: 0.05 },
                        { key: "opacity", title: "How visible", kind: "number", min: 0.1, max: 1, step: 0.05 },
                        { key: "turn", title: "Turned", kind: "number", min: -180, max: 180, step: 1, unit: "°" },
                        { key: "tilt", title: "Tilted sideways", kind: "number", min: -60, max: 60, step: 1, unit: "°" },
                        { key: "lean", title: "Tilted back", kind: "number", min: -60, max: 60, step: 1, unit: "°" }
                    ]
                    Control {
                        required property var modelData
                        width: body.width
                        about: modelData
                        value: root.entry?.[about.key] ?? 0
                        onChanged: v => W.Widgets.set(root.wid, about.key, v)
                    }
                }
            }
        }
    }
}
