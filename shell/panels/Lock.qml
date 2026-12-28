import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pam
import qs
import qs.core

// The lock screen is the SDDM theme's own scene, loaded from the theme folder.
// This file only stands in for Plasma's locker: it holds the session lock and
// answers the scene's password requests. The scene finds `authenticator` and
// `kscreenlocker_userName` by name, so those two names must stay as they are.
Scope {
    id: root
    readonly property string kscreenlocker_userName: Quickshell.env("USER")
    readonly property string scenePath: "lockscreen/LockScreen.qml"
    readonly property var candidates: [
        Quickshell.env("HOME") + "/.config/furarchy/sddm/furarchy-v4-vortex-greeter/lockscreen-package/contents/",
        "/usr/share/plasma/shells/org.furarchy.vortex.v4.lockscreen/contents/"
    ]
    property Component scene: null
    property bool previewing: false

    readonly property var colours: Settings.o.lockColors ? ({ accent: String(Theme.neon), accent2: String(Theme.peri), rose: String(Theme.rose), bg: String(Theme.bg), ink: String(Theme.ink), fg: String(Theme.fg), steel: String(Theme.steel), dim: String(Theme.dim), clock24: Settings.o.clock24 }) : ({ clock24: Settings.o.clock24 })

    // Away for a while. Films and calls hold these back.
    component Away: IdleMonitor {
        property int minutes
        signal now()
        enabled: minutes > 0
        timeout: Math.max(1, minutes) * 60
        respectInhibitors: true
        onIsIdleChanged: if (isIdle && enabled) now()
    }
    Away { minutes: Settings.o.idleLock; onNow: root.lock() }
    Away {
        minutes: Settings.o.idleScreen
        onNow: Hyprland.dispatch('hl.dsp.dpms({ action = "off" })')
        onIsIdleChanged: if (!isIdle) Hyprland.dispatch('hl.dsp.dpms({ action = "on" })')
    }
    Away { minutes: Settings.o.idleSleep; onNow: { root.lock(); sleep.start() } }
    Timer { id: sleep; interval: 2500; onTriggered: Quickshell.execDetached(["systemctl", "suspend"]) }
    Process { // Holds sleep back for a moment, so that the lock is there first.
        id: guard
        running: Settings.o.lockSleep
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=Mirai", "--why=Locks the screen first", "bash", "-c",
            "exec 3< <(exec stdbuf -oL gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1); trap 'kill $!' EXIT; while read -r l <&3; do [[ $l == *'PrepareForSleep (true'* ]] && { echo lock; sleep 1.5; exit; }; done"]
        stdout: SplitParser { onRead: root.lock() }
        onExited: if (Settings.o.lockSleep) rearm.start()
    }
    Timer { id: rearm; interval: 5000; onTriggered: guard.running = Settings.o.lockSleep }

    // Load the scene before locking: a screen with nothing to type into must never lock.
    function prepare() {
        if (scene) return true
        for (const dir of candidates) {
            const c = Qt.createComponent("file://" + dir + scenePath)
            if (c.status === Component.Ready) { scene = c; return true }
            console.warn("lock scene:", c.errorString())
        }
        return false
    }
    function lock() {
        if (GlobalStates.screenLocked) return
        if (!prepare()) {
            GlobalStates.screenLocked = false
            Quickshell.execDetached(["notify-send", "-u", "critical", "Lock screen", "The SDDM theme's lock scene could not be loaded, so the screen was not locked."])
            return
        }
        previewing = false
        authenticator.reset()
        GlobalStates.screenLocked = true
    }
    function release() { giveUp.stop(); GlobalStates.screenLocked = false; previewing = false; authenticator.reset() }

    QtObject {
        id: authenticator
        signal succeeded()
        signal failed(int kind)
        property string infoMessage: ""
        property string errorMessage: ""
        property bool unlocked: false
        property string secret: ""
        function startAuthenticating() {} // a PAM conversation starts with each attempt
        function stopAuthenticating() {}
        function respond(password) {
            if (pam.active || unlocked) return
            infoMessage = ""; errorMessage = ""
            secret = password
            if (!pam.start()) { secret = ""; failed(0) }
        }
        function reset() { if (pam.active) pam.abort(); secret = ""; unlocked = false; infoMessage = ""; errorMessage = "" }
    }
    PamContext {
        id: pam
        config: "login"
        onPamMessage: {
            if (responseRequired) { respond(authenticator.secret); authenticator.secret = "" }
            else if (messageIsError) authenticator.errorMessage = message
            else authenticator.infoMessage = message
        }
        onCompleted: result => {
            authenticator.secret = ""
            if (result === PamResult.Success) { authenticator.unlocked = true; authenticator.succeeded(); giveUp.restart() }
            else authenticator.failed(0)
        }
    }
    // The password was right: open even if the closing animation never reports back.
    Timer { id: giveUp; interval: 4000; onTriggered: root.release() }

    component Host: Rectangle {
        color: Theme.ink
        Image { // what the scene's closing iris opens onto
            anchors.fill: parent; fillMode: Image.PreserveAspectCrop
            source: Theme.fileUrl(Theme.still(Theme.wallpaper))
            sourceSize.width: width
        }
        Loader {
            id: loader
            anchors.fill: parent; focus: true
            sourceComponent: root.scene
            onLoaded: { if ("configuration" in item) item.configuration = Qt.binding(() => root.colours); item.forceActiveFocus() }
        }
        Connections {
            target: loader.item
            // The scene ends by quitting its process; that would be the whole shell here.
            function onUnlockFinished() { loader.item.demo = true; root.release() }
        }
    }
    WlSessionLock {
        locked: GlobalStates.screenLocked
        WlSessionLockSurface { color: "black"; Host { anchors.fill: parent } }
    }
    // Same scene and same password check in an ordinary window; locks nothing.
    LazyLoader {
        active: root.previewing
        FloatingWindow {
            title: "Lock screen preview"
            implicitWidth: 1280; implicitHeight: 720
            onClosed: root.release()
            Host { anchors.fill: parent }
        }
    }

    // The power menu's Lock button asks through this signal.
    Connections { target: GlobalStates; function onLockRequested() { root.lock() } }
    IpcHandler {
        target: "lock"
        function activate(): void { root.lock() }
        function preview(): void { if (!GlobalStates.screenLocked && root.prepare()) { authenticator.reset(); root.previewing = true } }
    }
    GlobalShortcut { name: "lock"; description: "Locks the screen"; onPressed: root.lock() }
}
