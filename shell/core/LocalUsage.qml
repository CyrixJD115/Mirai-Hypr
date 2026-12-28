import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

// One local reader serves the sidebar, bar and widgets. Its session index
// stays in memory while visible and is discarded when the screen locks.
Singleton {
    id: root
    required property string client
    required property string script
    signal showDashboard()
    property bool dashboardOpen: false
    property int meters: 0
    readonly property bool enabled: Config.ready && Config.options.policies.ai !== 0
    readonly property bool watching: enabled && !GlobalStates.screenLocked && (dashboardOpen || meters > 0)
    readonly property bool preview: false
    property var snapshot: null
    readonly property var usage: snapshot?.usage
    readonly property bool available: typeof usage?.percentRemaining === "number"
        && (usage.resetAt > now || (usage.live && !usage.resetAt && now - usage.lastUpdatedAt <= 900))
    readonly property real remaining: available ? usage.percentRemaining : 0
    readonly property bool stale: available && (usage.isStale || now - usage.lastUpdatedAt > 900)
    readonly property string status: !connected ? (statusMessage ? "Offline" : "Waiting")
        : stale ? "Stale" : !available ? "Local" : usage.viaApi ? "API" : usage.live ? "Live" : "Cached"
    property string statusMessage: ""
    property string refreshError: ""
    property string lastData: ""
    property double now: Date.now() / 1000
    property bool connected: false
    property bool refreshing: false
    property bool polling: false
    property var pending: null

    function poll() {
        if (!watching || polling || refreshing || !worker.running) return
        polling = true
        worker.write('{"op":"snapshot"}\n')
    }
    function refreshNow() {
        if (!watching) return
        if (!worker.running) { worker.running = true; return }
        if (refreshing) return
        refreshError = ""
        refreshing = true
        worker.write('{"op":"refresh"}\n')
    }
    function act(request, callback) {
        if (!watching || !connected || pending) {
            callback(false, client + " usage is busy or unavailable.")
            return
        }
        pending = callback
        worker.write(JSON.stringify(request) + "\n")
    }
    function openSession(sessionId, mode, callback) {
        act({op: "open", sessionId, mode}, callback)
    }
    function complete(ok, message) {
        const done = pending
        pending = null
        if (done) done(ok, message)
    }
    function receive(line) {
        let reply
        try { reply = JSON.parse(line) }
        catch (_) { fail("Could not read " + client + " usage."); return }
        now = Date.now() / 1000
        if (reply.data) {
            const data = JSON.stringify(reply.data)
            if (!snapshot || lastData !== data) {
                lastData = data
                snapshot = reply.data
            }
            statusMessage = ""
            connected = true
        }
        if (reply.op === "initial") return
        if (reply.op === "refresh") {
            refreshing = false
            refreshError = reply.error || ""
        } else if (reply.op === "snapshot") {
            polling = false
            if (!reply.ok) {
                statusMessage = reply.error
                connected = false
            }
        } else {
            complete(reply.ok, reply.error || "")
        }
    }
    function fail(message) {
        connected = false
        statusMessage = message
        polling = refreshing = false
        complete(false, message)
    }
    onDashboardOpenChanged: if (dashboardOpen) Qt.callLater(poll)
    onWatchingChanged: {
        if (watching) worker.running = true
        else if (!pending) worker.running = false
    }
    onPendingChanged: if (!pending && !watching) worker.running = false
    Timer {
        repeat: true
        running: root.watching
        interval: root.dashboardOpen ? 5000 : 30000
        onTriggered: root.poll()
    }
    Process {
        id: worker
        command: ["python3", "-I", "-B", Quickshell.shellPath("scripts/" + root.script)]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.receive(line) }
        onStarted: root.poll()
        onExited: {
            root.fail(root.watching ? client + " usage stopped. Refresh to retry." : "")
            if (!root.enabled || GlobalStates.screenLocked) { root.snapshot = null; root.lastData = "" }
        }
    }
}
