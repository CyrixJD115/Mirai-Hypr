import QtQuick
import Rt
import ".."

// With and without wires. Whatever takes long says so, and can be stopped.
Page {
    id: root
    readonly property var none: ({ known: false, problem: "", here: false, on: false, wires: [], searching: false, busy: "" })
    readonly property var air: Rt.state.wifi ?? none
    readonly property var blue: Rt.state.blue ?? none
    /// The network whose password is wanted.
    property string asked: ""
    Watch { win: root.win; name: "network.watch" }
    Watch { win: root.win; name: "network.watchBlue" }

    /// The password is only in the field and on its way: nothing keeps it.
    function join(name, password) {
        if (!password) asked = "";
        win.ask("network.join", [name, password]).then(done => {
            if (!done) return;
            if (done.wrong) win.say(done.wrong, true);
            if (done.ask) root.asked = name;
            else if (root.asked === name) root.asked = "";
        });
    }

    /// The name of a half, what is being done, and its switch.
    component Head: Act {
        id: head
        property var o: root.none
        property string half: ""
        signal turned(bool on)
        signal search()
        size: 15
        Waiting { words: head.o.searching ? "Searching…" : ""; on: head.o.searching; height: 32; onStopped: root.win.ask("network.stop", head.half) }
        Press { objectName: "search " + head.half; visible: head.o.on && !head.o.searching; enabled: !head.o.busy; words: "Search again"; glyph: "\u{F0349}"; onClicked: head.search() }
        Item { width: 6; height: 1 }
        Toggle { objectName: "switch " + head.half; visible: head.o.here; anchors.verticalCenter: parent.verticalCenter; enabled: !head.o.busy && !head.o.searching; on: head.o.on; Accessible.name: head.title; onClicked: head.turned(!on) }
    }
    component Empty: Fold {
        property alias text: note.text
        property alias more: note.more
        property alias busy: note.busy
        Note { id: note }
    }

    Card {
        a: root.win.part(1)
        Head {
            title: "Wi-Fi"; half: "wifi"; o: root.air
            onTurned: on => root.win.ask("network.power", on)
            onSearch: root.win.ask("network.search")
        }
        Repeater {
            model: root.air.wires.length
            Row {
                required property int index
                readonly property var wire: root.air.wires[index] ?? ["", ""]
                objectName: "wire"
                spacing: 12
                Glyph { width: 22; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0200}"; color: wire[1] === "connected" ? Look.accent : Look.dim }
                Words { anchors.verticalCenter: parent.verticalCenter; text: "Cable " + wire[0]; font.pixelSize: 13; color: wire[1] === "connected" ? Look.accent : Look.fg }
                Words { anchors.verticalCenter: parent.verticalCenter; text: wire[1]; color: Look.dim; font.pixelSize: 11 }
            }
        }
        Arriving {
            id: nets
            objectName: "nets"
            model: Rt.lists.wifi
            spacing: 8
            delegate: Item {
                id: net
                required property string key
                required property int bars
                required property bool locked
                required property bool on
                required property bool known
                required property bool busy
                readonly property bool open: root.asked === key && !on
                objectName: "net " + key
                width: ListView.view.width; height: line.height + ask.height
                Item {
                    id: line
                    width: parent.width; height: 34
                    Glyph { id: air; anchors.verticalCenter: parent.verticalCenter; width: 22; text: ["\u{F092F}", "\u{F091F}", "\u{F0922}", "\u{F0925}", "\u{F0928}"][net.bars]; color: net.on ? Look.accent : Look.second; size: 18 }
                    Words {
                        x: 34; width: about.x - x - 14; anchors.verticalCenter: parent.verticalCenter
                        text: net.key; elide: Text.ElideRight; color: net.on ? Look.accent : Look.fg
                        Behavior on color { ColorAnimation { duration: Look.slow } }
                    }
                    Words {
                        id: about
                        x: act.x - width - 6; anchors.verticalCenter: parent.verticalCenter
                        opacity: net.busy ? 0 : 1; visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Look.quick } }
                        text: net.on ? "connected" : net.known ? "known" : net.locked ? "needs a password" : "open"
                        color: Look.dim; font.pixelSize: 11
                    }
                    Press {
                        id: act
                        objectName: "join"
                        x: parent.width - width; anchors.verticalCenter: parent.verticalCenter
                        visible: !net.busy; enabled: !root.air.busy && !root.air.searching
                        words: net.on ? "Disconnect" : net.open ? "Not now" : "Connect"
                        Accessible.name: words + ": " + net.key
                        onClicked: {
                            if (net.open) root.asked = "";
                            else if (net.locked && !net.known && !net.on) root.asked = net.key;
                            else root.join(net.key, "");
                        }
                    }
                    Waiting { on: net.busy; words: net.on ? "Leaving…" : "Connecting…"; x: parent.width - width; anchors.verticalCenter: parent.verticalCenter; onStopped: root.win.ask("network.stop", "wifi") }
                }
                Fold {
                    id: ask
                    anchors.top: line.bottom
                    shown: net.open
                    onShownChanged: if (shown) Qt.callLater(() => word.input.forceActiveFocus()); else word.input.text = ""
                    // What was typed goes as soon as it is sent; if it was wrong, it is typed again.
                    function send() { const typed = word.input.text; if (typed.length < 8 || net.busy) return; word.input.text = ""; root.join(net.key, typed) }
                    Item {
                        x: 34; width: ask.width - 34; height: 46
                        Entry {
                            id: word
                            objectName: "password"
                            y: 4; width: Math.min(360, parent.width - go.width - see.width - 16)
                            live: true
                            hint: "Password, at least 8 letters"
                            input { echoMode: see.on ? TextInput.Normal : TextInput.Password; enabled: !net.busy; inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText; onAccepted: ask.send() }
                            input.Accessible.name: "Password for " + net.key
                            input.Keys.onEscapePressed: root.asked = ""
                        }
                        Press { id: see; objectName: "see"; property bool on: false; anchors { left: word.right; leftMargin: 6; verticalCenter: word.verticalCenter } glyph: on ? "\u{F0208}" : "\u{F0209}"; hint: on ? "Hide it" : "Show it"; onClicked: on = !on }
                        Press { id: go; objectName: "send"; anchors { left: see.right; leftMargin: 6; verticalCenter: word.verticalCenter } words: "Join"; glyph: "\u{F012C}"; tone: "main"; enabled: word.input.text.length >= 8 && !net.busy; onClicked: ask.send() }
                    }
                }
            }
        }
        Empty { shown: !root.air.known; text: "Listening…"; busy: true }
        Empty { shown: root.air.known && root.air.problem !== ""; text: "The network cannot be asked"; more: root.air.problem.includes("not installed") ? "NetworkManager looks after it, and is not here. In a terminal: sudo pacman -Syu networkmanager" : root.air.problem }
        Empty { shown: root.air.known && !root.air.problem && !root.air.here; text: "This computer has no Wi-Fi." }
        Empty { shown: root.air.here && !root.air.on; text: "Wi-Fi is off." }
        Empty { shown: root.air.on && nets.count === 0 && !root.air.searching; text: "There is nothing in reach." }
    }

    Card {
        a: root.win.part(3)
        Head {
            title: "Bluetooth"; half: "blue"; o: root.blue
            onTurned: on => root.win.ask("network.powerBlue", on)
            onSearch: root.win.ask("network.searchBlue")
        }
        Arriving {
            id: things
            model: Rt.lists.blue
            spacing: 8
            delegate: Item {
                id: thing
                required property string key
                required property string title
                required property bool on
                required property bool paired
                required property int battery
                required property bool busy
                objectName: "thing " + title
                width: ListView.view.width; height: 34
                Glyph { anchors.verticalCenter: parent.verticalCenter; width: 22; text: thing.on ? "\u{F00B1}" : "\u{F00AF}"; color: thing.on ? Look.accent : Look.second; size: 17 }
                Words {
                    x: 34; width: about.x - x - 14; anchors.verticalCenter: parent.verticalCenter
                    text: thing.title; elide: Text.ElideRight; color: thing.on ? Look.accent : Look.fg
                    Behavior on color { ColorAnimation { duration: Look.slow } }
                }
                Words {
                    id: about
                    x: act.x - width - 6; anchors.verticalCenter: parent.verticalCenter
                    opacity: thing.busy ? 0 : 1; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Look.quick } }
                    text: thing.battery >= 0 ? "battery " + thing.battery + "%" : thing.on ? "connected" : thing.paired ? "known" : "new"
                    color: thing.battery >= 0 && thing.battery < 15 ? Look.danger : Look.dim; font.pixelSize: 11
                }
                Press {
                    id: act
                    objectName: "pair"
                    x: parent.width - width; anchors.verticalCenter: parent.verticalCenter
                    visible: !thing.busy; enabled: !root.blue.busy && !root.blue.searching
                    words: thing.on ? "Disconnect" : thing.paired ? "Connect" : "Pair"
                    Accessible.name: words + ": " + thing.title
                    onClicked: root.win.ask("network.pair", thing.key)
                }
                Waiting { on: thing.busy; words: thing.on ? "Leaving…" : thing.paired ? "Connecting…" : "Pairing…"; x: parent.width - width; anchors.verticalCenter: parent.verticalCenter; onStopped: root.win.ask("network.stop", "blue") }
            }
        }
        Empty { shown: !root.blue.known; text: "Listening…"; busy: true }
        Empty { shown: root.blue.known && root.blue.problem !== ""; text: "Bluetooth cannot be asked"; more: root.blue.problem.includes("not installed") ? "In a terminal: sudo pacman -Syu bluez bluez-utils" : root.blue.problem }
        Empty { shown: root.blue.known && !root.blue.problem && !root.blue.here; text: "This computer has no Bluetooth, or its service does not run." }
        Empty { shown: root.blue.here && !root.blue.on; text: "Bluetooth is off." }
        Empty { shown: root.blue.on && things.count === 0 && !root.blue.searching; text: "Nothing yet. Make the device visible, then search again." }
    }
}
