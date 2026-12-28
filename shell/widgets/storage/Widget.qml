import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Io

Base {
    id: root
    reads: true
    property var disks: []
    implicitWidth: opt("width"); implicitHeight: col.height
    Timer { interval: 60000; repeat: true; running: root.seen; triggeredOnStart: true; onTriggered: job.running = true }
    Process {
        id: job
        command: ["df", "-B1", "--output=source,size,used,target", "-x", "tmpfs", "-x", "devtmpfs", "-x", "efivarfs", "-x", "overlay"]
        stdout: StdioCollector { onStreamFinished: {
            const seen = {}, out = []
            for (const line of text.trim().split("\n").slice(1)) {
                const [from, size, used, ...at] = line.trim().split(/\s+/), where = at.join(" ")
                if (!+size || seen[from] || where.startsWith("/boot") || where.startsWith("/efi")) continue
                seen[from] = true
                out.push({ name: where === "/" ? "System" : where.split("/").pop(), size: +size, used: +used })
            }
            root.disks = out
        } }
        stderr: StdioCollector {}
    }
    Column {
        id: col
        width: parent.width
        spacing: 5
        Title { width: parent.width; text: "Storage"; tone: root.tone; side: "↓ " + Readings.show("read") + "   ↑ " + Readings.show("write") }
        Repeater { model: root.disks.slice(0, root.opt("count")); Meter { required property var modelData; width: col.width; name: modelData.name; value: modelData.used / modelData.size; said: Readings.size(modelData.size - modelData.used) + " free"; tone: value > 0.92 ? Theme.rose : root.tone } }
    }
}
