// Drive the embedded archive controls through real item/context menu selections.
const tab = arquivos.aba, menu = janela.contextMenu, dialog = janela.archiveDialog
const root = tab.caminho
if (!root.endsWith("/fyzen-archive-fixture")) throw Error("Use archive.sh in an isolated home")
function check(value, reason) { if (!value) throw Error(reason) }
function guarded(fn) {
    try { fn() } catch (e) { console.error("ARCHIVE_FAILED", String(e), e.stack); Qt.exit(1) }
}
function waitFor(ok, done, remaining = 150) {
    if (ok()) { done(); return }
    check(remaining > 0, "timeout in " + done.name)
    janela.depois(40, () => guarded(() => waitFor(ok, done, remaining - 1)))
}
function item(name, key, index) {
    const i = tab.indiceDe(root + "/" + name)
    check(i >= 0, name + " absent")
    tab.selecionar(i, "unico")
    janela.menuItem(i, Qt.point(90, 110))
    const row = menu.itens.find(r => r.key === key)
    check(row && !row.desabilitado, "missing " + key)
    menu.executar(row)
    if (index !== undefined) {
        check(menu.sub && menu.sub.itens[index], key + " submenu")
        menu.executar(menu.sub.itens[index])
    }
}
function settled(name, next) {
    waitFor(() => !arquivos.ocupado && tab.indiceDe(root + "/" + name) >= 0, next)
}
function createArchive() {
    item("sample.txt", "compress", 1)
    check(dialog.aberto && dialog.creating && dialog.format === "zip", "zip default")
    dialog.outputName = "../escape"
    check(!dialog.valid, "invalid name")
    dialog.outputName = "Bundle"
    dialog.format = "tarxz"
    dialog.level = "fast"
    check(dialog.output === root + "/Bundle.tar.xz", "format extension")
    dialog.apply()
    settled("Bundle.tar.xz", preview)
}
function preview() {
    item("sample.txt.zip", "preview")
    check(dialog.aberto && dialog.viewing, "preview dialog")
    waitFor(() => !dialog.previewJob, inspect)
}
function inspect() {
    check(dialog.safe && dialog.entries.length === 1, "listed members " + dialog.problem)
    check(dialog.entries[0].path === "sample.txt", "member path")
    dialog.query = "ZZZZ"
    check(dialog.matches.length === 0, "filter")
    dialog.query = "SaMPle"
    check(dialog.matches.length === 1, "case-insensitive filter")
    dialog.fechar()
    item("sample.txt.zip", "extractHere")
    settled("sample (2).txt", named)
}
function named() {
    item("Bundle.tar.xz", "extractNamed")
    settled("Bundle", chosen)
}
function chosen() {
    item("sample.txt.zip", "extractTo")
    check(dialog.aberto && dialog.mode === "extract", "destination dialog")
    arquivos.pastaEscolhida("archiveDirectory", root + "/chosen")
    dialog.named = false
    check(dialog.output === root + "/chosen", "picked directory")
    dialog.apply()
    waitFor(() => !arquivos.ocupado, finish)
}
function finish() {
    check(arquivos.operacoes.every(row => row.estado === "ok"), "operation failed")
    const i = tab.indiceDe(root + "/Bundle.tar.xz")
    janela.ativar(i)
    check(dialog.aberto && dialog.viewing, "double-click archive")
    waitFor(() => !dialog.previewJob, () => {
        check(dialog.safe && dialog.entries.length === 1, "tar.xz contents")
        dialog.fechar()
        console.log("ARCHIVE_PASSED")
        Qt.exit(0)
    })
}
guarded(() => {
    item("sample.txt", "compress", 0)
    settled("sample.txt.zip", createArchive)
})
