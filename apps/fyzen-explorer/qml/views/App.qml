import QtQuick
import "../components"

// Context object shared by the original FYZEN EXPLORER views. Disk access and
// mutation belong to Rust. Tab lifetimes and view signals belong to Qt.
Item {
    id: app
    signal notificar(string nivel, string texto)
    signal propriedadesProntas(string caminho, var mapa)
    signal propriedadesVariasProntas(var mapa)
    signal operacaoTerminou(int id, string estado, string texto, var criados)
    signal itemCriado(string caminho)
    signal pedirPropriedades(string caminho)
    signal pedirPasta(string inicial)
    signal pastaEscolhida(string proposito, string caminho)
    signal confirmacaoNecessaria(string acao, var mapa)
    // Something needs rights this user does not have: metodo, args, aba.
    signal acessoNegado(var pedido)
    signal abasMudou()
    signal operacoesMudou()

    property bool initialized: false
    property var prefs: Native.call("preferences", [])
    property var theme: Native.call("theme", [opcoes.classic])
    readonly property var paleta: theme.paleta
    readonly property var profile: theme.profile || ({})
    function customize(key, value) {
        if (!opcoes.classic) applyTheme(Native.call("customize", [key, value]))
    }
    property int iconRevision: 0
    property string activeIcons: ""
    readonly property string requestedIcons: profile.iconTheme || ""
    readonly property var iconOverrides: theme.icons || ({})
    function refreshIcons() {
        if (opcoes.classic) return
        activeIcons = Native.useIcons(requestedIcons) || Native.useIcons("")
        iconRevision++
    }
    onRequestedIconsChanged: if (initialized) refreshIcons()
    function iconKey(path, folder) {
        if (!path || !path.startsWith("/")) return ""
        if (folder) return path
        const dot = path.lastIndexOf(".")
        return dot > path.lastIndexOf("/") + 1 && dot < path.length - 1
            ? "*" + path.slice(dot).toLowerCase() : ""
    }
    function assignIcon(key, icon) {
        if (!opcoes.classic && key) applyTheme(Native.call("assignIcon", [key, icon]))
    }
    function thumbnail(source) {
        if (!source || profile.thumbnails === "icons") return ""
        if (profile.thumbnails !== "holo") return source
        return source + (source.includes("?") ? "&" : "?") + "tom=mono&palette=" + paleta.destaque.slice(1) + paleta.fundo.slice(1)
    }
    function applyTheme(next) {
        if (!next || JSON.stringify(next) === JSON.stringify(theme)) return
        const oldView = profile.view
        for (const p of theme.watch) Native.unwatch(p)
        theme = next
        for (const p of theme.watch) Native.watch(p)
        // Leave independent tabs and saved folder-specific views alone.
        if (aba && oldView !== profile.view && profile.view in aba.views && !visaoDaPasta(aba.caminho))
            aba.visao = aba.views[profile.view]
    }
    readonly property string movimento: theme.movimento
    readonly property bool reduzir: movimento !== "completo"
    // Resolve the theme before Main creates any controls with color animations.
    Binding { target: Tema; property: "paletaSistema"; value: app.paleta }
    Binding { target: Tema; property: "reduzir"; value: app.reduzir }
    readonly property var textos: Native.call("catalog", [])
    property int zoom: Math.max(50, Math.min(300, prefs.zoom || 100))
    property bool lembrarVisaoPorPasta: !!prefs.rememberPerFolder
    // The first column identifies the action in the imported views. The
    // public shortcut names are also the keys in preferences.json.
    readonly property var bindings: Native.call("shortcuts", [])
    function shortcuts() {
        const result = {}, overrides = prefs.shortcuts || {}
        for (const name of Object.keys(bindings)) {
            const [action, fallback] = bindings[name]
            result[action] = typeof overrides[name] === "string" ? overrides[name] : fallback
        }
        return result
    }
    property var atalhos: shortcuts()
    readonly property var compactadores: Native.call("compactadores", [])
    readonly property var modelos: Native.call("modelos", [])
    readonly property var gruposDisponiveis: Native.call("groups", [])
    readonly property var terminal: Native.call("terminal", [])
    property var tagsConhecidas: Native.call("tagsConhecidas", [prefs.tags || []])
    readonly property var area: Native.clipboard
    function save() { Native.call("save", [prefs]) }
    function lembrarPrefs(changes) {
        prefs.tab = Object.assign({}, prefs.tab || {}, changes)
        save()
    }
    function visaoDaPasta(path) { return lembrarVisaoPorPasta && prefs.folders ? prefs.folders[path] : null }
    function guardarVisaoDaPasta(path, options) {
        let folders = prefs.folders || {}
        folders[path] = options
        const keys = Object.keys(folders)
        for (let i = 0; i < keys.length - 500; i++) delete folders[keys[i]]
        prefs.folders = folders
        save()
    }
    function definirAtalho(action, sequence) {
        let settings = prefs.shortcuts || {}
        const name = Object.keys(bindings).find(k => bindings[k][0] === action)
        if (!name) return
        settings[name] = sequence
        prefs.shortcuts = settings
        atalhos = shortcuts()
        save()
    }
    function restaurarAtalhos() { delete prefs.shortcuts; atalhos = shortcuts(); save() }
    onZoomChanged: if (initialized) {
        if (zoom < 50 || zoom > 300) { zoom = Math.max(50, Math.min(300, zoom)); return }
        prefs.zoom = zoom
        save()
    }
    onLembrarVisaoPorPastaChanged: if (initialized) { prefs.rememberPerFolder = lembrarVisaoPorPasta; save() }
    function tr(key) { return textos[key] || key }

    // One optional right pane per tab. Selection, history and scan jobs are
    // independent. Changing tabs restores the side which last held focus.
    Component { id: tabFactory; Tab { owner: app } }
    property var abas: []
    property int abaAtual: 0
    readonly property var painelEsquerdo: abas[abaAtual] || null
    property var pairs: []
    readonly property var painelDireito: pairs[abaAtual] || null
    readonly property bool dividido: !!painelDireito
    property string ladoAtivo: "esquerdo"
    readonly property var aba: dividido && ladoAtivo === "direito" ? painelDireito : painelEsquerdo
    property var focused: []
    property var closedTabs: []
    function tabState(i) {
        const remember = t => t && ({path:t.caminho, view:t.visao, selection:t.selecionados.slice()})
        return {left:remember(abas[i]), right:remember(pairs[i]), side:focused[i] ? "direito" : "esquerdo"}
    }
    function restoreTab(last) {
        novaAba(last.left.path, last.left.selection)
        painelEsquerdo.visao = last.left.view
        if (last.right) {
            alternarDivisao()
            painelDireito.focar(last.right.path, last.right.selection)
            painelDireito.visao = last.right.view
            ladoAtivo = last.side
        }
    }
    function reopenTab() {
        if (!closedTabs.length) { notificar("aviso", "No recently closed tabs"); return }
        const last = closedTabs[0]
        closedTabs = closedTabs.slice(1)
        restoreTab(last)
    }
    function panes() { return abas.concat(pairs.filter(p => !!p)) }
    function folder(tab) { return tab && tab.caminho.startsWith("/") ? tab.caminho : "" }
    function switchTab() {
        ladoAtivo = dividido && focused[abaAtual] ? "direito" : "esquerdo"
        abasMudou()
    }
    onAbaAtualChanged: switchTab()
    onLadoAtivoChanged: { focused[abaAtual] = ladoAtivo === "direito"; abasMudou() }
    function novaAba(path, selection) {
        let tab = tabFactory.createObject(app)
        tab.init(path || (aba && aba.caminho) || opcoes.home, selection || [])
        abas = abas.concat([tab])
        pairs = pairs.concat([null])
        focused.push(false)
        abaAtual = abas.length - 1
        switchTab()
        return abaAtual
    }
    function closePane(tab) {
        if (tab) { tab.fechar(); tab.destroy() }
    }
    function fecharAba(i) {
        if (i < 0 || i >= abas.length) return
        if (abas.length === 1) { aba.irPara(opcoes.home); return }
        let left = abas[i], right = pairs[i]
        closedTabs = [tabState(i)].concat(closedTabs.slice(0, 14))
        const next = Math.min(abaAtual - (i < abaAtual ? 1 : 0), abas.length - 2)
        const remove = list => list.filter((_, k) => k !== i)
        focused = remove(focused)
        pairs = remove(pairs)
        abas = remove(abas)
        abaAtual = next
        switchTab()
        closePane(left)
        closePane(right)
    }
    function moverAba(from, to) {
        if (from === to || Math.min(from, to) < 0 || Math.max(from, to) >= abas.length) return
        const active = painelEsquerdo
        function move(list) {
            let copy = list.slice()
            copy.splice(to, 0, copy.splice(from, 1)[0])
            return copy
        }
        focused = move(focused)
        pairs = move(pairs)
        abas = move(abas)
        abaAtual = abas.indexOf(active)
        switchTab()
    }
    function alternarDivisao() {
        const old = painelDireito
        let next = pairs.slice()
        if (old) next[abaAtual] = null
        else {
            let tab = tabFactory.createObject(app)
            tab.init(painelEsquerdo.caminho, [])
            next[abaAtual] = tab
        }
        pairs = next
        ladoAtivo = old ? "esquerdo" : "direito"
        closePane(old)
    }
    function receive(paths, properties, reuse, selectItems) {
        const groups = Native.call("show", [paths, !!selectItems])
        for (const path of Object.keys(groups)) {
            let i = abas.findIndex(t => t.caminho === path)
            if (i < 0 && reuse && abas.length) i = abaAtual
            if (i < 0) novaAba(path, groups[path])
            else {
                abaAtual = i
                ladoAtivo = "esquerdo"
                painelEsquerdo.focar(path, groups[path])
            }
            reuse = false
        }
        if (properties && paths.length) {
            const file = Native.local(paths[0])
            if (file) pedirPropriedades(file)
        }
    }
    function stateSnapshot() {
        return JSON.stringify({
            tabs: abas.map(t => t.caminho), active: abaAtual, selection: aba.selecionados,
            view: aba.viewName, split: dividido,
            theme: paleta.nome, accent: paleta.destaque
        })
    }
    function novaJanela(path) { Native.call("novaJanela", [path || "", opcoes.classic]) }

    // Asynchronous requests can outlive their caller. Only deliver the most
    // recent response for a properties panel and never overlap device scans.
    property var callbacks: ({})
    property int propsJob: 0
    property int multiJob: 0
    property int placesJob: 0
    property var locais: []
    function start(method, args, complete, replace) {
        if (replace && callbacks[replace]) { Native.cancel(replace); delete callbacks[replace] }
        const id = Native.run(method, args)
        callbacks[id] = complete
        return id
    }
    function refreshPlaces() {
        if (placesJob) return
        placesJob = start("locais", [prefs.places || []], result => {
            placesJob = 0
            if (result && JSON.stringify(result) !== JSON.stringify(locais)) locais = result
        })
    }
    Timer { interval: 3000; running: app.initialized; repeat: true; onTriggered: app.refreshPlaces() }
    Timer {
        id: themeDelay
        interval: 80
        onTriggered: {
            app.applyTheme(Native.call("theme", [opcoes.classic]))
        }
    }
    onPaletaChanged: if (paleta) Native.colors(paleta.fundo, paleta.destaque)
    Connections {
        target: Native
        function onError(message) { app.notificar("erro", message) }
        function onChanged(path) {
            if (app.theme.watch.includes(path)) themeDelay.restart()
        }
        function onFailedThumbnail(path) {
            for (const tab of app.panes()) {
                tab.miniaturaFalhou(path)
            }
        }
        function onFinished(token, result, error) {
            const callback = app.callbacks[token]
            if (!callback) return
            delete app.callbacks[token]
            if (error) app.notificar("erro", error)
            callback(result, error)
        }
    }
    function adicionarLocal(path) {
        if (!path || (prefs.places || []).includes(path)) return
        prefs.places = (prefs.places || []).concat([path])
        save()
        refreshPlaces()
    }
    function removerLocal(path) {
        prefs.places = (prefs.places || []).filter(p => p !== path)
        save()
        refreshPlaces()
    }
    function detalhes(path) {
        const i = aba.indiceDe(path)
        return Native.call("detalhes", [path, i >= 0 ? aba.item(i) : null]) || {}
    }
    function detalhesSelecao(paths) { return Native.call("detalhesSelecao", [paths]) }
    function previa(path) {
        const i = aba.indiceDe(path)
        return Native.call("previa", [path, i >= 0 ? aba.item(i) : null]) || {}
    }
    function propriedades(path) {
        propsJob = start("propriedades", [path], result => propriedadesProntas(path, result || {}), propsJob)
    }
    function propriedadesVarias(paths) {
        multiJob = start("propriedadesVarias", [paths], result => propriedadesVariasProntas(result || {}), multiJob)
    }
    function completarCaminho(text) { return Native.call("completarCaminho", [text, folder(aba)]) }
    function prefixoComum(text) { return Native.call("prefixoComum", [text, folder(aba)]) }
    function abrir(path) { Native.call("abrir", [path]) }
    function abrirCom(path, id) { Native.call("abrirCom", [path, id]) }
    function abrirTerminal(path) { Native.call("abrirTerminal", [path || folder(aba)]) }
    function appsPara(path) { return Native.call("appsPara", [path]) }
    function todosApps() { return Native.call("todosApps", []) }
    function definirAppPadrao(mime, id) { return Native.call("definirAppPadrao", [mime, id]) }
    function enviarEmail(paths) { Native.call("enviarEmail", [paths]) }
    function servicosPara(paths) { return Native.call("servicosPara", [paths]) }
    function executarServico(id, paths) { Native.call("executarServico", [id, paths]) }
    function recarregarServicos() { Native.call("recarregarServicos", []) }

    // Device actions use short-lived tickets independent of delete tickets.
    property var deviceRequest: null
    function device(action, path) {
        start(action, [path], (message, error) => {
            if (!error && message) notificar("ok", message)
            refreshPlaces()
        })
    }
    function montar(path) { device("montar", path) }
    function affected(mount) { return panes().filter(t => mount && (t.caminho === mount || t.caminho.startsWith(mount + "/"))) }
    function prepararDesmontar(path, eject) {
        let info = Native.call(eject ? "prepararEjetar" : "prepararDesmontar", [path])
        if (!info || !info.dispositivo) return {}
        info.ficha = Native.token()
        info.abasAfetadas = affected(info.montagem).map(t => t.titulo)
        info.operacoes = operacoes.filter(o => !["ok","erro","cancelada"].includes(o.estado)).map(o => o.rotulo)
        deviceRequest = { info: info, expires: Date.now() + 60000 }
        return info
    }
    function prepararEjetar(path) { return prepararDesmontar(path, true) }
    function desmontar(path) {
        const info = prepararDesmontar(path, false)
        if (info.ficha) confirmacaoNecessaria("desmontar", info)
    }
    function ejetar(path) {
        const info = prepararEjetar(path)
        if (info.ficha) confirmacaoNecessaria("ejetar", info)
    }
    function confirmar(ticket) {
        if (!deviceRequest || ticket !== deviceRequest.info.ficha) return action("confirmar", [ticket])
        const r = deviceRequest
        deviceRequest = null
        if (Date.now() > r.expires) { notificar("aviso", tr("erro.ficha")); return false }
        for (const tab of affected(r.info.montagem)) tab.irPara(opcoes.home)
        device(r.info.ejetar ? "ejetar" : "desmontar", r.info.dispositivo)
        return true
    }

    function copiarArea(paths) { Native.copy(paths, "copy") }
    function recortarArea(paths) { Native.copy(paths, "cut") }
    function copiarCaminhos(paths) { Native.copy(paths, "text") }
    function colar(destination) {
        const target = destination || folder(aba)
        const clipboard = Native.clipboard
        if (!target || !clipboard.quantidade) return -1
        const cut = clipboard.modo === "recortar"
        const id = action(cut ? "mover" : "copiar", [clipboard.caminhos, target])
        if (cut && id > 0) Native.copy([], "clear")
        return id
    }
    function modificadores() { return Native.modifiers() }
    function urisDe(paths) { return paths.map(p => Native.uri(p)).join("\r\n") + "\r\n" }
    function soltar(urls, destination, mode) {
        const lines = typeof urls === "string" ? urls.split(/\r?\n/) : urls
        const paths = lines.map(u => Native.local(u)).filter(p => p)
        if (!destination || !paths.length || destination === "recent:") return -1
        if (destination === "trash:") return lixeira(paths)
        if (!mode || mode === "auto") {
            const m = modificadores()
            mode = m.ctrl && m.shift ? "link" : m.shift ? "mover" : m.ctrl ? "copiar"
                : Native.call("sameDevice", [paths[0], destination]) ? "mover" : "copiar"
        }
        return ["mover","copiar","link"].includes(mode) ? action(mode, [paths, destination]) : -1
    }
    function opposite() { return dividido ? folder(aba === painelEsquerdo ? painelDireito : painelEsquerdo) : "" }
    function copiarParaOutroLado(paths) { return opposite() ? copiar(paths, opposite()) : -1 }
    function moverParaOutroLado(paths) { return opposite() ? mover(paths, opposite()) : -1 }

    property var pendingFolder: null
    function escolherPasta(initial, purpose, paths) {
        pendingFolder = { purpose: purpose, paths: paths }
        pedirPasta(initial || opcoes.home)
    }
    function copiarPara(paths) { escolherPasta(folder(aba), "copiarPara", paths) }
    function moverPara(paths) { escolherPasta(folder(aba), "moverPara", paths) }
    function archiveParent(path) { return path.slice(0, path.lastIndexOf("/")) || "/" }
    function archiveBase(path) {
        const name = path.split("/").pop()
        const ext = Array.from(compactadores.extensions || []).find(ext => name.toLowerCase().endsWith(ext))
        if (!ext) return ""
        const base = name.slice(0, -ext.length)
        return ["", ".", ".."].includes(base) ? name + ".d" : base
    }
    function extrairPara(file) { escolherPasta(archiveParent(file), "extrair", [file]) }
    function picked(path) {
        const job = pendingFolder
        pendingFolder = null
        if (!job) return
        pastaEscolhida(job.purpose, path)
        if (!path || !job.paths) return
        if (job.purpose === "copiarPara") copiar(job.paths, path)
        else if (job.purpose === "moverPara") mover(job.paths, path)
        else if (job.purpose === "extrair") extrair(job.paths[0], path, "direct")
    }

    // Keep operation queue updates on the UI thread. Idle windows do not poll.
    property var operacoes: []
    property bool ocupado: false
    // What a file operation is writing or erasing now: caminho, apagar, parte.
    property var vivo: null
    property var desfazerInfo: ({ pode: false })
    Timer { interval: 50; repeat: true; running: app.ocupado; onTriggered: app.drain() }
    function drain() {
        for (const event of Native.call("poll", [])) {
            switch (event[0]) {
            case "operations":
                operacoes = event[1]
                ocupado = event[2]
                const live = operacoes.find(o => o.vivo)
                vivo = live ? live.vivo : null
                desfazerInfo = event[3]
                operacoesMudou()
                break
            case "operacaoTerminou": operacaoTerminou(event[1], event[2], event[3], event[4]); break
            case "notificar": notificar(event[1], event[2]); break
            case "itemCriado": itemCriado(event[1]); break
            case "negado": acessoNegado({ metodo: event[1], args: event[2] }); break
            case "tags":
                const merged = (prefs.tags || []).concat(event[1])
                prefs.tags = merged.filter((t,i) => merged.indexOf(t) === i).slice(-200)
                tagsConhecidas = Native.call("tagsConhecidas", [prefs.tags])
                save()
                break
            case "refresh":
                for (const pane of panes()) if (!pane.modoBusca) pane.recarregar()
                refreshPlaces()
                break
            case "focus":
                const path = event[1], parent = path.slice(0, path.lastIndexOf("/")) || "/"
                for (const tab of panes()) if (tab.caminho === parent) tab.focar(parent, [path])
                break
            }
        }
    }
    function action(method, args) {
        const result = Native.call(method, args)
        drain()
        return result
    }

    // Administrator access. polkit asks for the password and starts a helper
    // without a window. While admin is on, all reading and every operation go
    // through it. Otherwise only what asAdmin is told to do.
    property bool admin: false
    property bool adminUnlocked: false
    property bool adminAsking: false
    property real adminUsed: 0
    readonly property int adminIdle: 5 * 60 * 1000
    function unlockAdmin(then) {
        adminUsed = Date.now()
        if (adminUnlocked) { then(); return }
        if (adminAsking) return
        adminAsking = true
        start("admin.start", [], result => {
            adminAsking = false
            if (!result) return
            adminUnlocked = true
            adminUsed = Date.now()
            then()
        })
    }
    function setAdmin(on, then) {
        if (on === admin) { if (then) then(); return }
        if (on) {
            unlockAdmin(() => {
                admin = !!Native.call("admin.mode", [true])
                if (then) then()
                rereadPanes()
            })
        } else if (ocupado) notificar("aviso", "Finish or cancel the running operations before you leave admin mode.")
        else lockAdmin()
    }
    function lockAdmin() {
        const was = admin
        Native.call("admin.stop", [])
        admin = adminUnlocked = false
        drain()
        if (was) rereadPanes()
    }
    function rereadPanes() { for (const pane of panes()) if (!pane.modoBusca) pane.recarregar() }
    function asAdmin(method, args) {
        adminUsed = Date.now()
        const result = Native.call("admin.run", [method, args])
        drain()
        return result
    }
    // Do over what was refused. The answer of a quick change is its error.
    function retryAsAdmin(method, args) {
        if (method === "apagar") {
            const ticket = asAdmin("prepararApagar", args)
            if (ticket && ticket.ficha) asAdmin("apagarPermanentemente", [ticket.ficha])
            return
        }
        const result = asAdmin(method, args)
        if (typeof result === "string" && result && !method.startsWith("nov")) notificar("erro", result)
    }
    function takeOwnership(paths, recursive, open) {
        unlockAdmin(() => asAdmin("assumirPosse", [paths, recursive, open]))
    }
    Timer {
        interval: 1000; repeat: true; running: app.adminUnlocked
        onTriggered: {
            if (!Native.call("admin.state", [])) {
                app.lockAdmin()
                app.notificar("aviso", app.tr("admin.perdido"))
            } else if (app.ocupado) app.adminUsed = Date.now()
            else if (!app.admin && Date.now() - app.adminUsed > app.adminIdle) app.lockAdmin()
        }
    }
    function copiar(paths, dest) { return action("copiar", [paths, dest]) }
    function mover(paths, dest) { return action("mover", [paths, dest]) }
    function link(paths, dest) { return action("link", [paths, dest]) }
    function duplicar(paths) { return action("duplicar", [paths]) }
    function lixeira(paths) { return action("lixeira", [paths]) }
    function restaurar(paths) { return action("restaurar", [paths]) }
    function prepararApagar(paths) { return action("prepararApagar", [paths]) }
    function prepararEsvaziar() { return action("prepararEsvaziar", []) }
    function apagarPermanentemente(id) { return action("apagarPermanentemente", [id]) }
    function esvaziarLixeira(id) { return action("esvaziarLixeira", [id]) }
    function compactar(paths, target, format, level) { return action("compactar", [paths, target, format, level || "normal"]) }
    function extrair(path, target, mode) { return action("extrair", [path, target || "", mode || ""]) }
    function novaPasta(path, name) { return action("novaPasta", [path || folder(aba), name || ""]) || "" }
    function novoArquivo(path, name) { return action("novoArquivo", [path || folder(aba), name || ""]) || "" }
    function novoLink(target, path, name) { return action("novoLink", [target, path || folder(aba), name || ""]) || "" }
    function novoDeModelo(id, path, name) { return action("novoDeModelo", [id, path || folder(aba), name || ""]) || "" }
    function renomear(path, name) { return action("renomear", [path, name]) }
    function renomearLote(paths, rule) { return action("renomearLote", [paths, rule]) }
    function previaRenomearLote(paths, rule) { return Native.call("previaRenomearLote", [paths, rule]) }
    function alterarPermissoes(path, mode) { return action("alterarPermissoes", [path, mode]) }
    function alterarPermissoesLote(paths, mode, recursive) { return action("alterarPermissoesLote", [paths, mode, recursive]) }
    function alterarGrupo(paths, group) { return action("alterarGrupo", [paths, group]) }
    function definirTags(paths, tags) { return action("definirTags", [paths, tags]) }
    function adicionarTag(paths, tag) { return action("adicionarTag", [paths, tag]) }
    function removerTag(paths, tag) { return action("removerTag", [paths, tag]) }
    function definirAvaliacao(paths, value) { return action("definirAvaliacao", [paths, value]) }
    function definirComentario(paths, text) { return action("definirComentario", [paths, text]) }
    function cancelar(id) { action("cancelar", [id]) }
    function resolverConflito(id, choice, all) { action("resolverConflito", [id, choice, all]) }
    function limparConcluidas() { action("limparConcluidas", []) }
    function desfazer() { return action("desfazer", []) }

    Component.onCompleted: {
        Tema.paletteReady = true
        refreshIcons()
        refreshPlaces()
        for (const path of theme.watch) Native.watch(path)
        if (opcoes.portal) { initialized = true; return }
        novaAba(opcoes.home)
        receive(opcoes.paths, false, true, opcoes.select)
        // Main.qml connects the properties dialog after this controller loads.
        if (opcoes.properties && opcoes.paths.length)
            Qt.callLater(() => pedirPropriedades(opcoes.paths[0]))
        if (opcoes.visao) aba.visao = opcoes.visao
        initialized = true
    }
}
