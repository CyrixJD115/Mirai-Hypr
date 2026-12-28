// Driven by the Qt event loop. Every path is inside the runner's temporary home.
const a = arquivos, w = janela, t = a.aba
const base = t.caminho, input = base + "/data #1.txt", sub = base + "/dest"
if (!base.endsWith("/fyzen-explorer-test-fixture")) throw Error("Run workflow.sh in a private fixture")
let count = 0, job = 0
function check(ok, message) {
    if (!ok) throw Error(message)
    ++count
}
function verifyJob() {
    const op = a.operacoes.find(o => o.id === job)
    check(op && op.estado === "ok", JSON.stringify(op || a.operacoes))
}
function copyTarget() { return sub + "/data #1.txt" }
let steps = [
    () => {
        check(t.modelo.rowCount() === 4, "fixture missing " + t.contagem)
        check(t.podeVoltar, "startup history")
        check(a.previa(input).texto.includes("amber"), "text preview")
        check(a.detalhes(input).nome === "data #1.txt", "details")
        check(a.urisDe([input]).includes("data%20%231.txt"), "URI escaping")
        a.definirAtalho("novaAba", "Ctrl+Alt+T")
        check(a.atalhos.novaAba === "Ctrl+Alt+T", "shortcut")
        a.restaurarAtalhos()
        check(a.atalhos.novaAba === "Ctrl+T", "restore shortcut")
        a.zoom = 120
        a.novaAba(sub)
        a.moverAba(1,0)
        check(a.aba.caminho === sub && a.abaAtual === 0, "reorder")
        a.fecharAba(0)
        check(t === a.aba, "tab close")
        a.alternarDivisao()
        check(a.aba !== t && a.ladoAtivo === "direito", "split")
        a.aba.irPara(sub)
        a.ladoAtivo = "esquerdo"
        check(a.aba === t, "focus")
        job = a.copiarParaOutroLado([input])
    },
    () => {
        verifyJob()
        check(a.painelDireito.indiceDe(copyTarget()) >= 0, "copy between panes")
        check(a.desfazerInfo.pode, "undo stack")
        job = a.desfazer()
    },
    () => {
        verifyJob()
        check(a.painelDireito.indiceDe(copyTarget()) < 0, "undo copy")
        a.copiarArea([input])
        check(a.area.quantidade === 1 && a.area.modo === "copiar", "clipboard")
        job = a.colar(sub)
    },
    () => {
        verifyJob()
        a.recortarArea([copyTarget()])
        check(a.area.modo === "recortar", "cut")
        job = a.colar(base + "/second")
    },
    () => {
        verifyJob()
        check(!a.area.quantidade, "cut consumed")
        job = a.soltar(a.urisDe([input]), sub, "link")
    },
    () => {
        verifyJob()
        check(a.painelDireito.item(a.painelDireito.indiceDe(copyTarget())).ehLink, "drop link")
        a.alternarDivisao()
        check(!a.dividido && a.aba === t, "unsplit")
        a.adicionarLocal(sub)
        check(a.alterarPermissoes(input, "640") === "", "mode")
        check(!a.adicionarTag([input], "Amber"), "tag")
        check(a.tagsConhecidas.includes("Amber"), "known tag")
        check(!a.definirAvaliacao([input], 8), "rating")
        check(!a.definirComentario([input], "sample"), "comment")
    },
    () => {
        let item = t.item(t.indiceDe(input))
        check(item.tags.includes("Amber") && item.avaliacao === 8 && item.comentario === "sample", "xattrs")
        check(a.locais[0].itens.some(x => x.caminho === sub), "bookmark")
        a.removerLocal(sub)
        const rule = { modo: "padrao", padrao: "New ###", inicio: 7, passo: 2 }
        const files = [input, base + "/sample.txt"]
        check(a.previaRenomearLote(files, rule)[1].novo === "New 009.txt", "batch preview")
        job = a.renomearLote(files, rule)
    },
    () => {
        verifyJob()
        check(t.indiceDe(base + "/New 007.txt") >= 0, "batch rename")
        job = a.desfazer()
    },
    () => {
        verifyJob()
        check(t.indiceDe(input) >= 0, "batch undo")
        job = a.lixeira([input])
    },
    () => {
        verifyJob()
        check(t.indiceDe(input) === -1, "trash")
        t.irPara("trash:")
    },
    () => {
        let paths = []
        for (let i = 0; i < t.modelo.rowCount(); ++i) {
            const it = t.item(i)
            if (it.origem === input) paths.push(it.caminho)
        }
        check(paths.length === 1, "trash metadata")
        job = a.restaurar(paths)
    },
    () => {
        verifyJob()
        t.voltar()
    },
    () => {
        check(t.indiceDe(input) >= 0, "restore")
        const ticket = a.prepararApagar([base + "/sample.txt"])
        check(ticket.quantidade === 1 && ticket.ficha, "delete ticket")
        job = a.apagarPermanentemente(ticket.ficha)
        check(a.apagarPermanentemente(ticket.ficha) === -1, "ticket replay")
    },
    () => {
        verifyJob()
        check(t.indiceDe(base + "/sample.txt") === -1, "permanent deletion")
        check(a.renomear(input, "../bad") !== "", "reject traversal")
        check(a.renomear(input, "renamed.txt") === "", "single rename")
    },
    () => {
        check(t.indiceDe(base + "/renamed.txt") >= 0, "rename reflected")
        check(a.novaPasta(base, "fresh") === base + "/fresh", "create directory")
        check(a.novoArquivo(base, "more.md") === base + "/more.md", "create file")
    },
    () => {
        check(t.indiceDe(base + "/fresh") >= 0 && t.indiceDe(base + "/more.md") >= 0, "creation reflected")
        t.buscar("amber", { conteudo:true, tag:"Amber", avaliacaoMin:6 })
    },
    () => {
        check(t.modelo.rowCount() === 1 && t.item(0).nome === "renamed.txt", "filtered search")
        t.sairBusca()
        a.lembrarVisaoPorPasta = true
    },
    () => {
        check(t.contagem.includes("folders"), "English footer")
        job = a.copiar([base + "/second/data #1.txt"], sub)
        check(job > 0 && a.ocupado, "started pending copy")
        w.close()
        check(w.visible && w.modalAberto, "close raised the queue instead of abandoning work")
    },
    () => {
        check(a.operacoes.some(o => o.id === job && o.estado === "cancelada"), "cancelled conflict")
        check(w.visible, "kept window open")
        a.definirAtalho("novaAba", "Ctrl+Alt+T")
        t.visao = "grade"
        t.ordem = "tamanho"
        t.mostrarOcultos = true
        console.log("WORKFLOW_OK", count)
        w.close()
    }
]
function next() {
    if (steps.length === 1 && a.ocupado) {
        const issue = a.operacoes.find(op => op.id === job && op.estado === "conflito")
        if (issue) {
            w.close()
            check(w.visible, "pending conflict remained open")
            a.cancelar(job)
        }
    }
    if (a.ocupado || a.panes().some(t => t.carregando || t.buscando) || a.placesJob) {
        w.depois(30, next)
        return
    }
    try {
        steps.shift()()
        if (steps.length) w.depois(110, next)
    } catch (err) {
        console.error("WORKFLOW_FAILED", count, err.message, err.stack)
        w.close()
    }
}
next()
