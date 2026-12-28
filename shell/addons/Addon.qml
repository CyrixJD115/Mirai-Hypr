import Quickshell

// What an add-on's Main.qml starts from.
Scope {
    property var about: ({})
    function opt(key) { return Addons.opt(about, key) }
}
