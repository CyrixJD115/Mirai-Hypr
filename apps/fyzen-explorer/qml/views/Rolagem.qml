import QtQuick
import "../components"

// Detented wheels advance a destination. A single per-frame animation follows
// it without restarting on rapid input. Touchpads already supply motion and
// momentum in logical pixels, so scale them without adding another glide.
Item {
    id: r
    property Flickable alvo: null
    property real passo: 96
    property bool zoomEnabled: false
    property bool showBar: true
    readonly property real speed: Math.max(0.5, Math.min(3, Number(arquivos.profile.scrollSpeed) || 1))
    readonly property real inicio: alvo ? alvo.originY - alvo.topMargin : 0
    readonly property real fim: alvo ? Math.max(inicio, alvo.originY + alvo.contentHeight + alvo.bottomMargin - alvo.height) : 0
    readonly property bool cabe: fim <= inicio
    readonly property bool scrolling: glide.running
    property real destination: 0
    property real lastY: 0
    property real zoomRemainder: 0

    function limitar(y) { return Math.max(inicio, Math.min(fim, y)) }
    function stop() { glide.running = false }
    onVisibleChanged: if (!visible) stop()
    onAlvoChanged: stop()
    function setY(y) {
        alvo.contentY = limitar(y)
        lastY = alvo.contentY
    }
    function irPara(y, suave) {
        if (!alvo) return
        if (alvo.flicking) alvo.cancelFlick()
        destination = limitar(y)
        const delta = destination - alvo.contentY
        if (!suave || Tema.reduzir || Math.abs(delta) < 1) {
            stop()
            setY(destination)
        } else if (!glide.running) {
            // Give feedback on the input event even before the first frame.
            setY(alvo.contentY + delta * 0.14)
            glide.running = true
        }
    }
    function mover(delta) {
        if (!alvo || !delta || cabe) return
        // Discard pending momentum on reversal or external navigation.
        if (glide.running && (alvo.contentY !== lastY || (destination - lastY) * delta <= 0)) stop()
        irPara((glide.running ? destination : alvo.contentY) + delta, true)
    }
    FrameAnimation {
        id: glide
        running: false
        onTriggered: {
            const view = r.alvo
            if (!view || view.dragging || view.flicking || view.contentY !== r.lastY) {
                r.stop()
                return
            }
            const end = r.limitar(r.destination)
            // Exponential decay with a 24 ms time constant is independent
            // of display refresh rate and settles a 110 px step in ~130 ms.
            const remaining = (end - r.lastY) * Math.exp(-frameTime / 0.024)
            if (Tema.reduzir || Math.abs(remaining) < 0.55) {
                r.stop()
                r.setY(end)
            } else r.setY(end - remaining)
        }
    }
    Timer { id: clearZoom; interval: 300; onTriggered: r.zoomRemainder = 0 }
    WheelHandler {
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (ev) => {
            if (!r.alvo) return
            if (ev.phase === Qt.ScrollBegin) r.stop()
            const precise = Ds.usePixelDelta(ev)
            if (r.zoomEnabled && (ev.modifiers & Qt.ControlModifier)) {
                r.stop()
                const ticks = precise ? ev.pixelDelta.y / 80 : ev.angleDelta.y / 120
                if (ticks * r.zoomRemainder < 0) r.zoomRemainder = 0
                r.zoomRemainder += ticks
                const steps = Math.trunc(r.zoomRemainder)
                if (steps) {
                    Ds.janela.zoom(steps)
                    r.zoomRemainder -= steps
                }
                clearZoom.restart()
                return
            }
            if (r.cabe) return
            if (precise) r.irPara(r.alvo.contentY - ev.pixelDelta.y * r.speed, false)
            else r.mover(-ev.angleDelta.y / 120 * r.passo * r.speed)
        }
    }

    Item {
        id: trilho
        visible: r.showBar && !r.cabe
        anchors.right: parent.right
        width: maTrilho.containsMouse || maTrilho.pressed ? 10 : 6
        height: parent.height
        Behavior on width { enabled: !Tema.reduzir; NumberAnimation { duration: Tema.d(90) } }
        Rectangle { anchors.fill: parent; color: Tema.alfa(Tema.linha, maTrilho.containsMouse ? 0.55 : 0.25) }
        Rectangle {
            id: alca
            width: parent.width
            y: r.cabe ? 0 : (trilho.height - height) * (r.limitar(r.alvo.contentY) - r.inicio) / (r.fim - r.inicio)
            height: r.alvo ? Math.min(trilho.height, Math.max(30, r.alvo.visibleArea.heightRatio * trilho.height)) : 0
            color: Tema.alfa(Tema.destaque, maTrilho.pressed && maTrilho.arrastando ? 1 : 0.6)
        }
        MouseArea {
            id: maTrilho
            anchors.fill: parent; anchors.leftMargin: -4
            hoverEnabled: true
            preventStealing: true
            property bool arrastando: false
            property real dy: 0
            onPressed: (e) => {
                r.stop()
                if (e.y >= alca.y && e.y <= alca.y + alca.height) { arrastando = true; dy = e.y - alca.y }
                else { arrastando = false; r.irPara(r.alvo.contentY + (e.y < alca.y ? -1 : 1) * r.alvo.height * 0.9, true) }
            }
            onPositionChanged: (e) => {
                if (!arrastando) return
                const livre = Math.max(1, trilho.height - alca.height)
                const frac = Math.max(0, Math.min(1, (e.y - dy) / livre))
                r.irPara(r.inicio + frac * (r.fim - r.inicio), false)
            }
            onReleased: arrastando = false
        }
    }
}
