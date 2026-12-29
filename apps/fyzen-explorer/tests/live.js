// Files are written on screen as they appear on disk and break up as they go,
// in every view, while everything else keeps still or closes the gap.
const tab = arquivos.aba, base = tab.caminho, view = tab.visao
if (!base.endsWith("/fyzen-live-fixture")) throw Error("Run live.sh in a private home")
const events = Qt.createQmlObject("import QtTest; TestEvent {}", janela.contentItem)
const none = Qt.NoModifier, area = () => janela.visao
let checks = 0, deadline, came = [], went = [], changes = 0, low = {}, ghosts = 0, moved = false
function check(ok, message) { if (!ok) throw Error(view + ": " + message); checks++ }
function all(item, match, out = []) {
    if (item.visible === false) return out
    if (match(item)) out.push(item)
    for (const child of item.children) all(child, match, out)
    return out
}
const engine = () => all(area(), x => x.fantasmas !== undefined && x.dado !== undefined)[0]
const items = () => all(area(), x => x.parte !== undefined && x.desvio !== undefined)
const nameOf = x => { const p = x.caminho || (x.model && x.model.caminho) || (x.it && x.it.caminho) || ""; return p.slice(base.length + 1) }
const type = s => { for (const c of s) events.keyClickChar(c, none, 0); events.keyClick(Qt.Key_Return, none, 0) }
tab.mudou.connect((a, b) => { changes++; came = came.concat(a); went = went.concat(b.map(r => r.caminho)) })
function begin() { came = []; went = []; changes = 0; low = {}; ghosts = 0; moved = false }
// Look at every frame, and note how much of each file was shown at least.
function look() {
    const e = engine()
    if (!e) return
    ghosts = Math.max(ghosts, e.fantasmas.count)
    for (const x of items()) {
        const n = nameOf(x)
        if (n) low[n] = Math.min(low[n] ?? 1, x.parte)
        if (Math.abs(x.desvio.x) + Math.abs(x.desvio.y) > 1) moved = true
    }
}
const still = () => { look(); const e = engine(); return !e.ativo && !e.fantasmas.count && items().every(x => x.fantasma || x.morto || x.parte === 1 && x.desvio.x === 0 && x.desvio.y === 0) }
const names = l => l.map(p => p.slice(base.length + 1)).sort().join()
const wait = ms => { let end = 0; return () => { look(); end = end || Date.now() + ms; return Date.now() > end } }
const run = command => () => { begin(); type(command) }
const partly = () => Object.keys(low).filter(n => low[n] < 1).sort().join()
const steps = [
    wait(600),
    () => { check(arquivos.movimento === "completo", "animations are on"); janela.openTerminal(base) },
    () => { const t = janela.terminalPanel.terminal; return t.running && t.activeFocus },
    wait(500),
    still,
    run("mkdir b1 b2; touch b3.txt"),
    () => { look(); return came.length === 3 },
    () => { look(); check(engine().ativo, "something moves"); check(items().find(x => nameOf(x) === "b1").parte < 0.5, "a folder starts as nothing") },
    still,
    () => {
        check(partly() === "b1,b2,b3.txt" && low.b1 < 0.2, "only new files are written in, not " + partly())
        check(moved, "the others make room")
        check(!went.length && !ghosts, "nothing goes")
    },
    // A new name is not a new file.
    run("mv b1 b9"),
    () => { look(); return changes === 1 },
    still,
    () => check(!came.length && !went.length && !ghosts && partly() === "", "a rename moves, " + partly()),
    run("rm -r b2 b3.txt b9"),
    () => { look(); return went.length === 3 },
    () => { look(); const g = items().filter(x => x.fantasma || x.morto); check(g.length === 3 && g.every(x => x.parte > 0.3), "the files stay to break up") },
    still,
    () => {
        check(ghosts === 3 && names(went) === "b2,b3.txt,b9" && partly() === "b2,b3.txt,b9", "they broke up")
        check(low.b2 < 0.3 && tab.modelo.count === 6 && engine().faixa()[1] >= 0, "and are gone")
    },
    // A long run of changes is followed while it goes on.
    run("for i in 1 2 3 4 5 6 7 8 9; do touch w$i.txt; sleep .11; done; sleep 1.5; rm w*.txt"),
    () => { look(); return came.length === 9 },
    () => check(changes >= 2, "followed in " + changes + " steps"),
    () => { look(); return went.length === 9 },
    still,
    () => check(tab.modelo.count === 6, "all of it settled"),
    // Hiding, filtering or sorting files does not touch the disk.
    run("touch .hidden"),
    () => tab._all.some(r => r.nome === ".hidden") && !tab.debounce.running,
    wait(300),
    () => { begin(); tab.filtro = "a1" },
    wait(250),
    () => { tab.filtro = ""; tab.decrescente = true },
    wait(250),
    () => { tab.decrescente = false; tab.recarregar() },
    wait(400),
    () => check(!changes && !ghosts && partly() === "", "nothing new to show"),
    // An operation reports how much of a file is left.
    () => { begin(); arquivos.vivo = { caminho: base + "/a1", apagar: true, parte: 0.5 } },
    wait(700),
    () => {
        const x = items().find(x => nameOf(x) === "a1")
        check(Math.abs(x.parte - 0.54) < 0.03, "half erased, " + x.parte)
        arquivos.vivo = null
        begin()
    },
    wait(300),
    () => { const x = items().find(x => nameOf(x) === "a1"); check(x.parte < 0.6, "it waits for the disk, " + x.parte) },
    wait(1000),
    still,
    () => check(!ghosts, "a cancelled file comes back"),
    ...(view !== "pilhas" ? [] : [
        () => { tab.agruparTipos = true; const g = area().gArquivos.find(g => tab.item(g.indices[0]).nome.endsWith(".txt")); area().abrirLeque(g) },
        wait(500),
        still,
        run("touch b7.txt"),
        () => { look(); return came.length === 1 },
        still,
        () => check(partly() === "b7.txt" && area().leque, "written into an open group, " + partly()),
        run("rm b7.txt"),
        () => { look(); return went.length === 1 },
        still,
        () => { check(ghosts === 1, "broken up in an open group"); area().fecharLeque() },
        wait(500),
        still,
        () => { begin(); type("touch b7.txt; mkdir b8") },
        () => { look(); return came.length === 2 },
        () => { look(); const g = items().find(x => x.grupo); check(g && g.parte < 1, "its pile takes note") },
        still,
        run("rm -r b7.txt b8"),
        () => { look(); return went.length === 2 },
        still,
        () => { tab.agruparTipos = false }
    ]),
    () => { arquivos.customize("motion", "subtle") },
    wait(400),
    run("touch b1.txt; rm a2"),
    () => { look(); return came.length === 1 && went.length === 1 },
    still,
    () => { check(low["b1.txt"] < 1 && ghosts === 1, "a short fade"); arquivos.customize("motion", "off") },
    wait(400),
    run("touch b2.txt; rm b1.txt"),
    () => { look(); return came.length === 1 && went.length === 1 },
    wait(200),
    () => check(!ghosts && partly() === "" && !moved && !engine().ativo, "nothing moves with motion off"),
    () => { console.log("LIVE_OK", view, checks); janela.terminalPanel.closeSession(); janela.terminalPanel.closeSession(); Qt.exit(0) }
]
function next() {
    try {
        if (!steps.length) return
        deadline = deadline || Date.now() + 6000
        if (Date.now() > deadline) throw Error(view + ": stalled with " + steps.length + " steps left, " + names(came) + " / " + names(went))
        if (steps[0]() !== false) { steps.shift(); deadline = 0 }
        janela.depois(8, next)
    } catch (error) {
        console.error("LIVE_FAILED", error.message, error.stack)
        Qt.exit(1)
    }
}
next()
