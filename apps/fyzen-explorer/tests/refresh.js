// Nothing on screen may start over when the folder is only read again, such as
// after Enter in a shell that saves its history there, or when a drag ends.
const tab = arquivos.aba, base = tab.caminho, view = tab.visao
if (!base.endsWith("/fyzen-refresh-fixture")) throw Error("Run selection.sh in a private home")
const events = Qt.createQmlObject("import QtTest; TestEvent {}", janela.contentItem)
const L = Qt.LeftButton, none = Qt.NoModifier, area = () => janela.visao
let checks = 0, loads = 0, built = false, seen = [], watched = [], terminal, deadline, saved
function check(ok, message) { if (!ok) throw Error(view + ": " + message); checks++ }
function all(item, match, out = []) {
    if (item.visible === false) return out
    if (match(item)) out.push(item)
    for (const child of item.children) all(child, match, out)
    return out
}
const cell = name => all(area(), x => x.caminho === base + "/" + name && x.indice !== undefined)[0]
const piles = () => all(area(), x => x.monta !== undefined)
const files = () => all(area(), x => x.sel !== undefined && x.width > 40)
const log = janela.detailsPanel
// Note every value that would show as a flash, a rebuild or retyped text.
function watch() {
    seen = []
    watched = []
    function on(item, name, bad) {
        const note = () => { if (bad(item[name])) seen.push(name + "=" + item[name]) }
        item[name + "Changed"].connect(note)
        watched.push(() => item[name + "Changed"].disconnect(note))
    }
    for (const p of piles()) {
        on(p, "monta", v => v < 1)
        on(p, "opacity", v => v < 1)
        on(p, "pisca", v => v > 0 && v < 1)
        on(p, "n", () => true)
    }
    for (const f of files()) on(f, "sel", () => true)
    on(janela.visao.parent.parent, "opacity", v => v < 1)
    on(log, "_n", v => v < log.linhas.length)
    before = files()
}
let before = []
function quiet(what) {
    watched.forEach(stop => stop())
    check(!seen.length, what + " restarted " + Array.from(new Set(seen)).slice(0, 6))
    const now = files()
    check(now.length === before.length && now.every(f => before.includes(f)), what + " replaced the files on screen")
}
tab.carregou.connect(() => loads++)
const settled = () => piles().every(p => p.monta === 1 && p.opacity === 1 && (p.pisca === 0 || p.pisca === 1)) && !log.escritaT.running && log._n >= log.linhas.length
const wait = ms => { let end = 0; return () => { end = end || Date.now() + ms; return Date.now() > end } }
const enter = () => { loads = 0; watch(); check(events.keyClick(Qt.Key_Return, none, 1), "enter") }
const enters = what => [enter, () => loads > 0, wait(500), () => quiet(what), enter, () => loads > 0, wait(500), () => quiet(what + " again")]
const steps = [
    wait(700),
    settled,
    () => {
        check(arquivos.movimento === "completo", "animations are on")
        if (view !== "pilhas") return
        // The entrance itself has to stay.
        check(piles().some(p => p.completo && p.modoSub && p.n === 4), "folders show what they hold")
        janela.openTerminal(base)
    },
    () => { if (view !== "pilhas") janela.openTerminal(base) },
    () => { terminal = janela.terminalPanel.terminal; return terminal.running && terminal.activeFocus },
    wait(900),
    settled,
    ...enters("enter"),
    // Drag over some files and let go.
    () => { janela.hideTerminal() },
    wait(500),
    () => {
        // Three in one row, wherever the view puts them.
        const a = cell(view === "racks" ? "two" : "a.txt"), b = cell(view === "racks" ? "b.txt" : "c.txt")
        const at = (i, x, y) => { const p = i.mapToItem(area(), x, y); return Qt.point(p.x, p.y) }
        const from = view === "lista" ? at(a, a.width - 40, a.height / 2) : view === "pilhas" ? at(a, 3, 3) : at(a, -5, -5)
        const to = view === "lista" ? at(b, b.width - 200, b.height / 2) : at(b, b.width * 0.6, b.height * 0.6)
        events.mousePress(area(), from.x, from.y, L, none, 1)
        for (const k of [0.4, 0.8, 1]) events.mouseMove(area(), from.x + (to.x - from.x) * k, from.y + (to.y - from.y) * k, 1, L, none)
        saved = to
    },
    settled,
    wait(400),
    () => {
        check(files().filter(f => f.sel).length === 3, "lit while dragging")
        watch()
        // The panel does describe something new now.
        watched.pop()()
        events.mouseRelease(area(), saved.x, saved.y, L, none, 1)
        check(tab.qtdSelecionados === 3, "selected")
    },
    wait(500),
    () => quiet("release"),
    settled,
    // The same with files selected.
    () => { loads = 0; watch(); tab.recarregar() },
    () => loads > 0,
    wait(500),
    () => { quiet("refresh"); check(files().filter(f => f.sel).length === 3 && tab.qtdSelecionados === 3, "still selected") },
    ...(view !== "pilhas" ? [] : [
        () => { tab.agruparTipos = true },
        wait(400),
        () => area().abrirLeque(area().gArquivos[0]),
        wait(700),
        settled,
        () => { loads = 0; watch(); tab.recarregar() },
        () => loads > 0,
        wait(500),
        () => { quiet("refresh of an open group"); area().fecharLeque(); tab.agruparTipos = false; seen = []; watch() },
        // Opening a folder still builds the stacks up.
        () => {
            area().geracaoChanged.connect(() => {
                for (const c of area().children) if (c.forceLayout) c.forceLayout()
                built = piles().some(p => p.monta < 1)
            })
            tab.irPara(base + "/one")
        },
        () => built
    ]),
    () => { console.log("REFRESH_OK", view, checks); janela.terminalPanel.closeSession(); janela.terminalPanel.closeSession(); Qt.exit(0) }
]
function next() {
    try {
        if (!steps.length) return
        deadline = deadline || Date.now() + 5000
        if (Date.now() > deadline) throw Error(view + ": stalled with " + steps.length + " steps left")
        if (steps[0]() !== false) { steps.shift(); deadline = 0 }
        janela.depois(15, next)
    } catch (error) {
        console.error("SELECTION_FAILED", error.message, error.stack)
        Qt.exit(1)
    }
}
next()
