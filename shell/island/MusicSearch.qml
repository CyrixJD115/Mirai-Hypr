pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import qs.services
import qs.modules.common

ColumnLayout {
    id: root
    readonly property bool audd: SongRec.provider === "audd"
    readonly property bool mic: SongRec.monitorSourceString === "input"
    spacing: 12
    RowLayout {
        enabled: !SongRec.running
        spacing: 6
        Label { sign: true; text: "Provider"; Layout.preferredWidth: 105 }
        IslandButton {
            Layout.fillWidth: true
            symbol: "graphic_eq"; text: "Shazam · SongRec"
            selected: !root.audd
            onClicked: SongRec.provider = "songrec"
        }
        IslandButton {
            Layout.fillWidth: true
            symbol: "music_note"; text: "AudD"
            selected: root.audd
            onClicked: SongRec.provider = "audd"
        }
    }
    RowLayout {
        enabled: !SongRec.running
        spacing: 6
        Label { sign: true; text: "Input"; Layout.preferredWidth: 105 }
        IslandButton {
            Layout.fillWidth: true
            symbol: "volume_up"; text: "System audio"
            selected: !root.mic
            onClicked: SongRec.toggleMonitorSource(SongRec.MonitorSource.Monitor)
        }
        IslandButton {
            Layout.fillWidth: true
            symbol: "mic"; text: "Microphone"
            selected: root.mic
            onClicked: SongRec.toggleMonitorSource(SongRec.MonitorSource.Input)
        }
    }
    RowLayout {
        enabled: !SongRec.running
        spacing: 6
        Label { sign: true; text: "Time limit"; Layout.preferredWidth: 105 }
        Repeater {
            model: [...new Set([12, Config.options.musicRecognition.timeout, 30, 60])].sort((a, b) => a - b)
            IslandButton {
                required property int modelData
                Layout.fillWidth: true
                text: modelData + " s"
                selected: SongRec.timeoutDuration === modelData
                onClicked: SongRec.timeoutDuration = modelData
            }
        }
    }
    RowLayout {
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: SongRec.running ? "Listening · " + SongRec.sourceName + " · " + SongRec.providerName
                : !SongRec.ready ? "Set AUDD_API_TOKEN in the shell environment to use AudD."
                : SongRec.errorMessage || (root.audd ? "Sends up to 10 seconds of audio to AudD." : "SongRec sends an audio fingerprint to Shazam.")
            color: !SongRec.ready || SongRec.errorMessage ? Theme.amber : Theme.dim
            font.pixelSize: 12; track: 0
        }
    }
    RowLayout {
        visible: !!SongRec.recognizedTrack.title
        Label {
            Layout.fillWidth: true
            text: SongRec.trackText()
            font.pixelSize: 13; color: Theme.fg; track: 0
        }
        IslandButton { visible: !!SongRec.recognizedTrack.url; symbol: "open_in_new"; hint: "Open match"; onClicked: SongRec.openResult("provider") }
        IslandButton { text: "YouTube"; onClicked: SongRec.openResult("youtube") }
        IslandButton { text: "Spotify"; onClicked: SongRec.openResult("spotify") }
        IslandButton { symbol: "content_copy"; hint: "Copy song and artist"; onClicked: SongRec.openResult("copy") }
    }
}
