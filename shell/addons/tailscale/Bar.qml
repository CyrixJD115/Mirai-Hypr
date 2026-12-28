import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts
import qs.addons

BarAddon {
    id: root
    property bool up: false
    property string address: ""
    property int online: 0
    property bool busy: change.running
    implicitWidth: row.implicitWidth
    Process {
        id: ask
        running: true
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text)
                    root.up = d.BackendState === "Running"
                    root.address = d.Self?.TailscaleIPs?.[0] ?? ""
                    root.online = Object.values(d.Peer ?? {}).filter(p => p.Online).length
                } catch (e) { root.up = false }
            }
        }
    }
    Timer { interval: 20000; running: true; repeat: true; onTriggered: ask.running = true }
    Process {
        id: change
        stderr: StdioCollector { id: said }
        onExited: code => { ask.running = true; if (code) Quickshell.execDetached(["notify-send", "-a", "Tailscale", "Tailscale said no", said.text.trim().slice(0, 300)]) }
    }
    Row {
        id: row
        anchors.centerIn: parent; spacing: 6
        Grid { // its nine dots
            anchors.verticalCenter: parent.verticalCenter
            columns: 3; spacing: 2
            Repeater {
                model: 9
                Rectangle {
                    required property int index
                    width: 3; height: 3; radius: 2
                    color: root.up && [3, 4, 5, 7].includes(index) ? Theme.neon : Theme.dim
                    opacity: root.busy ? 0.4 : 1
                }
            }
        }
        Label { visible: root.up && root.opt("count"); text: root.online; color: Theme.fg; font.pixelSize: 11 }
    }
    MouseArea {
        anchors.fill: parent; anchors.margins: -4
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: e => {
            if (e.button === Qt.RightButton) { if (root.address) { Quickshell.clipboardText = root.address; Quickshell.execDetached(["notify-send", "-a", "Tailscale", "Copied", root.address]) } }
            else if (!root.busy) { change.command = ["tailscale", root.up ? "down" : "up"]; change.running = true }
        }
    }
}
