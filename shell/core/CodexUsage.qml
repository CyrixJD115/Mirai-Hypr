pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

// One connection for every screen. The existing Codex Usage helper owns account
// access, indexing, model writes and launching sessions. No credentials in QML.
Singleton {
    id: root
    readonly property string client: "Codex"
    property bool dashboardOpen: false
    property int meters: 0
    signal showDashboard()
    property var snapshot: null
    property bool connected: false
    property bool refreshing: false
    property string statusMessage: ""
    readonly property string fixture: Quickshell.env("FURARCHY_CODEX_PREVIEW") || ""
    readonly property bool preview: !!fixture
    readonly property int port: Number(Quickshell.env("FURARCHY_CODEX_PORT") || "47631")
    readonly property bool enabled: !preview && port >= 1024 && port <= 65535 && Config.ready && Config.options.policies.ai !== 0
    readonly property bool watching: enabled && !GlobalStates.screenLocked && (dashboardOpen || meters > 0)
    readonly property var usage: snapshot?.usage ?? null
    readonly property bool available: !!usage && !["Loading", "No account snapshot", "Local activity estimate"].includes(usage.source)
        && typeof usage.percentRemaining === "number" && isFinite(usage.percentRemaining)
    readonly property real remaining: available ? Math.max(0, Math.min(1, usage.percentRemaining)) : 0
    readonly property string status: {
        if (preview) return "Preview"
        if (!connected) return (statusMessage || !enabled) ? "Offline" : "Waiting"
        const error = snapshot?.diagnostics?.accountFetchError || ""
        if (/sign in|signed out|unauthori[sz]ed|401|login/i.test(error)) return "Signed out"
        if (!usage || usage.source === "Loading") return "Waiting"
        if (usage.source === "Local activity estimate") return "Estimated"
        if (!available) return "Unavailable"
        if (error || usage.isStale || (usage.lastUpdatedAt && now - usage.lastUpdatedAt > 900)) return "Stale"
        return "Live"
    }
    readonly property bool stale: status !== "Live" && !preview
    property double now: Date.now() / 1000
    property string lastResponse: ""
    property bool polling: false
    property double beforeRefresh: 0

    FileView {
        path: root.fixture
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text())
                if (!data.usage) throw new Error()
                root.snapshot = data
                root.connected = true
                root.statusMessage = "Preview data. Actions are disabled."
            } catch (_) { root.statusMessage = "Invalid preview data." }
        }
    }
    Process {
        id: starter
        command: ["systemctl", "--user", "start", "codex-usage-helper.service"]
        stderr: StdioCollector {}
        onExited: code => {
            if (code) root.statusMessage = "Could not start the helper. Run apps/install-codex.sh in Mirai-Hypr."
            else retry.restart()
        }
    }
    Timer { id: retry; interval: 650; onTriggered: root.poll() }
    function startHelper() {
        if (!enabled || starter.running) return
        statusMessage = "Starting the helper…"
        starter.running = true
    }
    Timer {
        interval: root.refreshing ? 800 : root.dashboardOpen && root.connected ? 5000 : 30000
        repeat: true
        running: root.watching
        onTriggered: root.poll()
    }
    onWatchingChanged: if (watching) Qt.callLater(poll)
    onDashboardOpenChanged: if (dashboardOpen) Qt.callLater(poll)
    Timer {
        id: watchdog
        interval: 33000
        onTriggered: {
            root.refreshing = false
            root.statusMessage = "Refresh timed out. Showing the last reading."
        }
    }
    // Qt's XMLHttpRequest has no reliable timeout. A hung local process
    // should not block the next poll or leave Save disabled indefinitely.
    Component {
        id: deadline
        Timer {
            required property var expire
            interval: 10000
            running: true
            onTriggered: expire()
        }
    }
    function request(path, body, done) {
        if (!enabled) { done(false, {error: "Helper actions are disabled."}); return }
        const xhr = new XMLHttpRequest()
        xhr.open(body === null ? "GET" : "POST", "http://127.0.0.1:" + port + path)
        xhr.setRequestHeader("Content-Type", "application/json")
        let finished = false
        const timer = deadline.createObject(root, { expire: () => {
            if (finished) return
            finished = true
            xhr.abort()
            timer.destroy()
            done(false, {error: "The usage helper timed out."})
        }})
        xhr.onreadystatechange = () => {
            if (finished || xhr.readyState !== XMLHttpRequest.DONE) return
            finished = true
            timer.stop()
            timer.destroy()
            let reply = null
            try { reply = JSON.parse(xhr.responseText) } catch (_) {}
            done(xhr.status >= 200 && xhr.status < 300 && !!reply, reply, xhr.responseText)
        }
        xhr.send(body === null ? null : JSON.stringify(body))
    }
    function poll() {
        if (polling || !watching) return
        polling = true
        request("/snapshot", null, (ok, data, raw) => {
            polling = false
            now = Date.now() / 1000
            if (!ok || !data?.usage) {
                connected = false
                statusMessage = "Codex Usage helper offline."
                return
            }
            if (!connected || raw !== lastResponse) {
                lastResponse = raw
                snapshot = data
                statusMessage = ""
            }
            connected = true
            if (refreshing && Number(data.generatedAt) > beforeRefresh) {
                watchdog.stop()
                refreshing = false
            }
        })
    }
    function refreshNow() {
        if (refreshing || !enabled) return
        beforeRefresh = Number(snapshot?.generatedAt || 0)
        refreshing = true
        statusMessage = ""
        watchdog.restart()
        request("/refresh", {}, (ok, data) => {
            if (!ok || data?.usage) {
                watchdog.stop()
                refreshing = false
                if (!ok) statusMessage = "The helper could not refresh usage."
            }
            poll()
        })
    }
    function setModel(model, reasoningEffort, serviceTier, handler) {
        request("/model", {model, reasoning: reasoningEffort, serviceTier}, (ok, reply) => {
            if (ok && reply?.ok) {
                if (reply.modelSettings && snapshot)
                    snapshot = Object.assign({}, snapshot, {modelSettings: reply.modelSettings})
                lastResponse = ""
                poll()
            }
            if (handler) handler(!!(ok && reply?.ok), reply?.error || "Could not change defaults.")
        })
    }
    function openSession(sessionId, mode, handler) {
        request("/open", {sessionId, mode}, (ok, reply) => {
            if (handler) handler(!!(ok && reply?.ok), reply?.error || "Could not open this session.")
        })
    }
}
