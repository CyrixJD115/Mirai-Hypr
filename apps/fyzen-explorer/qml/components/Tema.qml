pragma Singleton
import QtQuick

Item {
    id: t

    property bool reduzir: false
    property bool efeitos: true

    property var paletaSistema: ({ destaque: "#F75049", secundaria: "#5EF6FF", alerta: "#FB932E", fundo: "#0E0E17" })
    property var paletaPrevia: null
    readonly property bool emPrevia: paletaPrevia !== null
    readonly property var paletaAlvo: emPrevia ? paletaPrevia : paletaSistema
    readonly property color alvo: paletaAlvo.destaque

    readonly property var den: paletaSistema.den || null
    readonly property bool desktop: den !== null
    readonly property var frame: paletaSistema.frame || ({on: false, heavy: false, grid: false,
        line: 1, glow: 1, speed: 1, fps: 60, duration: 0, style: "fade"})
    readonly property bool hologram: desktop && frame.on
    readonly property bool subtle: frame.subtle === true
    readonly property bool full: desktop && !subtle && !reduzir
    readonly property string reveal: !full || !hologram ? "fade" : frame.style
    readonly property int panelTime: reduzir ? 0 : subtle ? d(140) : desktop
        ? Math.max(90, Math.min(640, Math.round(frame.duration * 0.64))) : d(240)

    property color destaque: desktop ? paletaAlvo.destaque : legivel(paletaAlvo.destaque)
    property color secundaria: desktop ? paletaAlvo.secundaria : legivel(paletaAlvo.secundaria)
    property color alerta: desktop ? paletaAlvo.alerta : legivel(paletaAlvo.alerta)
    property color fundo: paletaAlvo.fundo
    // Only interpolate changes after the initial palette has been bound.
    property bool paletteReady: false
    component PaletteChange: Behavior {
        enabled: t.paletteReady && !t.reduzir
        ColorAnimation { duration: t.d(360); easing.type: Easing.OutCubic }
    }
    PaletteChange on destaque {}
    PaletteChange on secundaria {}
    PaletteChange on alerta {}
    PaletteChange on fundo {}

    readonly property color base: desktop ? fundo : mistura(fundo, texto, 0.02)
    readonly property color painel: mistura(fundo, texto, 0.05)
    readonly property color elevado: mistura(fundo, texto, 0.085)
    readonly property color entrada: mistura(fundo, texto, 0.03)
    readonly property color alternado: mistura(fundo, texto, 0.04)
    readonly property color linha: desktop ? den.line : mistura(fundo, texto, 0.17)

    readonly property color texto: desktop ? den.fg : "#DCDCE4"
    readonly property color muted: desktop ? den.dim : "#76768A"
    readonly property color texto2: desktop ? mistura(muted, texto, 0.56) : "#A9A9BA"
    readonly property color texto3: desktop ? mistura(muted, texto, 0.18) : "#76768A"
    readonly property color sucesso: desktop ? den.good : "#1DED83"
    readonly property color erro: alerta
    readonly property color escuro: desktop ? den.ink : "#0E0E17"
    readonly property color escurecer: desktop ? den.ink : "#05050B"

    function alfa(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function luminancia(c) {
        const f = x => x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4)
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
    }
    function legivel(c) {
        c = Qt.color(c)
        for (let k = 0; k <= 1.0001; k += 0.05) {
            const m = mistura(c, Qt.color("#FFFFFF"), k)
            if (luminancia(m) >= 0.205) return m
        }
        return c
    }
    function mistura(a, b, f) {
        return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1)
    }
    readonly property color linhaMarca: alfa(destaque, 0.35)
    readonly property color hover: alfa(destaque, 0.10)
    readonly property color selecao: alfa(destaque, 0.20)
    readonly property color pressionado: alfa(destaque, 0.30)

    readonly property int u: 4
    readonly property int chanfroP: 4
    readonly property int chanfro: 6
    readonly property int chanfroG: 12
    readonly property int marcador: 3

    readonly property string fIdentidade: "Orbitron"
    readonly property string fRotulo: "Rajdhani"
    readonly property string fTexto: Qt.application.font.family
    readonly property string fMono: "JetBrains Mono"

    function d(ms) { return reduzir ? 0 : Math.max(1, Math.round((subtle ? Math.min(ms, 140) : ms) / frame.speed)) }
    readonly property int press: d(60)
    readonly property int micro: d(80)
    readonly property int rapido: d(140)
    readonly property int padrao: d(220)
    readonly property int fechar: d(160)
    readonly property int modal: d(240)
    readonly property int contexto: d(320)
    function arrive(phase, rank) {
        if (phase >= 1) return 1
        const delay = Math.min(0.42, Math.max(0, rank) * 0.038)
        return 1 - Math.pow(1 - Math.max(0, (phase - delay) / (1 - delay)), 3)
    }
}
