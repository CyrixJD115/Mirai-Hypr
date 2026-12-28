pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    enum MonitorSource { Monitor, Input }

    property var monitorSource: SongRec.MonitorSource.Monitor
    readonly property string monitorSourceString: monitorSourceToString(monitorSource)
    property string provider: "songrec"
    readonly property bool auddConfigured: !!(Quickshell.env("AUDD_API_TOKEN") || "").trim()
    readonly property bool ready: provider !== "audd" || auddConfigured
    readonly property string providerName: provider === "audd" ? "AudD" : "Shazam"
    readonly property string sourceName: monitorSourceString === "input" ? "Microphone" : "System audio"
    property int timeoutInterval: Config.options.musicRecognition.interval
    property int timeoutDuration: Config.options.musicRecognition.timeout
    readonly property bool running: recognizeMusicProc.running
    property bool manuallyStopped: false
    property string errorMessage: ""
    property var recognizedTrack: ({ title: "", subtitle: "", url: "" })

    function toggleRunning(start = !root.running) {
        if (start === root.running) return
        root.manuallyStopped = !start
        if (start) {
            notification.running = false
            root.errorMessage = ""
            root.recognizedTrack = { title: "", subtitle: "", url: "" }
        }
        recognizeMusicProc.running = start
    }

    function toggleMonitorSource(source) {
        if (root.running) return
        root.monitorSource = source ?? (root.monitorSource === SongRec.MonitorSource.Monitor
            ? SongRec.MonitorSource.Input : SongRec.MonitorSource.Monitor)
    }

    function monitorSourceToString(source) {
        return source === SongRec.MonitorSource.Monitor ? "monitor" : "input"
    }

    function handleRecognition(jsonText) {
        let response
        try { response = JSON.parse(jsonText) } catch (_) { response = null }
        if (!response?.track?.title) {
            root.errorMessage = Translation.tr(response?.error || "Unexpected music recognition response.")
            Quickshell.execDetached(["notify-send", "-a", "Shell", "--",
                Translation.tr("Couldn't recognize music"), root.errorMessage])
            return
        }
        root.recognizedTrack = response.track
        const actions = response.track.url
            ? ["-A", "provider=" + root.providerName] : []
        const body = root.trackText().replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        notification.exec(["notify-send", "-a", "Shell", ...actions, "-A", "youtube=YouTube",
            "-A", "spotify=Spotify", "--", Translation.tr("Music Recognized"), body])
    }

    function trackText() {
        return [root.recognizedTrack.title, root.recognizedTrack.subtitle].filter(Boolean).join(" - ")
    }

    function openResult(target) {
        if (!root.recognizedTrack.title) return
        const query = encodeURIComponent(root.trackText())
        if (target === "copy") Quickshell.clipboardText = root.trackText()
        else if (target === "youtube") Qt.openUrlExternally("https://www.youtube.com/results?search_query=" + query)
        else if (target === "spotify") Qt.openUrlExternally("https://open.spotify.com/search/" + query)
        else if (target === "provider" && /^https?:\/\//i.test(root.recognizedTrack.url))
            Qt.openUrlExternally(root.recognizedTrack.url)
    }

    Process {
        id: recognizeMusicProc
        command: [Directories.scriptPath + "/musicRecognition/recognize-music.sh",
            "-p", root.provider, "-s", root.monitorSourceString,
            "-i", String(root.timeoutInterval), "-t", String(root.timeoutDuration)]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.manuallyStopped) root.handleRecognition(this.text)
            }
        }
    }

    Process {
        id: notification
        stdout: StdioCollector {
            onStreamFinished: root.openResult(this.text.trim())
        }
    }
}
