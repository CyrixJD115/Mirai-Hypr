import QtQuick

// The same shader and uniform layout as shell/parts/Holo.qml. Only create
// GPU effects on a scene graph backend that can run the shell shader.
Item {
    id: frame
    anchors.fill: parent
    visible: Tema.desktop && width > 0 && height > 0
    property color tone: Tema.destaque
    property color ink: Qt.tint(Tema.escuro, Tema.alfa(tone, 0.035))
    property real focusLight: 0.12
    property real progress: 1
    property real travel: 1
    property bool centered: true
    property bool vertical: false
    readonly property real cut: Tema.frame.heavy ? 14 : 9
    Behavior on focusLight { NumberAnimation { duration: Tema.padrao } }

    Loader {
        anchors.fill: parent
        anchors.margins: -14
        active: frame.visible && Tema.hologram && Tema.efeitos
        sourceComponent: ShaderEffect {
            property real margin: 14
            property real open: frame.progress
            property real travel: frame.travel
            property real centered: frame.centered ? 1 : 0
            property real flat_: frame.vertical ? 1 : 0
            property real cut: 14
            property real glow: 0.55 * Tema.frame.glow
            property real body: 0.97
            property real grid: Tema.frame.grid ? 0.65 : 0
            property real lit: frame.focusLight
            property vector2d size: Qt.vector2d(width, height)
            property real heavy: Tema.frame.heavy ? 1 : 0
            property real line: Tema.frame.line
            property color accent: frame.tone
            property color inside: frame.ink
            fragmentShader: "qrc:/assets/shaders/holo.frag.qsb"
        }
    }
    Loader {
        anchors.fill: parent
        active: frame.visible && Tema.hologram && !Tema.efeitos
        sourceComponent: Chanfro {
            preenchimento: frame.ink
            borda: Tema.alfa(frame.tone, Math.min(1, (0.24 + frame.focusLight * 0.38) * Tema.frame.line))
            corte: frame.cut
            cortaSD: true
            cortaIE: true
            cortaSE: false
            cortaID: false
            Repeater {
                model: 2
                Item {
                    required property int index
                    width: Tema.frame.heavy ? 24 : 13
                    height: width
                    x: index ? parent.width - width : 0
                    y: index ? parent.height - height : 0
                    rotation: index * 180
                    opacity: Math.min(1, 0.8 * Tema.frame.line)
                    Rectangle { width: parent.width; height: Tema.frame.heavy ? 3 : 1; color: frame.tone }
                    Rectangle { height: parent.height; width: Tema.frame.heavy ? 3 : 1; color: frame.tone }
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: !Tema.hologram
        radius: 16
        border.color: Tema.mistura(Tema.linha, frame.tone, frame.focusLight * 0.75)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(Tema.fundo, 1.4) }
            GradientStop { position: 1; color: Tema.fundo }
        }
    }
}
