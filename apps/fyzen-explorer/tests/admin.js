// Every refusal leads to an offer, root's work goes through the helper, and
// nothing keeps its rights longer than asked.
const tab = arquivos.aba, base = tab.caminho, ask = janela.accessDialog, own = janela.ownershipDialog
if (!base.endsWith("/fyzen-admin-fixture")) throw Error("Run admin.sh in its private world")
const at = name => base + "/" + name
const timer = Qt.createQmlObject("import QtQuick; Timer { interval: 30; repeat: true }", janela)
let checks = 0, notes = [], ended = []
function check(ok, message) { if (!ok) throw Error(message + " | " + notes.join(" / ")); checks++ }
arquivos.notificar.connect((level, text) => notes.push(level + ": " + text))
arquivos.operacaoTerminou.connect((id, state, text) => ended.push(state + ": " + text))
const names = () => { const l = []; for (let i = 0; i < tab.modelo.count; i++) l.push(tab.item(i).nome); return l.sort().join() }
let answer = null
function reply(method, args) { answer = null; arquivos.start(method, args, (result, error) => answer = { result: result, error: error }) }
const quiet = () => !arquivos.ocupado && !tab.carregando && !tab.debounce.running && !janela.modalAberto
const steps = [
    () => tab.modelo.count === 4,
    // The user's own folder, full of root's files.
    () => { const t = arquivos.prepararApagar([at("backup")]); arquivos.apagarPermanentemente(t.ficha) },
    () => ask.aberto,
    () => {
        check(ask.pedido.metodo === "apagar" && ask.caminhos.join() === at("backup"), "the offer names the folder")
        check(ended.length === 1 && ended[0].startsWith("erro"), "it was refused first")
        check(!arquivos.admin && !arquivos.adminUnlocked, "nothing is root yet")
    },
    // A password that is not given changes nothing.
    () => { arquivos.novoArquivo(base, "refuse"); ask.fazer() },
    () => !arquivos.adminAsking && notes.some(n => n.includes("not given")),
    () => { check(!arquivos.adminUnlocked && tab.modelo.count >= 4, "refused access stays closed"); arquivos.renomear(at("refuse"), "accept") },
    () => { arquivos.unlockAdmin(() => arquivos.retryAsAdmin("apagar", [[at("backup")]])) },
    () => ended.length === 2,
    quiet,
    () => {
        check(ended[1].startsWith("ok"), "root deletes it: " + ended[1])
        check(arquivos.adminUnlocked && !arquivos.admin, "unlocked, but not in admin mode")
        check(!names().includes("backup"), "it is gone: " + names())
        reply("tab.scan", [at("vault"), {}])
    },
    () => answer !== null,
    () => { check(!answer.result && answer.error.startsWith("No permission"), "reading is still the user's"); notes = []; arquivos.lockAdmin(); reply("admin.state", []) },
    () => answer !== null,
    () => check(answer.result === false && !arquivos.adminUnlocked, "locked"),
    // A folder that only root may read.
    () => { tab.irPara(at("vault")) },
    () => ask.aberto,
    () => { check(ask.abre && tab.caminho === base, "stays outside"); ask.fazer() },
    () => arquivos.admin && tab.caminho === at("vault") && quiet(),
    () => {
        check(names() === "gone.txt,keep.txt,secret.txt", "root sees it: " + names() + tab.erro)
        check(arquivos.previa(at("vault/secret.txt")).texto.startsWith("root was here"), "and what is in a file")
        check(tab.item(0).gravavel, "and may write")
        tab.selecionar(0, "unico")
    },
    () => {
        check(arquivos.novaPasta(at("vault"), "made") === at("vault/made"), "a folder in root's")
        check(arquivos.novaPasta(base, "made") === at("made"), "a folder in the user's")
        janela.fecharNome()
        ended = []
        arquivos.copiar([at("vault/secret.txt")], base)
        arquivos.lixeira([at("vault/gone.txt")])
        arquivos.mover([at("vault/keep.txt")], base)
    },
    () => ended.length === 3,
    () => { check(ended.every(e => e.startsWith("ok")), "all done: " + ended.join()); check(arquivos.renomear(at("keep.txt"), "moved.txt") === "", "renamed") },
    quiet,
    () => { check(arquivos.operacoes.every(o => o.id > 0) && arquivos.desfazerInfo.pode, "one queue"); arquivos.setAdmin(false) },
    quiet,
    () => { check(!arquivos.admin && tab.negado && !tab.modelo.count, "closed again: " + tab.erro); check(!ask.aberto, "without a question"); tab.irPara(base) },
    () => tab.caminho === base && quiet(),
    // Quick changes are offered too.
    () => { check(arquivos.novaPasta(at("old"), "x") === "", "no folder in root's") },
    () => ask.aberto,
    () => { check(ask.pedido.metodo === "novaPasta" && !ask.alvos.length, "offer for a new folder"); ask.fechar() },
    // Whose files these are.
    () => { janela.tomarPosse(["/etc"]) },
    () => own.info !== null,
    () => { check(own.protegido && own.info.protegido === "etc", "the system keeps its owner"); own.fechar() },
    () => { janela.tomarPosse([base.replace("home/fyzen-admin-fixture", "people/other/files")]) },
    () => own.info !== null,
    () => { check(own.protegido, "so do other accounts"); own.fechar() },
    () => { janela.tomarPosse([at("old")]) },
    () => own.info !== null,
    () => check(own.info.outros === 6 && own.info.total === 6 && own.info.donos.join() === "root" && own.info.usuario === "tester", JSON.stringify(own.info)),
    () => { own.fechar(); ended = []; arquivos.takeOwnership(own.lista, true, true) },
    () => ended.length === 1,
    quiet,
    () => { check(ended[0].startsWith("ok"), "taken: " + ended[0]); check(arquivos.desfazerInfo.efeito.includes("owner"), "undo knows: " + arquivos.desfazerInfo.efeito); arquivos.desfazer() },
    () => ended.length === 2,
    quiet,
    () => { check(ended[1].startsWith("ok"), "given back: " + ended[1]); arquivos.start("posse", [[at("old")]], r => own.info = r) },
    () => own.info.outros === 6,
    () => { arquivos.takeOwnership([at("old"), "/etc"], true, true) },
    () => ended.length === 3,
    quiet,
    () => {
        check(ended[2].startsWith("erro") && ended[2].includes("belongs to the system"), "root refuses the system's: " + ended[2])
        // Unlocked access closes by itself.
        check(arquivos.adminUnlocked, "unlocked")
        arquivos.adminUsed = Date.now() - arquivos.adminIdle - 1
    },
    () => !arquivos.adminUnlocked,
    () => reply("admin.state", []),
    () => answer !== null,
    () => { check(answer.result === false, "locked by itself"); timer.stop(); console.log("ADMIN_OK " + checks); Qt.quit() }
]
let step = 0, since = Date.now()
timer.triggered.connect(() => {
    try {
        if (steps[step]() === false) {
            if (Date.now() - since > 9000) throw Error("stuck at step " + step + ": " + steps[step] + " | " + notes.join(" / ") + " | " + ended.join(" / "))
            return
        }
        step++
        since = Date.now()
    } catch (e) { console.error("ADMIN_FAILED step " + step, e); timer.stop(); Qt.exit(1) }
})
timer.start()
