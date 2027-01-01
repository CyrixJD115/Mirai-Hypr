pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Pawprint makes the pictures and films. While it does, it writes down what it is at, so
// that the island can show it and end it. A recorder of another program is noticed by its name.
Singleton {
    id: root
    readonly property string folder: Quickshell.env("XDG_RUNTIME_DIR") + "/pawprint/"
    /// An older one than this shell knows nothing of films.
    property bool able: false
    property var film: null
    readonly property bool paused: film?.paused ?? false
    readonly property bool finishing: film?.finishing ?? false
    readonly property real done: film?.done ?? 0
    /// Another recorder, since when.
    property double other: 0
    readonly property bool filming: film !== null || other > 0
    /// Until when a picture or a film is waited for.
    property double until: 0
    property int left: 0
    property int seconds: 0

    function read(file) { try { return JSON.parse(file.text()) } catch (e) { return null } }
    function count() {
        const now = Date.now()
        left = until > now ? Math.ceil((until - now) / 1000) : 0
        seconds = film ? Math.max(0, ((film.paused || film.finishing ? film.at : now) - film.since - (film.held ?? 0)) / 1000) : other ? (now - other) / 1000 : 0
    }
    onFilmChanged: { other = 0; count() }

    component Note: FileView {
        property var now: null
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: now = root.read(this)
        onLoadFailed: now = null
    }
    Note { id: filmNote; path: root.folder + "film.json"; onNowChanged: root.film = now && now.keeper !== root.dead ? now : null }
    property int dead: 0 // who kept a film and was killed: the note stays until the next one
    Note { id: waitNote; path: root.folder + "wait.json"; onNowChanged: { root.until = now?.until ?? 0; root.count() } }

    property bool watched: false // by the island and whoever else shows it
    Timer {
        interval: root.filming || root.left > 0 ? 1000 : 2500; repeat: true; triggeredOnStart: true
        running: root.watched || root.filming
        property int turn: 0
        onTriggered: {
            // The folder is made with the first film, and can only be watched from then on.
            // The first turn comes while they are still being read.
            if (++turn > 1 && !root.film) filmNote.reload()
            if (turn > 1 && !root.until) waitNote.reload()
            if (!look.running && (!root.film || turn % 5 === 0)) look.running = true
            root.count()
        }
    }
    Process {
        id: look
        // A note whose keeper is gone means nothing.
        command: root.film ? ["test", "-d", "/proc/" + root.film.keeper] : ["pidof", "-q", "wf-recorder"]
        property bool ours: false
        onStarted: ours = root.film !== null
        onExited: code => {
            if (ours) { if (code !== 0) { root.dead = root.film?.keeper ?? 0; root.film = null } }
            else root.other = code !== 0 || root.film ? 0 : root.other || Date.now()
        }
    }
    Process {
        id: ask
        running: true
        command: ["pawprint", "record", "state"]
        stdout: StdioCollector { onStreamFinished: root.able = text.trim().startsWith("{") }
    }

    function run(words) { Quickshell.execDetached(["pawprint", ...words]) }
    /// "screen", or ["area", "10,20 300x200"]; nothing lets the user choose. The sound is as it was chosen, unless told.
    function record(what, sound) {
        const words = [].concat(what ?? [])
        if (able) return run(["record", "toggle", ...words, ...(sound === undefined ? [] : ["--sound", sound ? "desktop" : "none"])])
        ask.running = true // perhaps it was installed since
        Quickshell.execDetached([Directories.recordScriptPath, ...(words[0] === "screen" ? ["--fullscreen"] : words[1] ? ["--region", words[1]] : []), ...(sound ? ["--sound"] : [])])
    }
    function stop() {
        if (left > 0) run(["cancel"])
        else if (film) run(["record", "stop"])
        else Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"])
    }
    function hold() { if (film) run(["record", "pause"]) }
}
