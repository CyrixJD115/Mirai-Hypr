import QtQuick
import QtQuick.Particles
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.addons

Addon {
    id: root
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool covered: (Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels?.values.length ?? 0) > 0
            screen: modelData
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "furarchy-snow"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            mask: Region {}
            ParticleSystem {
                id: sky
                anchors.fill: parent
                running: Settings.o.motion && !GlobalStates.screenLocked
                paused: win.covered
                readonly property int life: 16000 / root.opt("speed")
                ImageParticle { source: "flake.svg"; color: root.opt("accent") ? Theme.neon : "white"; alpha: 0.75; alphaVariation: 0.25; entryEffect: ImageParticle.Fade; rotationVariation: 180; rotationVelocityVariation: 30 }
                Emitter {
                    width: parent.width * 1.2; x: -parent.width * 0.1; y: -20; height: 1
                    emitRate: root.opt("flakes") * 1000 / sky.life
                    lifeSpan: Math.min(sky.life, 60000); startTime: lifeSpan
                    size: 9; sizeVariation: 6
                    velocity: AngleDirection { angle: 90; angleVariation: 12; magnitude: win.height * 1.1 / (sky.life / 1000); magnitudeVariation: magnitude * 0.35 }
                }
                Wander { anchors.fill: parent; xVariance: 60; pace: 30 }
            }
        }
    }
}
