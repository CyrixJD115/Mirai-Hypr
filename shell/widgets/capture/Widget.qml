import QtQuick
import Quickshell
import qs
import qs.core
import qs.parts
import qs.widgets
import qs.modules.common
import qs.modules.ii.overlay

Base {
    id: root
    implicitWidth: grid.width; implicitHeight: grid.height
    Grid {
        id: grid
        columns: root.opt("columns") ?? 4; spacing: 6
        Toggle { symbol: "screenshot_region"; text: "Part"; tone: root.tone; onClicked: OverlayContext.shoot(false) }
        Toggle { symbol: "photo_camera"; text: "Screen"; tone: root.tone; onClicked: OverlayContext.shoot(true) }
        Toggle { symbol: "radio_button_checked"; text: on ? Live.span(Live.recordingFor) : "Record"; on: !!Live.recordingSince; tone: on ? Theme.rose : root.tone; onClicked: OverlayContext.record() }
        Toggle { symbol: "screen_record"; text: "Record part"; enabled: !Live.recordingSince; tone: root.tone; onClicked: OverlayContext.recordPart() }
        Toggle { symbol: "folder_open"; text: "Recordings"; tone: root.tone; onClicked: { GlobalStates.overlayOpen = false; Qt.openUrlExternally("file://" + (Config.options.screenRecord.savePath || Quickshell.env("HOME") + "/Videos")) } }
    }
}
