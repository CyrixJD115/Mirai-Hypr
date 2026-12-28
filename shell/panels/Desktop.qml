import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.modules.common
import qs.services as II
import qs.modules.common.widgets
import qs.widgets as W

// Wallpaper, its quiet animation, and the widgets.
PanelWindow {
    id: root
    required property var modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    // Above the windows while its widgets are being arranged.
    WlrLayershell.layer: W.Widgets.editing ? WlrLayer.Top : WlrLayer.Background
    WlrLayershell.keyboardFocus: W.Widgets.editing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.namespace: "furarchy-desktop"
    color: Theme.ink

    readonly property var monitor: Hyprland.monitorFor(modelData)
    readonly property var workspace: monitor?.activeWorkspace ?? null
    readonly property bool bare: (workspace?.toplevels.values.length ?? 0) === 0
    readonly property var glide: Config.options.background.parallax
    readonly property real overscan: Settings.o.parallax ? Math.max(1, glide.workspaceZoom) : 1
    // The sidebars push it a little aside.
    readonly property real aside: Settings.o.parallax && glide.enableSidebar ? (GlobalStates.sidebarRightOpen ? 0.15 : 0) - (GlobalStates.sidebarLeftOpen ? 0.15 : 0) : 0
    // Workspaces 1-10 slide the picture from one edge to the other.
    readonly property real slide: Settings.o.parallax && glide.enableWorkspace ? Math.max(0, Math.min(1, ((workspace?.id ?? 1) - 1) / 9)) : 0.5

    readonly property string chosen: Settings.o.screens?.[modelData.name] || Theme.wallpaper
    // At work, a picture with a doubtful name makes way for the theme's own.
    readonly property bool unsafe: {
        const w = Config.options.workSafety, has = (text, words) => words.some(k => k && text.toLowerCase().includes(k.toLowerCase()))
        return w.enable.wallpaper && has(chosen, w.triggerCondition.fileKeywords) && has(II.Network.networkName ?? "", w.triggerCondition.networkNameKeywords)
    }
    readonly property string wallpaper: unsafe ? Theme.pack?.wallpaper ?? "" : chosen

    Item {
        id: scene
        width: root.width * root.overscan; height: root.height * root.overscan
        readonly property real along: Math.max(0, Math.min(1, root.slide + root.aside))
        readonly property real rest: Math.max(0, Math.min(1, 0.5 + root.aside))
        x: -(width - root.width) * (root.glide.vertical ? rest : along); y: -(height - root.height) * (root.glide.vertical ? root.slide : 0.5)
        Behavior on y { NumberAnimation { duration: Settings.o.motion ? 600 : 0; easing.type: Easing.OutCubic } }
        Behavior on x { NumberAnimation { duration: Settings.o.motion ? 600 : 0; easing.type: Easing.OutCubic } }

        Image {
            id: old // the previous wallpaper, held under the new one while it fades in
            anchors.fill: parent; fillMode: Image.PreserveAspectCrop; sourceSize: wall.sourceSize
        }
        Image {
            id: wall
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: false
            sourceSize: Qt.size(Math.ceil(root.width * root.overscan), 0)
            property string path: Theme.still(root.wallpaper)
            onPathChanged: {
                fade.stop()
                old.source = path ? source : ""
                opacity = 0
                source = Theme.fileUrl(path)
            }
            Component.onCompleted: source = Theme.fileUrl(path)
            onStatusChanged: {
                if (status === Image.Ready) fade.restart()
                else if (status === Image.Error) {
                    // A missing selection should never leave the last theme underneath.
                    const cover = Theme.pack?.wallpaper ?? ""
                    if (cover && source.toString() !== Theme.fileUrl(cover)) source = Theme.fileUrl(cover)
                    else old.source = ""
                }
            }
            NumberAnimation { id: fade; target: wall; property: "opacity"; to: 1; duration: Settings.o.motion ? 500 : 0; onFinished: old.source = "" }
        }
        Loader { // A moving wallpaper: silent, and still when nobody can see it.
            anchors.fill: parent
            active: Theme.isLive(root.wallpaper)
            readonly property bool moving: !GlobalStates.screenLocked && Settings.o.ambient && Motion.wallAllowed && (root.bare || Settings.o.ambientBehindWindows)
            sourceComponent: /\.gif$/i.test(root.wallpaper) ? gif : video
            Component { id: gif; AnimatedImage { source: Theme.fileUrl(root.wallpaper); playing: parent.moving; fillMode: Image.PreserveAspectCrop; asynchronous: true } }
            Component {
                id: video
                Item {
                    id: film
                    readonly property bool moving: parent.moving
                    onMovingChanged: moving ? player.play() : player.pause()
                    MediaPlayer { id: player; source: Theme.fileUrl(root.wallpaper); loops: MediaPlayer.Infinite; videoOutput: out; Component.onCompleted: film.moving ? play() : pause() }
                    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
                }
            }
        }
        ShaderEffect {
            id: ambient
            anchors.fill: parent
            visible: Settings.o.ambient && (Theme.effect !== "none" || !!Theme.mark)
            // Half resolution: the effect is soft, and this quarters its cost.
            layer.enabled: Theme.effect !== "strands" // fine lines need every pixel
            layer.smooth: true
            layer.textureSize: Qt.size(width / 2, height / 2)
            property real time: 0
            property real effect: ["none", "drift", "embers", "aurora", "grid", "strands"].indexOf(Theme.effect)
            property vector2d size: Qt.vector2d(width, height)
            property vector4d mark: Theme.mark && root.wallpaper === Theme.pack?.wallpaper
                ? Qt.vector4d(Theme.mark[0] * width, Theme.mark[1] * height, Math.max(1, Theme.mark[2] * width), 0.2)
                : Qt.vector4d(width / 2, height / 2, Math.max(1, width * 0.10), 0)
            // Taken with each step, or every sample of the music would draw a picture.
            property real sound: 0
            property real load: 0
            property color colA: Theme.neon
            property color colB: Theme.peri
            fragmentShader: Qt.resolvedUrl("../shaders/ambient.frag.qsb")
            // Stands still behind windows, so it costs nothing while you work.
            FrameClock {
                fps: Motion.wallFps
                running: ambient.visible && Motion.wallAllowed && !GlobalStates.screenLocked && (root.bare || Settings.o.ambientBehindWindows)
                onFrame: seconds => {
                    ambient.time += seconds
                    if (Theme.effect !== "strands") return
                    ambient.sound += (Readings.loud - ambient.sound) * 0.3
                    ambient.load += (Sys.cpu - ambient.load) * 0.05
                }
            }
        }
    }

    W.Layer {
        anchors.fill: parent
        screenName: root.modelData.name
        wallpaper: root.wallpaper
        still: !root.bare || GlobalStates.screenLocked
        focus: W.Widgets.editing
        Keys.onEscapePressed: W.Widgets.editing = false
    }
}
