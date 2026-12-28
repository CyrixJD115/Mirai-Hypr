pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// Which add-ons there are (den addon list) and which are on (Den's settings).
Singleton {
    id: root
    property var all: []
    readonly property var on: all.filter(a => Settings.o.addons[a.name]?.on)
    readonly property var inBar: on.filter(a => a.files.includes("Bar.qml"))
    readonly property var running: on.filter(a => a.files.includes("Main.qml"))
    property int stamp: 0 // a new address, or the old file would be shown again
    function source(about, file) { return "file://" + about.folder + "/" + file + "?v=" + stamp }
    function opt(about, key) { return Settings.o.addons[about.name]?.set?.[key] ?? about.options?.find(o => o.key === key)?.default }
    function reload() { lister.running = true }

    Process {
        id: lister
        running: true
        command: ["den", "addon", "list", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { root.stamp++; root.all = JSON.parse(text) } catch (e) { console.warn("addons:", e) } } }
    }
    // The user's own show again as soon as they are saved.
    Instantiator {
        model: {
            const files = []
            for (const a of root.on) if (a.own) for (const f of ["addon.json", "Bar.qml", "Main.qml"]) files.push(a.folder + "/" + f)
            return files
        }
        FileView { required property string modelData; path: modelData; watchChanges: true; printErrors: false; onFileChanged: soon.restart() }
    }
    Timer { id: soon; interval: 250; onTriggered: root.reload() }
    IpcHandler { target: "addons"; function reload(): void { root.reload() } }
}
