// Exercise real selections and menu callbacks in the fixture from menus.sh.
const t = arquivos.aba, e = janela.menuCustomizer, m = janela.contextMenu
if (!t.caminho.endsWith("/fyzen-menu-fixture")) throw Error("Run menus.sh in a private home")
const restored = !!(arquivos.prefs.contextMenus || {}).file
const point = Qt.point(janela.width - 1, janela.height - 1)
const row = key => m.itens.find(x => x.key === key)
let assertions = 0
function check(condition, why) {
    if (!condition) throw Error(why)
    assertions++
}
function checkBounds(panel) {
    check(panel.x >= 0 && panel.x + panel.width <= m.width, "horizontal menu bounds")
    check(panel.y >= 0 && panel.y + panel.height <= m.height, "vertical menu bounds")
}
function show(scope) {
    const i = scope === "background" ? -1 : t.indiceDe(t.caminho + (scope === "file" ? "/note.txt" : "/folder"))
    janela.menuItem(i, point)
    check(m.aberto && m.scope === scope && row("customize"), "menu scope " + scope)
    const keys = m.itens.filter(x => !x.sep).map(x => x.key)
    check(new Set(keys).size === keys.length && keys.every(Boolean), "unique keys")
    check(!m.itens[0].sep && !m.itens.some((x,i) => x.sep && m.itens[i+1].sep), "separators")
}
function edit(key) {
    for (let i = 0; i < e.actions.count; i++) {
        if (e.actions.get(i).actionKey === key) { e.select(i); return }
    }
    throw Error("No entry for " + key)
}
function customize() {
    m.navigate(Qt.Key_End)
    m.navigate(Qt.Key_Return)
    check(!m.aberto && e.aberto && e.scope === m.scope, "editor opened with keyboard")
}
function saveDraft() {
    show("file")
    check(row("copy").texto === "Copy", "default copy")
    customize()
    edit("copy")
    e.rename("Collect")
    e.moveBy(-e.selected)
    check(e.current.actionKey === "copy" && e.current.custom === "Collect", "moved selection")
    edit("cut")
    e.toggle(e.selected)
    edit("rename")
    e.rename("Change name")
    edit("delete")
    e.rename("Remove")
    e.switchTo("folder")
    edit("newTab")
    e.rename("Browse in tab")
    e.switchTo("background")
    edit("hidden")
    e.rename("Hidden files")
    edit("refresh")
    e.toggle(e.selected)
    e.apply()
}
function verifyMenus() {
    show("file")
    check(m.itens[0].texto === "Collect" && !row("cut"), "hide, move, rename file actions")
    check(row("delete").perigo && row("delete").original === "Delete permanently", "danger retained")
    check(!row("extractHere") && !row("copyAcross"), "conditional actions")
    check(row("paste").desabilitado, "disabled action")
    m.executar(row("paste"))
    check(m.aberto, "disabled action stayed disabled")
    m.executar(row("copy"))
    check(!m.aberto && arquivos.area.quantidade === 1, "live callback")
    t.selecionar(t.indiceDe(t.caminho + "/other.txt"), "adicionar")
    show("file")
    check(row("rename").texto.includes("2") && !row("terminal"), "multi-selection")
    m.fechar()
    show("folder")
    check(row("newTab").texto === "Browse in tab" && row("cut") && row("copy").texto === "Copy", "folder scope")
    m.fechar()
    t.mostrarOcultos = true
    show("background")
    check(row("hidden").texto === "Hidden files  ✓" && !row("refresh"), "background checkmark")
    check(row("create").sub.length >= 3, "template submenu")
    customize()
    e.resetMenu()
    e.fechar()
    show("background")
    check(!row("refresh"), "cancel reset")
    m.fechar()
}
function verifyServices() {
    const group = { key: "service:Example", texto: "Example", sub: [{ texto: "Test" }] }
    m.abrir([group], point, "file")
    customize()
    edit(group.key)
    e.rename("My tools")
    e.apply()
    m.abrir([group], point, "file")
    check(row(group.key).texto === "My tools" && row(group.key).sub[0].texto === "Test", "service submenu")
    m.abrir([{key:"copy", texto:"Copy"}], point, "file")
    check(!row(group.key), "unavailable service not recreated")
    m.abrir([{key:"copy", texto:"Copy"}], point)
    check(!row("customize") && row("copy").texto === "Copy", "unscoped menus unaffected")
    m.fechar()
}
function restoreMenus() {
    show("file")
    customize()
    for (let i = 0; i < e.actions.count; i++) if (e.actions.get(i).shown) e.toggle(i)
    e.apply()
    show("file")
    check(m.itens.length === 1 && row("customize"), "editor remains reachable")
    customize()
    for (const scope of e.kinds) {
        e.switchTo(scope)
        e.resetMenu()
    }
    e.apply()
    show("file")
    check(m.itens[0].key === "open" && row("cut") && row("copy").texto === "Copy", "restored defaults")
    m.fechar()
}
const longRows = Array.from({length: 60}, (_, i) => ({ texto: "Option " + i }))
const steps = [
    () => {
        if (!restored) saveDraft()
        verifyMenus()
        verifyServices()
        m.abrir([{ texto: "More", sub: longRows }].concat(longRows), point, "folder")
        if (restored) check(arquivos.reduzir && m.mainPanel.progress === 1, "reduced motion")
    },
    () => {
        checkBounds(m.mainPanel)
        check(m.mainPanel.scrollable, "long menu")
        m.navigate(Qt.Key_PageDown)
        check(m.foco > 2, "page navigation")
        m.navigate(Qt.Key_Home)
        m.navigate(Qt.Key_Right)
    },
    () => {
        checkBounds(m.subPanel)
        check(m.subPanel.scrollable && m.focoSub === 0, "long submenu")
        m.navigate(Qt.Key_End)
        check(m.focoSub === longRows.length - 1 && m.subPanel.rowY(m.focoSub) < m.subPanel.height, "submenu scroll")
        m.navigate(Qt.Key_Escape)
        check(!m.sub && m.aberto, "submenu escape")
        m.fechar()
        if (restored) restoreMenus()
        console.log(restored ? "MENUS_RESTORED" : "MENUS_SAVED", assertions)
        janela.close()
    }
]
function next() {
    try {
        steps.shift()()
        if (steps.length) janela.depois(80, next)
    } catch (error) {
        console.error("MENUS_FAILED", assertions, error.message, error.stack)
        janela.close()
    }
}
next()
