// Exercise the packaged toolbar with real Qt mouse and keyboard events.
const tab = arquivos.aba, base = tab.caminho, menu = janela.contextMenu
if (!base.endsWith("/fyzen-menu-fixture")) throw Error("Run menus.sh in a private home")
const events = Qt.createQmlObject("import QtTest; TestEvent {}", janela.contentItem)
function check(ok, message) { if (!ok) throw Error(message) }
function find(item, match) {
    if (match(item)) return item
    for (const child of item.children) {
        const result = find(child, match)
        if (result) return result
    }
}
const named = name => find(janela.contentItem, item => item.objectName === name)
const location = named("locationBar"), search = named("searchField"), toggle = named("toggleSearch")
const view = named("viewMenu"), group = named("groupTypes"), more = named("moreMenu")
function click(item, x = item.width / 2, y = item.height / 2) {
    check(item.visible && events.mouseClick(item, x, y, Qt.LeftButton, Qt.NoModifier, 5), "click " + item.objectName)
}
function key(code, modifiers = Qt.NoModifier) {
    check(events.keyClick(code, modifiers, 5), "key " + code)
}
function choose(label) {
    const index = menu.itens.findIndex(row => row.texto && row.texto.startsWith(label))
    check(menu.aberto && index >= 0, "missing " + label)
    click(menu.mainPanel, 48, menu.mainPanel.rowY(index) + 12)
    check(!menu.aberto, "menu stayed open after " + label)
}
const steps = [
    () => {
        check(!search.visible && group.visible, "initial controls")
        click(group)
        check(tab.agruparTipos && group.ativo, "type grouping")
        key(Qt.Key_G, Qt.ControlModifier)
        check(!group.ativo, "type grouping shortcut")
        tab.irPara("folder/Projects/Long folder names/Assets/Environment/Materials/Textures/Coatings")
    },
    () => {
        check(tab.titulo === "Coatings" && !named("parentFolders").visible, "wide path")
        janela.width = 900
    },
    () => {
        check(location.width > 600 && !search.visible, "collapsed at minimum width")
        click(toggle)
        check(search.activeFocus, "search click")
    },
    () => {
        check(search.width > 120 && location.width > 380, "expanded layout")
        const last = find(location, x => x.ultimo)
        const p = last.mapToItem(location, 0, 0)
        check(p.x >= 0 && p.x + last.width <= location.width, "current folder clipped")
        click(last)
        check(janela.activeFocusItem.selectedText === tab.caminho, "click to edit path")
        key(Qt.Key_Escape)
        click(named("parentFolders"))
    },
    () => choose("fyzen-menu-fixture"),
    () => {
        check(tab.caminho === base, "parent navigation")
        click(location, location.width - 16)
        check(janela.activeFocusItem.selectedText === base, "empty path area")
        key(Qt.Key_F, Qt.ControlModifier)
        check(search.activeFocus, "search shortcut")
    },
    () => {
        click(named("searchFilters"))
        check(location.parent.filtrosAbertos, "open filters")
        click(named("searchFilters"))
        key(Qt.Key_N)
        key(Qt.Key_O)
        check(tab.filtro === "no", "live filtering")
        key(Qt.Key_Return)
        check(tab.modoBusca && tab.textoBusca === "no" && search.text === "no", "recursive search")
    },
    () => {
        key(Qt.Key_Escape)
        check(!tab.modoBusca && !search.visible && !search.text, "escape from results")
        key(Qt.Key_I, Qt.ControlModifier)
        key(Qt.Key_T)
        key(Qt.Key_Return)
        check(!tab.modoBusca && tab.filtro === "t" && search.visible, "folder filter")
        arquivos.novaAba(base + "/folder")
    },
    () => {
        check(!search.visible, "filter leaked to new tab")
        arquivos.abaAtual = 0
        check(search.visible && search.text === "t", "restore tab filter")
        click(toggle)
        check(!search.visible && !tab.filtro, "close filter")
        click(view)
    },
    () => {
        check(menu.itens[0].texto.includes("✓") && menu.itens[1].atalho === arquivos.atalhos.visaoLista, "view state")
        choose("LIST")
        check(tab.visao === "lista" && !group.visible, "list view")
    },
    () => {
        click(view)
        key(Qt.Key_End)
        key(Qt.Key_Up)
        key(Qt.Key_Return)
        check(tab.visao === "grade" && view.icon === "grade", "keyboard view selection")
        click(more)
    },
    () => { choose("Show in groups"); check(tab.agrupar, "regular grouping"); click(more) },
    () => { choose("Split view"); check(janela.dividido, "split view"); click(more) },
    () => { choose("Places panel"); check(!janela.locaisVisiveis, "places"); click(more) },
    () => { choose("Details panel"); check(janela.logVisivel, "details") }
]
function next() {
    try {
        if (!steps.length) { console.log("NAVIGATION_OK"); janela.close(); return }
        if (!tab.carregando && !tab.buscando) steps.shift()()
        janela.depois(60, next)
    } catch (error) {
        console.error("NAVIGATION_FAILED", error.message, error.stack)
        janela.close()
    }
}
next()
