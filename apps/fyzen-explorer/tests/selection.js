// Every view: drag over items, extend with Ctrl, scroll at the edge, rename
// in place, and leave the window through its close button.
const tab = arquivos.aba, base = tab.caminho, view = tab.visao
if (!base.endsWith("/fyzen-selection-fixture")) throw Error("Run selection.sh in a private home")
const events = Qt.createQmlObject("import QtTest; TestEvent {}", janela.contentItem)
const L = Qt.LeftButton, none = Qt.NoModifier
let checks = 0
function check(ok, message) { if (!ok) throw Error(view + ": " + message); checks++ }
function find(item, match) {
    if (item.visible === false) return null
    if (match(item)) return item
    for (const child of item.children) {
        const result = find(child, match)
        if (result) return result
    }
    return null
}
const field = () => find(janela.contentItem, x => x.objectName === "renameField")
const area = () => janela.visao
// The mouse area of a file, wherever the view has put it.
const cell = name => find(area(), x => x.caminho === base + "/" + name && x.indice !== undefined)
function press(p, mods = none) { check(events.mousePress(area(), p.x, p.y, L, mods, 1), "press") }
function move(p, mods = none) { events.mouseMove(area(), p.x, p.y, 1, L, mods) }
function release(p, mods = none) { events.mouseRelease(area(), p.x, p.y, L, mods, 1) }
function at(item, x, y) { const p = item.mapToItem(area(), x, y); return Qt.point(p.x, p.y) }
function key(code, mods = none) { check(events.keyClick(code, mods, 1), "key " + code) }
function type(text) { for (const c of text) events.keyClickChar(c, none, 1) }
const names = () => tab.selecionados.map(p => p.slice(base.length + 1))
// A spot beside a file that is not the file itself, and one across from it.
const beside = item => view === "lista" ? at(item, item.width - 40, item.height / 2)
    : view === "pilhas" ? at(item, 3, 3) : at(item, -5, -5)
const across = item => view === "lista" ? at(item, item.width - 160, item.height / 2) : at(item, item.width * 0.7, item.height * 0.7)

