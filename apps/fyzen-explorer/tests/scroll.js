// Drive all file views on the fixture created by scroll.py. Measure wall time
// separately from correctness so slower software renderers get the same test.
const tab = arquivos.aba
const cases = ["lista", "grade", "grouped", "racks", "pilhas"]
let mode, scroll, started, updates, target
function check(condition, message) {
    if (!condition) throw Error(message)
}
function later(ms, action) {
    janela.depois(ms, () => {
        try { action() } catch (error) {
            console.error("SCROLL_FAILED", mode, error.message, error.stack)
            janela.close()
        }
    })
}
function next() {
    if (!cases.length) {
        console.log("SCROLL_VIEWS_OK")
        janela.close()
        return
    }
    mode = cases.shift()
    tab.visao = mode === "grouped" ? "grade" : mode
    tab.agrupar = mode === "grouped"
    if (mode === "pilhas") tab.agruparTipos = false
    later(230, start)
}
function sample() { ++updates }
function start() {
    scroll = janela.visao.children.find(item => item.zoomEnabled && item.visible)
    check(!!scroll, "Missing scroll controller")
    const view = scroll.alvo
    check(view.contentHeight > view.height * 3, "Fixture too small")
    updates = 0
    view.contentYChanged.connect(sample)
    const before = view.contentY
    target = before + 8 * scroll.passo
    started = Date.now()
    for (let i = 0; i < 8; ++i) scroll.mover(scroll.passo)
    check(view.contentY > before, "Immediate response")
    later(15, verify)
}
function checkGroup() {
    let total = 0
    for (const group of scroll.alvo.contentItem.children) {
        if (!group.inRange) continue
        const tiles = group.children.filter(c => c.offset !== undefined && c.idx !== undefined)
        const indices = new Set(tiles.map(tile => tile.idx))
        check(indices.size === group.capacity, "Unexpected number of recycled tiles")
        for (let i = 0; i < group.capacity; ++i)
            check(indices.has(group.modelData.indices[group.first + i]), "Missing grouped tile")
        total += tiles.length
    }
    check(total > 0, "Blank grouped viewport")
}
function verify() {
    const elapsed = Date.now() - started
    check(elapsed < 3000, "Scroll never settled")
    if (scroll.scrolling) { later(15, verify); return }
    const view = scroll.alvo
    view.contentYChanged.disconnect(sample)
    console.log(mode, 8 * scroll.passo, "px in", elapsed, "ms over", updates, "updates")
    check(Math.abs(view.contentY - target) < 1, "Wrong distance")
    if (mode === "grouped") {
        checkGroup()
        janela.visao.mostrar(tab.modelo.count - 1)
        checkGroup()
        scroll.irPara(scroll.fim / 2, false)
        checkGroup()
    }
    scroll.mover(scroll.passo)
    if (mode === "pilhas") janela.visao.rolarAte(0)
    else janela.visao.mostrar(0)
    check(!scroll.scrolling, "Pending wheel motion overrode keyboard navigation")
    later(40, next)
}
check(tab.caminho.endsWith("/fyzen-scroll-fixture"), "Run with scroll.py")
next()
