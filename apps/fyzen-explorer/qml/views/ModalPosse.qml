import QtQuick
import "../components"

// Give files to the person at the window. What is counted here is whose the
// files are now, so the question names what would change.
Modal {
    id: mp
    property var lista: []
    property var info: null
    property int leitura: 0
    readonly property bool protegido: !!info && info.protegido !== ""
    readonly property bool nada: !!info && info.completo && info.outros === 0
    cor: protegido ? Tema.alerta : Tema.destaque
    largura: 620
    focoInicial: "cancelar"
    titulo: Ds.t("posse.titulo")
    codigo: "CHOWN // " + (info ? info.usuario.toUpperCase() : "…")
    onCancelado: fechar()
    function pedir(l) {
        lista = l
        info = null
        dentro.marcado = true
        abertos.marcado = true
        abrir()
        leitura = arquivos.start("posse", [l], result => { if (mp.lista === l) mp.info = result }, leitura)
    }
    Leitura {
        width: parent.width; tamanho: 14; color: Tema.texto
        text: mp.protegido ? Ds.t("posse.sistema", { n: mp.info.protegido })
            : Ds.t(mp.lista.length === 1 ? "posse.texto1" : "posse.texto", { n: mp.lista.length === 1 ? mp.lista[0].split("/").pop() || "/" : mp.lista.length, u: mp.info ? mp.info.usuario : "you" })
    }
    Row {
        visible: !mp.protegido
        spacing: 12
        BarraPulso {
            width: 150; height: 8; anchors.verticalCenter: parent.verticalCenter
            // The share that is somebody else's.
            valor: mp.info && mp.info.total ? mp.info.outros / mp.info.total : 0
        }
        Codigo {
            anchors.verticalCenter: parent.verticalCenter; tamanho: 11; color: Tema.secundaria
            text: !mp.info ? Ds.t("posse.lendo") : mp.nada ? Ds.t("posse.suas", { t: mp.info.total })
                : Ds.t(mp.info.completo ? "posse.outros" : "posse.pelomenos", { o: mp.info.outros, t: mp.info.total, d: mp.info.donos.join(", ").toUpperCase() || "?" })
        }
    }
    Marcador { id: dentro; visible: !mp.protegido && !!mp.info && mp.info.temPasta; texto: Ds.t("posse.dentro") }
    Marcador { id: abertos; visible: !mp.protegido; texto: Ds.t("posse.abrir") }
    Codigo { visible: !mp.protegido && !arquivos.adminUnlocked; text: Ds.t("admin.senha"); tamanho: 11; color: Tema.texto3 }
    acoes: [
        Botao { text: Ds.t(mp.protegido ? "modal.fechar" : "conf.cancelar"); tipo: "sutil"; onClicado: mp.fechar() },
        Botao {
            objectName: "takeOwnership"
            visible: !mp.protegido
            text: Ds.t("posse.botao"); tipo: "primario"; habilitado: !!mp.info
            onClicado: { mp.fechar(); arquivos.takeOwnership(mp.lista, dentro.marcado, abertos.marcado) }
        }
    ]
}
