import QtQuick
import QtMultimedia

// Plays a film. In a file of its own, because QtMultimedia need not be there.
Item {
    id: root
    property url source
    property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property real at: player.position / 1000
    /// It has shown something. Until then a picture stands there.
    readonly property bool there: player.hasVideo && player.error === MediaPlayer.NoError && out.sourceRect.width > 0
    property real from: 0
    property real to: 0
    property bool quiet: false
    function toggle() { if (playing) player.pause(); else { if (at >= to - 0.05 || at < from) seek(from); player.play() } }
    function seek(s) { player.position = Math.max(0, s * 1000) }
    onAtChanged: if (playing && to > 0 && at >= to) { player.pause(); seek(to) }
    MediaPlayer {
        id: player
        source: root.source
        videoOutput: out
        audioOutput: AudioOutput { muted: root.quiet }
        // The first picture instead of nothing.
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia) pause()
    }
    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectFit }
}
