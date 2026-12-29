// The Racks view: every rack answers at any distance, slots open what they
// show, and the lights of a file are its own bytes.
const tab = arquivos.aba, base = tab.caminho, v = () => janela.visao
if (!base.endsWith("/fyzen-racks-fixture")) throw Error("Run racks.sh in a private home")
const events = Qt.createQmlObject("import QtTest; TestEvent {}", janela.contentItem)
const L = Qt.LeftButton, R = Qt.RightButton
let checks = 0, spot, tried
function check(ok, message) { if (!ok) throw Error(message); checks++ }
function areas() {
    const l = []
    const walk = item => { for (const c of item.children) if (c.visible) { if (c.indice !== undefined && c.caminho && c.enabled) l.push(c); walk(c) } }
    walk(v())
    return l
}
const rack = name => { const a = areas().find(a => a.caminho === base + "/" + name); return a && a.parent }
// The rack that is on top at a point, as the eye sees it.
function top(x, y) {
    let best = null
    for (const a of areas()) {
        const p = a.mapFromItem(v(), x, y)
        if (p.x >= 0 && p.y >= 0 && p.x < a.width && p.y < a.height && a.containmentMask.contains(Qt.point(p.x, p.y)) && (!best || a.parent.z > best.z)) best = a.parent
    }
    return best
}
function open(t) {
    for (const fy of [0.5, 0.3, 0.7, 0.1, 0.9, 1.1])
        for (const fx of [0, -0.3, 0.3, -0.45, 0.45]) {
            const p = t.mapToItem(v(), fx * v().largo, -t.h * fy)
            if (p.x > 2 && p.y > 2 && p.x < v().width - 16 && p.y < v().height - 2 && top(p.x, p.y) === t) return p
        }
    return null
}
const rest = () => { events.mouseMove(v(), 3, v().height - 3, 1, 0, 0) }
const click = (p, b = L) => events.mouseClick(v(), p.x, p.y, b, 0, 1)
const slot = (t, i) => t.mapToItem(v(), 0, 6 - t.h + (i + 0.5) * (t.h - 12) / t.gavetas)
const wait = ms => { const end = Date.now() + ms; return () => Date.now() >= end }
let until
// Click each rack that can be seen, near and far.
function everyRack(where) {
    return [
        () => { rest(); tried = 0; tab.limparSelecao() },
        () => { until = wait(400) }, () => until(),
        () => {
            const far = new Set()
            for (const a of areas()) {
                const t = a.parent, p = open(t), name = a.caminho
                if (!p || t.d > 9.2) continue
                click(p)
                check(tab.selecionados.join() === name, where + ": " + name + " at distance " + t.d.toFixed(1) + " got " + tab.selecionados)
                far.add(Math.round(t.d)); tried++
                v().cancelarParte()
                v().largar(); rest()
            }
            check(tried > 20 && far.size >= 8 && far.has(0) && far.has(8), where + ": reached " + tried + " racks in rows " + Array.from(far))
        }
    ]
}
const scrollbar = () => v().children.find(i => i.zoomEnabled)
const steps = [
    () => { janela.locaisVisiveis = janela.logVisivel = tab.agrupar = false },
    () => v().rackDe(0) && v().rackDe(0).frente,
    ...everyRack("at the start"),
    // A wheel that turns one and a half rows still stops at a row.
    () => { scrollbar().irPara(1.5 * 130, false); until = wait(700) },
    () => until(),
    () => check(Math.abs(v().viagem - Math.round(v().viagem)) < 0.01 && v().viagem >= 1, "stopped between rows, at " + v().viagem),
    ...everyRack("further along"),
    () => { v().mostrar(0); until = wait(700) }, () => until(),

    // Two quick clicks open the far folder itself, not a slot of it.
    () => { const t = v().rackDe(tab.indiceDe(base + "/d25")); check(t.d >= 3, "it is far, " + t.d); spot = open(t); check(!!spot, "d25 can be seen"); rest() },
    () => { events.mouseDoubleClickSequence(v(), spot.x, spot.y, L, 0, 1) },
    () => tab.caminho === base + "/d25",
    () => tab.irPara(base), () => tab.caminho === base && !!rack("d25") && !!rack("d25").frente,
    () => { until = wait(500) }, () => until(),

    // Point at it, and it comes closer around the pointer.
    () => { spot = open(rack("d25")); events.mouseMove(v(), spot.x, spot.y, 1, 0, 0) },
    () => rack("d25").erguido && rack("d25").puxa === 1 && rack("d25").lupa === rack("d25").ganho,
    () => {
        const t = rack("d25")
        check(t.scale > 0.9, "it is close now, " + t.scale)
        check(top(spot.x, spot.y) === t, "still under the pointer")
        check(t.gavetas === 5 && t.item(0).nome === "inner a" && t.item(4).nome === "text.txt", "its slots")
        spot = slot(t, 1); events.mouseMove(v(), spot.x, spot.y, 1, 0, 0)
        check(t.gaveta === 1, "slot " + t.gaveta)
        click(spot)
    },
    () => tab.caminho === base + "/d25/inner b",
    () => tab.irPara(base), () => tab.caminho === base && !!rack("d25") && !!rack("d25").frente,
    () => { until = wait(500) }, () => until(),

    // Double click on a slot means the rack.
    () => { spot = open(rack("d25")); events.mouseMove(v(), spot.x, spot.y, 1, 0, 0) },
    () => rack("d25").erguido && rack("d25").lupa === rack("d25").ganho,
    () => { spot = slot(rack("d25"), 1); events.mouseMove(v(), spot.x, spot.y, 1, 0, 0); events.mouseDoubleClickSequence(v(), spot.x, spot.y, L, 0, 1) },
    () => tab.caminho === base + "/d25",
    () => { until = wait(500) }, () => until(),
    () => check(tab.caminho === base + "/d25", "nothing else opened: " + tab.caminho),
    () => tab.irPara(base), () => tab.caminho === base && !!rack("d02") && !!rack("d02").frente,

    // Keyboard: Tab goes through the slots, Space previews, Enter opens.
    () => { rest(); tab.selecionar(tab.indiceDe(base + "/d02"), "unico"); janela.focarArea(); events.keyClick(Qt.Key_Tab, 0, 1); events.keyClick(Qt.Key_Backtab, Qt.ShiftModifier, 1) },
    () => v().proximo_ === rack("d02"),
    () => { check(v().subFoco === 4 && v().parteAtual().nome === "text.txt", "last slot, " + v().subFoco); events.keyClick(Qt.Key_Down, 0, 1); check(v().subFoco === 0, "around"); events.keyClick(Qt.Key_Up, 0, 1); events.keyClick(Qt.Key_Space, 0, 1) },
    () => janela.previewPath === base + "/d02/text.txt",
    () => { events.keyClick(Qt.Key_Escape, 0, 1); until = wait(600) }, () => until() && !janela.modalAberto,
    () => { janela.focarArea(); v().subFoco = 0; events.keyClick(Qt.Key_Escape, 0, 1); check(v().subFoco === -1, "escape leaves the slots"); v().subFoco = 0; events.keyClick(Qt.Key_Return, 0, 1) },
    () => tab.caminho === base + "/d02/inner a",
    () => tab.irPara(base), () => tab.caminho === base && !!rack("d03") && !!rack("d03").frente,
    () => { until = wait(500) }, () => until(),

    // The menu of a slot is about that file.
    () => { spot = open(rack("d03")); events.mouseMove(v(), spot.x, spot.y, 1, 0, 0) },
    () => rack("d03").erguido && rack("d03").lupa === rack("d03").ganho,
    () => {
        spot = slot(rack("d03"), 4); events.mouseMove(v(), spot.x, spot.y, 1, 0, 0); click(spot, R)
        const show = janela.contextMenu.itens.find(i => i.texto === "Show in its folder")
        check(!!show, "menu of a slot")
        janela.contextMenu.executar(show)
    },
    () => tab.caminho === base + "/d03" && tab.selecionados.join() === base + "/d03/text.txt",
    () => { tab.irPara(base + "/bytes") }, () => tab.caminho === base + "/bytes" && tab.modelo.rowCount() === 1 && !!v().rackDe(0) && !!v().rackDe(0).frente,

    () => { until = wait(500) }, () => until(),
    // The lights of a file: the pointer reads what is really there.
    () => { const t = v().rackDe(0), p = t.mapToItem(v(), 7 - v().largo / 2 + 2, 6 - t.h + 2); events.mouseMove(v(), p.x, p.y, 1, 0, 0) },
    () => !!v().rackDe(0).celula,
    () => {
        const t = v().rackDe(0), c = t.celula
        check(c.c === 0 && c.l === 0, "first cell")
        check(t.frente.linhas[0][0] === 0 && t.frente.linhas[0][1].startsWith("52414B53"), "it says RAKS")
        check(t.frente.niveis.length === t.lidas && t.lidas === 32, "rows " + t.lidas)
    },
    () => { console.log("RACKS_OK", checks); Qt.exit(0) }
]
const all = steps.length
let deadline = Date.now() + 5000
function next() {
    try {
        if (!steps.length) return
        if (Date.now() > deadline) throw Error("stalled at step " + (all - steps.length) + ", " + tab.caminho + ", slot " + v().subFoco)
        if (!tab.carregando && steps[0]() !== false) { steps.shift(); deadline = Date.now() + 5000 }
        janela.depois(30, next)
    } catch (error) {
        console.error("RACKS_FAILED", error.message, error.stack)
        Qt.exit(1)
    }
}
next()
