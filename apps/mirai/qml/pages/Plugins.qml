import QtQuick
import Rt
import ".."

// Plugins inside Hyprland, add-ons in the shell, more of both, and your own.
Page {
    id: root
    property string open: ""
    readonly property bool idle: !Rt.state.work || Rt.state.work.over
    readonly property bool looked: Rt.state.plugsLooked ?? false
    Component.onCompleted: Rt.call("plugins.look").catch(() => {})
    function find(key) { for (const l of [plugins, addons]) for (let i = 0; i < l.count; i++) { const row = l.itemAtIndex(i)?.find(key); if (row) { open = l.itemAtIndex(i).key; return row } } return null }

    /// What went wrong with a build stands beside it already.
    function long(what, args) { return Rt.call(what, args).catch(e => { if (!Rt.state.work?.bad) win.say(e.message, !e.message.startsWith("Stopped")); return null }) }
    function go(what, name) { long(what, name).then(words => { if (words) win.say(words) }) }
    function turn(sort, it) {
        if (sort === "addon") { win.ask("plugins.addon", [it.name, !it.on]); return }
        const on = !it.on;
        long("plugins.switch", [it.name, on]);
        if (on) open = "plugin " + it.name;
    }
    function fetch(at) { long("plugins.get", at).then(words => { if (words) { win.say(words); if (at === address.value.trim()) wipe(address) } }) }
    function remove(it) {
        const name = it.name, title = it.title; // its row is gone before the words come
        win.confirm({ title: "Remove " + title + "?", text: "What was downloaded and built is deleted. You can get it again.", yes: "Remove", glyph: "\u{F0A7A}", danger: true })
            .then(yes => { if (yes) win.ask("plugins.remove", name).then(done => { if (done) win.say(title + " is gone.") }) });
    }

    Card {
        name: "Inside Hyprland"
        a: root.win.part(1)
        pad: 14; gap: 0
        Note { visible: !root.looked; text: "Looking…"; busy: true }
        Note { visible: root.looked && plugins.count === 0; text: "There are no plugins here." }
        KeyedList {
            id: plugins
            objectName: "plugins"
            model: Rt.lists.plugins
            delegate: PluginRow { required property var model; win: root.win; page: root; o: model }
        }
    }
    Card {
        name: "In the shell"
        a: root.win.part(3)
        pad: 14; gap: 0
        Note { visible: addons.count === 0; text: root.looked ? "There are no add-ons here." : "Looking…"; busy: !root.looked }
        KeyedList {
            id: addons
            objectName: "addons"
            model: Rt.lists.addons
            delegate: PluginRow { required property var model; win: root.win; page: root; sort: "addon"; o: model }
        }
    }
    Card {
        name: "Get more"
        a: root.win.part(5)
        pad: 14; gap: 0
        KeyedList {
            id: offers
            objectName: "offers"
            model: Rt.lists.offers
            delegate: PluginRow { required property var model; win: root.win; page: root; sort: "offer"; o: model }
        }
        Column {
            width: parent.width; topPadding: 12; spacing: 10
            Item {
                width: parent.width; height: 34
                Entry { id: address; objectName: "address"; width: parent.width - get.width - 10; live: true; hint: "https://github.com/who/what"; anchors.verticalCenter: parent.verticalCenter; input.maximumLength: 300; input.onTextEdited: value = input.text; input.onAccepted: get.clicked() }
                Press { id: get; objectName: "get"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } enabled: root.idle && address.value.trim() !== ""; tone: enabled ? "main" : "quiet"; words: "Get"; glyph: "\u{F0415}"; onClicked: if (enabled) root.fetch(address.value.trim()) }
            }
            PluginWork { win: root.win; of: "address" }
            Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11; text: "Any address with a Hyprland plugin, add-on, widget or theme. These are other people's programs and run with your rights: only take what you trust." }
        }
    }
    Card {
        name: "Make your own"
        a: root.win.part(7)
        gap: 10
        Flow {
            width: parent.width; spacing: 6
            Entry { id: name; objectName: "name"; width: Math.min(300, parent.width); live: true; hint: "Name it"; input.maximumLength: 60; input.onTextEdited: value = input.text; input.onAccepted: make("addon") }
            Press { objectName: "make addon"; enabled: name.value.trim() !== ""; words: "Add-on"; glyph: "\u{F0415}"; onClicked: make("addon") }
            Press { objectName: "make plugin"; enabled: name.value.trim() !== ""; words: "Hyprland plugin"; glyph: "\u{F0415}"; onClicked: make("plugin") }
        }
        Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11; text: "Den writes one that works and opens its folder. An add-on shows again each time you save it; for a plugin run: den plugin dev <name>" }
    }
    function wipe(entry) { root.forceActiveFocus(); entry.value = ""; entry.input.text = "" }
    function make(sort) {
        if (name.value.trim() === "") return;
        win.ask("plugins.make", [sort, name.value]).then(words => { if (words) { wipe(name); win.say(words) } });
    }
}
