// Sample the real components over successive event-loop turns. A jump to
// the final value fails even if the final screenshot would look correct.
const w = janela, a = arquivos, sheet = w.settingsDialog, commands = w.commandPalette
const base = a.aba.caminho
if (!base.endsWith("/fyzen-motion-fixture")) throw Error("Use motion.sh")
let assertions = 0
function check(ok, message) {
    if (!ok) throw Error(message)
    assertions++
}
function command(label) {
    w.openCommands()
    commands.query = label
    check(commands.aberto && commands.results.length === 1, "palette lookup " + label)
    commands.run(0)
    check(!commands.aberto, "palette dismissed")
}
let steps = []
function run(fn) { steps.push(fn) }
function sample(label, value, end) {
    let middle = false
    run(() => {
        const v = value()
        check(v >= 0 && v <= 1, label + " bounds")
        middle = middle || (v > 0 && v < 1)
        if (v !== end) return false
        check(middle, "no intermediate frame for " + label)
        return true
    })
}
let deadline = Date.now() + 3500
function next() {
    try {
        if (!steps.length) { console.log("MOTION_SAVED", assertions); Qt.quit(); return }
        check(Date.now() < deadline, "stalled at " + steps[0])
        if (steps[0]() !== false) {
            steps.shift()
            deadline = Date.now() + 3500
        }
        w.depois(18, next)
    } catch (err) {
        console.error("MOTION_FAILED", err, err.stack)
        Qt.exit(1)
    }
}
check(!a.theme.managed && sheet.aberto && sheet.progress === 1, "standalone --settings")
if (sheet.custom) {
    check(a.reduzir && a.profile.motion === "off", "motion persisted")
    check(a.profile.theme === "furarchy-ember" && a.profile.speed === 0.5, "theme and speed persisted")
    check(a.aba.viewName === "grid" && w.terminalPanel.fontSize === 17, "startup view and terminal size")
    check(!w.locaisVisiveis && !w.logVisivel, "sidebars persisted")
    sheet.set("theme", null)
    check(a.profile.theme === "desktop" && a.reduzir, "reset single option")
    sheet.set("reset", null)
    check(!a.reduzir && !sheet.custom && w.locaisVisiveis && w.logVisivel, "restore defaults")
    console.log("MOTION_RESTORED", assertions)
    Qt.quit()
} else {
    sheet.set("speed", 0.5)
    sheet.set("theme", "furarchy-ember")
    sheet.set("reveal", "sweep")
    check(a.paleta.frame.style === "sweep" && a.paleta.frame.speed === 0.5, "custom animation")
    sheet.fechar()
    sample("close modal", () => sheet.progress, 0)
    run(() => command("explorer settings"))
    sample("open modal", () => sheet.progress, 1)
    run(() => { sheet.fechar(); w.replayReveal() })
    sample("window reveal", () => w.revealProgress, 1)
    run(() => command("switch to grid"))
    sample("grid", () => w.painelAtivo.progress, 1)
    run(() => { check(a.aba.viewName === "grid", "grid command"); command("switch to list") })
    sample("list", () => w.painelAtivo.progress, 1)
    run(() => command("split view"))
    sample("split open", () => w.splitProgress, 1)
    run(() => {
        check(a.dividido && a.ladoAtivo === "direito", "right pane active")
        a.painelEsquerdo.selecionar(a.painelEsquerdo.indiceDe(base + "/left.txt"), "unico")
        a.painelDireito.focar(base + "/other", [base + "/other/right.txt"])
        a.painelDireito.visao = "grade"
    })
    run(() => a.painelDireito.qtdSelecionados === 1)
    run(() => {
        a.novaAba(base)
        a.fecharAba(0)
        check(!a.dividido && a.closedTabs.length === 1, "saved split tab")
        command("reopen closed tab")
    })
    run(() => a.dividido && !a.painelEsquerdo.carregando && !a.painelDireito.carregando && w.splitProgress === 1)
    run(() => {
        check(a.aba === a.painelDireito && a.aba.viewName === "grid", "right view and focus")
        check(a.aba.selecionados[0] === base + "/other/right.txt", "right selection restored")
        command("duplicate current tab")
        check(a.abas.length === 3 && a.dividido, "duplicated split tab")
    })
    run(() => !a.painelEsquerdo.carregando && !a.painelDireito.carregando)
    run(() => {
        check(a.aba.selecionados[0] === base + "/other/right.txt", "duplicate preserved right selection")
        w.focusOther()
        check(a.aba.viewName === "list" && a.aba.selecionados[0] === base + "/left.txt", "left view and selection")
        a.alternarDivisao()
    })
    sample("split close", () => w.splitProgress, 0)
    run(() => {
        sheet.set("motion", "subtle")
        check(a.paleta.frame.subtle && !a.reduzir, "subtle motion")
        a.aba.visao = "grade"
        a.aba.visao = "pilhas"
        a.aba.visao = "lista"
    })
    sample("interrupted view changes", () => w.painelAtivo.progress, 1)
    run(() => {
        sheet.set("motion", "off")
        sheet.set("view", "grid")
        sheet.set("terminalFont", 17)
        sheet.set("places", false)
        sheet.set("details", false)
        w.openSettings()
        w.replayReveal()
        a.alternarDivisao()
        check(a.reduzir && sheet.progress === 1 && w.revealProgress === 1, "instant modal and reveal")
        check(w.splitProgress === 1 && w.painelAtivo.progress === 1, "instant panes")
        sheet.fechar()
        a.alternarDivisao()
        check(w.splitProgress === 0 && !sheet.visible, "instant dismissal")
    })
    next()
}
