import QtQuick
import "../components"

// The header code changes on a timer. Minimal motion keeps it still.
Text {
    id: c
    property string prefixo: "SYNC"
    property int intervalo: 7000
    property int semente: 0
    property int _k: 0
    readonly property string valor: {
        let h = (semente * 2654435761 + _k * 40503 + 0x9E37) >>> 0
        return (h & 0xFFFF).toString(16).toUpperCase().padStart(4, "0") + "·" + String((h >>> 16) % 100).padStart(2, "0")
    }
    text: prefixo + " " + valor
    font.family: Tema.fMono; font.pixelSize: 10
    color: Tema.texto3
    Timer {
        interval: c.intervalo; repeat: true
        running: !Tema.subtle && arquivos.movimento !== "minimo" && c.visible && Qt.application.state === Qt.ApplicationActive
        onTriggered: { c._k++; if (!Tema.reduzir && !Tema.subtle && arquivos.movimento === "completo") pisca.restart() }
    }
    SequentialAnimation {
        id: pisca
        PropertyAction { target: c; property: "opacity"; value: 0.25 }
        PauseAnimation { duration: Tema.d(33) }
        PropertyAction { target: c; property: "opacity"; value: 1 }
    }
}
