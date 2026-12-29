// Script passed to the real window by stress.sh. Yield to the Qt event loop
// after each operation to allow view recycling and pending jobs to settle.
const t = arquivos.aba
const total = 5144
const path = t.caminho
const chosen = path + "/item05000.txt"
let started = Date.now()
let incremental = false
function check(condition, name) {
    if (!condition) throw Error(name + " (" + t.contagem + ")")
}
function time(label, action) {
    const start = Date.now()
    action()
    console.log(label, Date.now() - start, "ms")
}
const steps = [
    () => {
        check(t.modelo.count === total && path.endsWith("/fyzen-explorer-stress"), "initial scan")
        time("10 selections", () => { for (let i=0; i<10; ++i) t.selecionar(i,"unico") })
        time("select all", () => t.selecionarTudo())
        check(t.qtdSelecionados === total, "select all")
    },
    () => {
        t.selecionar(t.indiceDe(chosen),"unico")
        time("sort by type", () => { t.ordem = "tipo" })
        check(t.item(t.atual).caminho === chosen && t.item(t.atual).selecionado, "selection after sort")
    },
    () => time("list to grid", () => { t.visao = "grade" }),
    () => {
        check(janela.visao && t.visao === "grade", "grid")
        janela.visao.mostrar(t.atual)
        time("filter", () => { t.filtro = "item050" })
        check(t.modelo.count === 100 && t.selecionados[0] === chosen, "filter")
    },
    () => time("clear filter", () => { t.filtro = "" }),
    () => time("group grid", () => { t.agrupar = true }),
    () => {
        check(janela.visao.agrupada && janela.visao.ordemAgr.length === total, "grouped grid")
        janela.visao.mostrar(total-1)
    },
    () => {
        check(janela.visao.retDe(total-1).y > janela.height, "last grouped item")
        time("ungroup grid", () => { t.agrupar = false })
    },
    () => time("grid to stacks", () => { t.visao = "pilhas" }),
    () => {
        check(janela.visao.entradas.length === total, "stack count")
        t.agruparTipos = true
        check(janela.visao.entradas.length < 40, "grouped stacks")
        t.agruparTipos = false
    },
    () => time("stacks to racks", () => { t.visao = "racks" }),
    () => {
        check(janela.visao.total === total, "racks")
        time("fly to the last rack", () => janela.visao.mostrar(total - 1))
        check(janela.visao.retDe(total - 1).y > 0, "last rack")
    },
    () => time("racks to list", () => { t.visao = "lista" }),
    () => {
        t.modelo.rowsInserted.connect(() => {
            if (t.buscando && t.modelo.count > 0 && t.modelo.count < 5000) incremental = true
        })
        started = Date.now()
        t.buscar("item", {})
    },
    () => {
        console.log("search including polling", Date.now()-started, "ms")
        check(t.modelo.count === 5000 && incremental, "incremental search and result limit")
        t.buscar("item", {})
        t.pararBusca()
        t.sairBusca()
        t.irPara("folder01")
        t.voltar()
        started = Date.now()
    },
    () => {
        console.log("rescan including polling", Date.now()-started, "ms")
        check(t.caminho === path && !t.modoBusca && t.modelo.count === total, "cancel and rapid navigation")
        check(t.indiceDe(chosen) >= 0, "last batch visible")
    }
]
// Switch while Qt is still creating delegates just outside the viewport.
// A destroyed creation context is a failure, even if the next view renders.
let switches = 0
const switchCount = 24
function rotateViews() {
    try {
        if (switches === 0) t.selecionar(t.indiceDe(chosen), "unico")
        if (switches < switchCount) {
            t.visao = ["pilhas", "grade", "racks", "lista"][switches++ % 4]
            check(janela.visao && janela.visao.aba === t, "replaced view")
            check(t.selecionados[0] === chosen, "selection during view change")
            janela.depois(22, rotateViews)
            return
        }
        console.log("STRESS_OK", total, "rows,", switches, "rapid view changes")
    } catch (error) { console.error("STRESS_FAILED", error) }
    janela.close()
}
function advance() {
    try {
        if (!t.carregando && !t.buscando) steps.shift()()
        if (steps.length) { janela.depois(65, advance); return }
        rotateViews()
        return
    } catch (error) { console.error("STRESS_FAILED", error) }
    janela.close()
}
advance()
