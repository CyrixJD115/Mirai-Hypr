import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Process {
    id: screenshotProc
    running: true
    property string screenshotDir: Directories.screenshotTemp
    required property ShellScreen screen
    property string screenshotPath: `${screenshotDir}/image-${screen.name}`
    command: ["bash", "-c", 'umask 077; mkdir -p -- "$1" && exec grim -o "$2" "$3"',
        "screenshot", screenshotDir, screen.name, screenshotPath]
}
