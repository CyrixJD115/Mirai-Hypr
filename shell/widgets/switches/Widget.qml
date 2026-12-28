import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    implicitWidth: grid.width; implicitHeight: grid.height
    Grid {
        id: grid
        columns: root.opt("columns"); spacing: 6
        component One: Toggle { property string key; visible: root.opt(key); tone: root.tone }
        One { key: "night"; symbol: "nightlight"; text: "Night"; on: II.Hyprsunset.temperatureActive; onClicked: II.Hyprsunset.toggleTemperature() }
        One { key: "quiet"; symbol: "notifications_off"; text: "Quiet"; on: II.Notifications.silent; onClicked: II.Notifications.silent = !II.Notifications.silent }
        One { key: "awake"; symbol: "coffee"; text: "Awake"; on: II.Idle.inhibit; onClicked: II.Idle.toggleInhibit() }
        One { key: "mute"; symbol: "volume_off"; text: "Mute"; on: Audio.muted; onClicked: Audio.toggleMute() }
        One { key: "mic"; symbol: "mic_off"; text: "Mic off"; on: Audio.mic?.audio?.muted ?? false; enabled: !!Audio.mic?.audio; onClicked: Audio.mic.audio.muted = !Audio.mic.audio.muted }
        One { key: "ambience"; symbol: "graphic_eq"; text: "Ambience"; on: Settings.o.ambience; onClicked: Ambience.toggle() }
        One { key: "sounds"; symbol: "music_note"; text: "Sounds"; on: Settings.o.sounds; onClicked: Settings.o.sounds = !Settings.o.sounds }
        One { key: "games"; symbol: "sports_esports"; text: "Game mode"; on: Settings.o.gameMode; onClicked: Settings.o.gameMode = !Settings.o.gameMode }
        One { key: "motion"; symbol: "animation"; text: "Movement"; on: Settings.o.motion; onClicked: Settings.o.motion = !Settings.o.motion }
    }
}
