import QtQuick
import "../components"

// Asked when this user may not do something. The password dialog that follows
// belongs to the desktop's polkit agent.
Modal {
    id: ma
    property var pedido: ({})
    readonly property string metodo: pedido.metodo || ""
    readonly property bool abre: metodo === "abrir"
    readonly property var caminhos: {
        const a = (pedido.args || [])[0]
        return typeof a === "string" ? [a] : a ? Array.from(a) : []
    }
    // A link's target and a template are not what has to change hands.
    readonly property var alvos: metodo.startsWith("nov") ? [] : caminhos
    cor: Tema.alerta
    largura: 640
    focoInicial: "cancelar"
    titulo: Ds.t(abre ? "admin.tituloAbrir" : "admin.titulo")
    codigo: "SU // " + (caminhos.length === 1 ? Ds.hexDe(caminhos[0]) : caminhos.length)
    onCancelado: fechar()
    function pedir(p) {
        // One refusal can report more than once. Keep the first question.
        if (aberto) return
        pedido = p
        ficar.marcado = false
        abrir()
    }
    function fazer() {
        const p = pedido, stay = ficar.marcado
        fechar()
        if (abre) { arquivos.setAdmin(true, () => p.aba.irPara(p.args[0])); return }
        arquivos.unlockAdmin(() => {
            arquivos.retryAsAdmin(p.metodo, p.args)
            if (stay) arquivos.setAdmin(true)
        })
    }
    Leitura { width: parent.width; tamanho: 14; color: Tema.texto; text: Ds.t(ma.abre ? "admin.textoAbrir" : "admin.texto") }
    Column {
        visible: ma.caminhos.length > 0
        width: parent.width; spacing: 2
        Repeater {
            model: ma.caminhos.slice(0, 6)
            Text { textFormat: Text.PlainText; required property string modelData; text: "> " + modelData; width: parent.width; elide: Text.ElideMiddle; font.family: Tema.fTexto; font.pixelSize: 12; color: Tema.texto2 }
        }
        Codigo { visible: ma.caminhos.length > 6; text: "+" + (ma.caminhos.length - 6); tamanho: 10 }
    }
    Marcador { id: ficar; visible: !ma.abre && !arquivos.admin; texto: Ds.t("admin.ficar") }
    Codigo { visible: !arquivos.adminUnlocked; text: Ds.t("admin.senha"); tamanho: 11; color: Tema.texto3 }
    acoes: [
        Botao { text: Ds.t("conf.cancelar"); tipo: "sutil"; onClicado: ma.fechar() },
        Botao {
            visible: ma.alvos.length > 0
            text: Ds.t("admin.posse")
            onClicado: { const l = ma.alvos; ma.fechar(); Ds.janela.tomarPosse(l) }
        },
        Botao {
            objectName: "asAdmin"
            text: Ds.t(ma.abre ? "admin.abrir" : ma.metodo === "apagar" ? "admin.apagar" : "admin.fazer")
            tipo: "primario"; cor: Tema.alerta
            onClicado: ma.fazer()
        }
    ]
}
