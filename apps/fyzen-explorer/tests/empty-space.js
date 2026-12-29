// A drag in the empty space below a few files selects none of them, and one
// that goes on up to the files selects only those it reaches.
const tab = arquivos.aba, base = tab.caminho, view = tab.visao
if (!base.endsWith("/fyzen-empty-space-fixture")) throw Error("Run selection.sh in a private home")
const events = Qt.createQmlObject("import QtTest; TestEvent {}", janela.contentItem)
const L = Qt.LeftButton, none = Qt.NoModifier, area = () => janela.visao
let checks = 0
function check(ok, message) { if (!ok) throw Error(view + ": " + message); checks++ }
function find(item, match) {
    if (item.visible === false) return null
    if (match(item)) return item
    for (const child of item.children) { const r = find(child, match); if (r) return r }
    return null
}
const cell = name => find(area(), x => x.caminho === base + "/" + name && x.indice !== undefined)
function drag(points) {
    check(events.mousePress(area(), points[0].x, points[0].y, L, none, 1), "press")
    for (const p of points.slice(1)) events.mouseMove(area(), p.x, p.y, 1, L, none)
    const live = find(area(), x => x.objectName === "selectionBand")
    check(live, "the band shows")
    const end = points[points.length - 1]
    events.mouseRelease(area(), end.x, end.y, L, none, 1)
}
const names = () => tab.selecionados.map(p => p.slice(base.length + 1)).join()
function empty() {
    const w = area().width, h = area().height
    for (const [x0, y0, x1, y1] of [[60, 20, 300, 70], [300, 70, 60, 20], [w - 60, 20, 40, 60], [40, 70, w - 40, 15]]) {
        tab.selecionarTudo()
        // Racks stand at the bottom, so the hall is empty at the top.
        const at = (x, y) => Qt.point(x, view === "racks" ? y : h - y)
        drag([at(x0, y0), at((x0 + x1) / 2, (y0 + y1) / 2), at(x1, y1)])
        check(names() === "", "empty space selected " + names())
    }
    const item = cell("file 3.txt"), p = item.mapToItem(area(), item.width * 0.6, item.height * 0.5)
    const from = Qt.point(p.x + 20, view === "racks" ? 20 : h - 20)
    drag([from, Qt.point(p.x, (from.y + p.y) / 2), Qt.point(p.x, p.y)])
    check(names() === "file 3.txt", "reached only the last file, not " + names())
}
const steps = [() => { janela.locaisVisiveis = janela.logVisivel = false }, () => {}, empty,
    () => { tab.agrupar = true }, () => {}, () => { if (view !== "pilhas") empty() }]
let step = 0
const timer = Qt.createQmlObject("import QtQuick; Timer { interval: 250; repeat: true; running: true }", janela.contentItem)
timer.triggered.connect(() => {
    try {
        steps[step++]()
        if (step === steps.length) { timer.stop(); console.log("EMPTY_SPACE_OK " + view + " " + checks); Qt.exit(0) }
    } catch (e) { timer.stop(); console.log("SELECTION_FAILED " + e); Qt.exit(1) }
})