let edge, released, before, batch
const steps = [
    () => { janela.locaisVisiveis = janela.logVisivel = tab.agrupar = false },
    () => {},
    () => {
        check(names().length === 0 && !field(), "fresh start")
        const from = beside(cell("file 01.txt")), to = across(cell("file 03.txt"))
        press(from)
        move(Qt.point((from.x + to.x) / 2, (from.y + to.y) / 2))
        move(to)
        check(names().length === 0, "select on release")
        // The band is drawn after the files, so it stays on top of them.
        const band = find(area(), x => x.objectName === "selectionBand")
        check(band && band.width > 50, "the band shows")
        const lens = band.parent.parent, layers = Array.from(lens.parent.children)
        check(lens.z >= lens.alvo.z && layers.indexOf(lens) > layers.indexOf(lens.alvo), "the band is over the files")
        release(to)
        check(names().join() === "file 01.txt,file 02.txt,file 03.txt", "dragged over " + names())
        check(janela.arrastando === 0, "no file drag")
    },
    () => {
        // Two that stand side by side in every view.
        const [a, b] = view === "racks" ? ["file 04.txt", "file 05.txt"] : ["file 05.txt", "file 06.txt"]
        const from = beside(cell(a)), to = across(cell(b)), ctrl = Qt.ControlModifier
        press(from, ctrl); move(to, ctrl); move(to, ctrl); release(to, ctrl)
        check(names().length === 5 && names().includes(view === "racks" ? "file 04.txt" : "file 06.txt"), "ctrl adds " + names())
    },
    () => {
        const p = beside(cell("file 05.txt"))
        press(p); move(Qt.point(p.x + 2, p.y)); release(p)
        check(names().length === (view === "grade" || view === "racks" ? 0 : 1), "a click is not a drag " + names())
        // Hold the pointer past the bottom so that the view scrolls.
        const from = beside(cell(view === "racks" ? "file 02.txt" : "file 04.txt"))
        edge = Qt.point(area().width - 60, area().height + 40)
        press(from); move(Qt.point(from.x + 20, from.y + 20)); move(edge)
    },
    () => { const last = cell("file 60.txt"); return !!last && (view !== "racks" || area().viagem > area().ultima - 1.01) && at(last, 0, last.height).y <= area().height + 1 },
    () => {
        release(edge)
        check(names().length >= 20 && names().includes("file 60.txt"), "scrolled to " + names().length)
        tab.limparSelecao()
        tab.selecionar(tab.indiceDe(base + "/file 01.txt"), "unico")
        area().mostrar(tab.atual)
    },
    () => key(Qt.Key_F2),
    () => {
        const f = field(), item = cell("file 01.txt")
        check(f && f.activeFocus && f.selectedText === "file 01", "field and basename")
        const p = f.mapToItem(item, f.width / 2, f.height / 2)
        check(p.x > 0 && p.x < item.width && p.y > 0 && p.y < item.height, "the field covers the name")
        type("first")
        check(janela.rascunho === "first.txt", "typed " + janela.rascunho)
        // Another program changes the folder in the middle of it.
        tab.recarregar()
    },
    () => !tab.carregando,
    () => {
        check(field() && field().text === "first.txt" && field().activeFocus, "text survives a refresh")
        key(Qt.Key_Return)
        check(!janela.renomeando, "accepted")
    },
    () => tab.indiceDe(base + "/first.txt") >= 0,
    () => { check(names().join() === "first.txt", "renamed file stays selected"); area().mostrar(tab.atual) },
    () => { tab.selecionar(tab.indiceDe(base + "/file 02.txt"), "unico"); area().mostrar(tab.atual); key(Qt.Key_F2) },
    () => {
        type("second")
        const p = at(cell("file 04.txt"), view === "lista" ? 40 : cell("file 04.txt").width / 2, view === "lista" ? 8 : 40)
        // The new name sorts the folder again while the button is still down.
        press(p); released = p
        check(!janela.renomeando && !field(), "clicking elsewhere closes it")
    },
    () => tab.indiceDe(base + "/second.txt") >= 0,
    () => release(released),
    () => { check(names().join() === "file 04.txt", "the clicked file is selected, not " + names()); key(Qt.Key_F2) },
    () => { type("discarded"); key(Qt.Key_Escape); check(!field() && tab.indiceDe(base + "/file 04.txt") >= 0, "escape") },
    () => janela.novaPasta(),
    () => !!field(),
    () => { check(field().selectedText === field().text, "a new folder is named in place"); type("made here"); key(Qt.Key_Return) },
    () => tab.indiceDe(base + "/made here") >= 0,
    () => {
        if (view !== "pilhas") return
        tab.agruparTipos = true
        tab.selecionar(tab.indiceDe(base + "/file 07.txt"), "unico")
        janela.renomear()
    },
    () => {
        if (view !== "pilhas") return
        check(area().leque && field() && field().activeFocus, "name a file inside a group")
        key(Qt.Key_Escape)
        const from = at(cell("file 08.txt"), 3, 3), to = across(cell("file 09.txt"))
        press(from); move(to); move(to); release(to)
        check(names().join() === "file 08.txt,file 09.txt", "drag inside a group " + names())
        area().fecharLeque()
        tab.agruparTipos = false
    },
    () => {
        const i = tab.indiceDe(base + "/folder")
        janela.menuItem(i, Qt.point(200, 200))
        const menu = janela.contextMenu, row = key => menu.itens.find(r => r.key === key)
        const outside = row("terminal"), inside = row("builtinTerminal"), keys = arquivos.atalhos
        check(outside.texto === "Open terminal here" && outside.atalho === keys.externalTerminal, "external entry")
        check(inside.texto === "Open built-in terminal" && inside.atalho === keys.terminal, "built-in entry")
        menu.executar(outside)
        check(!janela.terminalOpen, "opened outside")
        janela.menuItem(i, Qt.point(200, 200))
        menu.executar(inside)
    },
    () => janela.terminalOpen && janela.terminalPanel.terminal.running && janela.terminalPanel.terminal.directory === base + "/folder",
    () => { janela.terminalPanel.closeSession(); janela.terminalPanel.closeSession(); check(!janela.terminalOpen, "ended") },
    // Escape leaves the batch dialog from every mode, even without a field.
    ...[].concat(...["padrao", "substituir", "caixa", "acrescentar"].map(mode => [
        () => { tab.selecionarIndices([2, 3, 4], false); before = names(); area().forceActiveFocus(); janela.renomear() },
        () => {
            batch = find(janela.contentItem, x => x.modo !== undefined && x.mudam !== undefined)
            check(batch && batch.aberto, "batch dialog")
            const chip = find(batch, x => x.modelData === mode && x.clicado !== undefined)
            events.mouseClick(chip, 5, 5, L, none, 1)
            check(batch.modo === mode, "mode " + mode)
        },
        () => {
            if (mode !== "caixa") type("zz")
            key(Qt.Key_Escape)
            check(!batch.aberto, "escape leaves " + mode)
        },
        () => !batch.visible,
        () => check(names().join() === before.join() && before.every(n => tab.indiceDe(base + "/" + n) >= 0), "nothing renamed")
    ])),
    () => janela.depois(300, () => {
        const close = find(janela.contentItem, x => x.objectName === "closeWindow")
        const corner = close.mapToItem(null, close.width, 0)
        check(corner.x === janela.width && corner.y === 0, "in the corner")
        console.log("SELECTION_OK", view, checks)
        events.mouseClick(close, close.width - 2, 2, L, none, 1)
    })
]
let deadline = Date.now() + 4000
function next() {
    try {
        if (!steps.length) return
        if (Date.now() > deadline) throw Error(view + ": stalled with " + steps.length + " steps left")
        if (!tab.carregando && steps[0]() !== false) { steps.shift(); deadline = Date.now() + 4000 }
        janela.depois(50, next)
    } catch (error) {
        console.error("SELECTION_FAILED", error.message, error.stack)
        Qt.exit(1)
    }
}
next()
