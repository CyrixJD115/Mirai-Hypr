import QtQuick
import "../components"

Item {
    id: g
    property var dados: null
    property string extra: ""
    property bool carregando: false
    property var _escritas: []
    property int _n: 0
    property int _quadro: 0
    readonly property var linhas: Ds.linhasDe(dados)
    readonly property bool completo: !Tema.subtle && !Tema.reduzir && arquivos.movimento === "completo"
    property real _yEscrita: 0
    readonly property alias viewport: scroll
    readonly property alias preview: prev
    readonly property real footerTop: footer.y
    readonly property bool compact: height < 280

    // New facts about the same thing replace the text without typing it again.
    property string _alvo: ""
    onDadosChanged: {
        const alvo = dados && dados.alvo || ""
        if (alvo === "" || alvo !== _alvo) reescrever()
        else if (!escrita.running) _n = linhas.length
        _alvo = alvo
    }
    function reescrever() {
        scroll.cancelFlick()
        scroll.contentY = 0
        escrita.stop()
        _quadro = 0
        const total = dados && dados.linhas ? dados.linhas.length : 0
        if (Tema.subtle || Tema.reduzir || arquivos.movimento === "minimo") { _n = total; return }
        _n = 0
        if (total) escrita.start()
    }
    readonly property alias escritaT: escrita
    Timer {
        id: escrita
        interval: Math.max(6, Tema.d(12)); repeat: true
        onTriggered: {
            g._quadro++
            if (g._quadro >= 3) { g._quadro = 0; g._n++ }
            if (g._n >= g.linhas.length) { stop(); scan.pulsar() }
        }
    }
    readonly property string _ruido: "▚▞#/\\<>[]_=+*01ΞΔ"
    function embaralhar(s) {
        let o = ""
        for (let i = 0; i < Math.min(s.length, 22); i++) o += _ruido[Math.floor(Math.random() * _ruido.length)]
        return o
    }

    Row {
        id: cab
        spacing: 12
        Rotulo { text: Ds.t("log.titulo"); tamanho: 14; color: Tema.destaque }
        Codigo { anchors.verticalCenter: parent.verticalCenter; text: g.dados && g.dados.codigo ? "MODEL LINE " + g.dados.codigo.slice(2) : "MODEL LINE --"; tamanho: 9 }
    }
    Rectangle { y: cab.height + 6; width: parent.width; height: 2; color: Tema.destaque }
    Row {
        id: linhaScan
        anchors.right: parent.right
        y: cab.height + 11
        spacing: 6
        visible: !g.compact && g.linhas.length > 0
        Codigo {
            anchors.verticalCenter: parent.verticalCenter
            text: "SCAN " + String(Math.min(g._n, g.linhas.length)).padStart(2, "0") + "/" + String(g.linhas.length).padStart(2, "0")
            tamanho: 8; color: g._n >= g.linhas.length ? Tema.texto3 : Tema.secundaria
        }
        BarraPulso {
            id: scan
            anchors.verticalCenter: parent.verticalCenter
            width: 64; height: 5
            larguraSeg: 3; vao: 1
            valor: g.linhas.length ? Math.min(1, g._n / g.linhas.length) : 0
            cor: Tema.destaque
        }
    }

    // The header and footer stay pinned while the details, editable metadata
    // and preview scroll together. Never let an icon escape a collapsed frame.
    Flickable {
        id: scroll
        y: cab.height + (g.compact ? 12 : 32)
        width: g.width; height: Math.max(0, footer.y - y - (g.compact ? 0 : 8))
        clip: true
        // The Qt software Shape renderer can paint past a nested clip.
        // Rasterize the viewport at its actual size on that backend only.
        layer.enabled: !Tema.efeitos && height > 0 && contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: Math.max(height, prev.visible ? prev.y + prev.height + 4 : col.implicitHeight + 4)
        onHeightChanged: if (contentY > 0) contentY = Math.min(contentY, Math.max(0, contentHeight - height))
        Column {
            id: col
            width: scroll.width - (Tema.desktop ? 12 : 0)
            spacing: 3
            Codigo { visible: !g.compact; width: parent.width; tamanho: 8; text: "[ 0.000" + (g.dados && g.dados.codigo ? g.dados.codigo.slice(-3) : "000") + "] FYZEN.LINK: MOUNT " + (g.dados && g.dados.codigo ? g.dados.codigo : "--"); elide: Text.ElideRight }
            Codigo { visible: !g.compact; width: parent.width; tamanho: 8; text: "[ 0.01" + (g._n % 10) + "88] DMA: ASSIGNED REGION " + (g.linhas.length * 1024) + " B"; elide: Text.ElideRight }
            Item { visible: !g.compact; width: 1; height: 6 }
            Text {
                textFormat: Text.PlainText
                visible: !g.dados && !g.carregando
                text: Ds.t("log.vazio"); font.family: Tema.fMono; font.pixelSize: 12; color: Tema.texto3
            }
            Text {
                textFormat: Text.PlainText
                visible: g.carregando
                text: Ds.t("log.carregando"); font.family: Tema.fMono; font.pixelSize: 12; color: Tema.secundaria
            }
            Repeater {
                model: g.linhas
                Item {
                    id: ln
                    required property int index
                    required property var modelData
                    readonly property bool escrita: index < g._n
                    readonly property bool escrevendo: index === g._n
                    onEscrevendoChanged: if (escrevendo) g._yEscrita = Qt.binding(() => ln.y + ln.height)
                    onEscritaChanged: if (escrita && g.completo && g.escritaT.running) cintila.restart()
                    SequentialAnimation {
                        id: cintila
                        PropertyAction { target: val; property: "opacity"; value: 0.35 }
                        PauseAnimation { duration: Tema.d(33) }
                        PropertyAction { target: val; property: "opacity"; value: 0.8 }
                        PauseAnimation { duration: Tema.d(33) }
                        PropertyAction { target: val; property: "opacity"; value: 1 }
                    }
                    width: col.width
                    height: Math.max(rot.implicitHeight, val.implicitHeight) + 2
                    visible: escrita || escrevendo
                    Text {
                        textFormat: Text.PlainText
                        id: rot
                        width: Math.min(150, col.width * 0.42)
                        text: "> " + ln.modelData.rotulo + " " + ".".repeat(Math.max(2, 16 - ln.modelData.rotulo.length))
                        font.family: Tema.fMono; font.pixelSize: 11
                        color: Tema.texto3
                        elide: Text.ElideRight
                    }
                    Text {
                        textFormat: Text.PlainText
                        id: val
                        x: rot.width + 4
                        width: col.width - x
                        text: ln.escrita ? ln.modelData.valor : (g.embaralhar(ln.modelData.valor) + "▌")
                        font.family: ln.escrita ? Tema.fTexto : Tema.fMono; font.pixelSize: 12
                        color: ln.escrita ? Tema.texto : Tema.secundaria
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
            Text {
                textFormat: Text.PlainText
                visible: g.extra !== "" && g._n >= g.linhas.length
                text: "> " + g.extra; font.family: Tema.fMono; font.pixelSize: 11; color: Tema.secundaria
            }
            Text {
                textFormat: Text.PlainText
                visible: !!g.dados && g._n >= g.linhas.length && g.linhas.length > 0
                text: "DONE_"; font.family: Tema.fMono; font.pixelSize: 11; color: Tema.destaque
            }
            Item { width: 1; height: 4; visible: meta.visible }
            Metadados {
                id: meta
                visible: !!g.dados && !!g.dados.meta && g._n >= g.linhas.length
                width: col.width
                compacto: true
                caminhos: g.dados && g.dados.meta ? g.dados.meta.caminhos : []
                tags: g.dados && g.dados.meta ? g.dados.meta.tags : []
                avaliacao: g.dados && g.dados.meta ? g.dados.meta.avaliacao : 0
                comentario: g.dados && g.dados.meta ? g.dados.meta.comentario : ""
            }
        }

        Rectangle {
            visible: g.completo && escrita.running
            x: 0; width: parent.width; height: 1
            y: col.y + g._yEscrita + 1
            Behavior on y { NumberAnimation { duration: Tema.d(30) } }
            color: Tema.alfa(Tema.secundaria, 0.8)
            Rectangle {
                anchors.bottom: parent.top; width: parent.width; height: 14
                gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Tema.alfa(Tema.secundaria, 0.12) } }
            }
        }

        Item {
            id: prev
            opacity: visible ? 1 : 0
            scale: Tema.full ? 0.94 + 0.06 * opacity : 1
            Behavior on opacity { NumberAnimation { duration: Tema.padrao } }
            visible: !!g.dados && g._n >= g.linhas.length && (!!g.dados.miniatura || !!g.dados.iconeUrl)
            y: col.y + col.implicitHeight + 16
            width: col.width; height: Math.min(170, Math.max(96, scroll.height - y - 8))
            clip: true
            Chanfro { anchors.fill: parent; corte: 8; preenchimento: Tema.alfa(Tema.fundo, 0.6); borda: Tema.alfa(Tema.destaque, 0.4) }
            Image {
                id: mini
                anchors.fill: parent; anchors.margins: 6
                fillMode: Image.PreserveAspectFit
                source: g.dados ? arquivos.thumbnail(g.dados.miniatura) : ""
                sourceSize.width: 400
                asynchronous: true
                readonly property bool ok: status === Image.Ready && implicitWidth > 1
                visible: ok
            }
            Icone {
                anchors.centerIn: parent
                width: 56; height: 56
                visible: !mini.ok && !!g.dados
                fonte: g.dados ? (g.dados.iconeUrl || "") : ""
                path: g.dados ? (g.dados.caminho || "") : ""
                folder: !!g.dados && !!g.dados.ehPasta
                cor: Tema.destaque
            }
        }

    }
    Rolagem { anchors.fill: scroll; alvo: scroll; passo: 96 }
    Rectangle { id: footer; visible: !g.compact; y: g.compact ? g.height : rodLog.y - 8; width: parent.width; height: 2; color: Tema.destaque }
    Codigo { id: rodLog; visible: !g.compact; anchors.bottom: parent.bottom; text: "TRK.TLCAS " + (g.dados && g.dados.codigo ? g.dados.codigo.slice(2) : "000000"); tamanho: 9; color: Tema.destaque }
}
