const a = arquivos, w = janela, tab = a.aba, panel = w.detailsPanel
const root = tab.caminho
if (!root.endsWith("/native-fixture")) throw Error("Use tests/native.sh")
const pack = root.slice(0, root.lastIndexOf("/")) + "/Local Pack"
const restored = !!a.requestedIcons
const folder = tab.indiceDe(root + "/folder")
function check(value, message) { if (!value) throw Error(message) }
if (!restored) {
    const prefs = w.browserSettings
    prefs.show()
    check(prefs.packs.includes("TestPack") && !prefs.packs.includes("CursorOnly"), "XDG discovery")
    check(a.activeIcons === "TestPack", "GTK theme fallback")
    prefs.choose(root + "/folder")
    check(!!prefs.message && !a.requestedIcons, "invalid theme rejected")
    prefs.choose(pack)
    check(a.activeIcons === "Local Pack", "local pack applied")
    prefs.fechar()
    a.customize("fileStyle", "native")
    a.customize("folderStyle", "native")
    a.customize("scrollSpeed", 1.75)
    a.customize("thumbnails", "icons")
    const picker = w.iconPicker
    picker.show(tab.item(folder))
    check(picker.folder && picker.options.includes("folder-music"), "folder picker")
    picker.chosen = "folder-music"
    picker.save()
    picker.show(tab.item(tab.indiceDe(root + "/Note.MD")))
    check(!picker.folder && picker.key === "*.md", "normalized extension")
    picker.chosen = "text-x-generic"
    picker.save()
} else {
    check(a.iconOverrides["*.md"] === "text-x-generic", "restored suffix")
    check(a.iconOverrides[root + "/folder"] === "folder-music", "restored folder")
    a.assignIcon("*.md", "")
    a.assignIcon(root + "/folder", "")
    check(!Object.keys(a.iconOverrides).length, "independent reset")
}
check(a.requestedIcons === pack && a.profile.folderStyle === "native", "pack preference")
check(a.profile.scrollSpeed === 1.75 && a.thumbnail("sample") === "", "view preferences")
tab.selecionar(folder, "unico")
w.toggleTerminal()
w.terminalPanel.heightRequested(530)
w.depois(1100, () => {
    const v = panel.viewport
    check(panel.compact && v.clip && v.y + v.height <= panel.footerTop, "short details panel")
    check(panel.preview.visible && panel.preview.height >= 96 && v.contentHeight > v.height, "preview in scroll area")
    check(w.terminalPanel.wheelSpeed === 1.75, "terminal wheel speed")
    if (restored) v.contentY = v.contentHeight - v.height
    console.log(restored ? "NATIVE_RESTORED" : "NATIVE_SAVED")
})
