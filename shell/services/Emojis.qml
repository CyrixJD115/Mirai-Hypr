pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var list: []
    readonly property var preparedEntries: list.map(entry => ({ name: Fuzzy.prepare(entry), entry }))
    function fuzzyQuery(search: string): var {
        if (!search.trim()) return list
        return Fuzzy.go(search, preparedEntries, { key: "name" }).map(r => r.obj.entry)
    }
    Process {
        running: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/emoji.py")]
        stdout: StdioCollector {
            onStreamFinished: root.list = text.split("\n").map(line => line.trim()).filter(Boolean)
        }
    }
}
