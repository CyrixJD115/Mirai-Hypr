import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import QtCore
import "../components"

Window {
    id: janela
    FolderDialog {
        id: destino
        onAccepted: arquivos.picked(Native.local(selectedFolder.toString()))
        onRejected: arquivos.picked("")
    }
    Connections {
        target: arquivos
        function onPedirPasta(initial) { destino.currentFolder = Native.uri(initial); destino.open() }
    }
    width: (opcoes && opcoes.largura) || 1440
    height: (opcoes && opcoes.altura) || 900
    minimumWidth: 900
    minimumHeight: 560
    visible: true
    color: Tema.base
    // Qt supplies the application name when publishing a window title.
    title: arquivos.aba ? arquivos.aba.titulo : Qt.application.displayName

    property bool logVisivel: arquivos.profile.details !== false
    property bool locaisVisiveis: arquivos.profile.places !== false
    readonly property bool logGaveta: width < (dividido && Tema.desktop ? 1280 : 1100)
    onLogGavetaChanged: if (logGaveta) logVisivel = false
    property string renomeando: ""
    readonly property bool dividido: !!arquivos.dividido && !!arquivos.painelDireito
    readonly property var painelAtivo: dividido && arquivos.ladoAtivo === "direito" ? painelD : painelE
    readonly property bool focoNaArea: painelAtivo.focado
    readonly property var aba: arquivos.aba
    readonly property var visao: painelAtivo.visao
    readonly property bool modalAberto: previa.aberto || props.aberto || confirmar.aberto || conflito.aberto || fila.aberto
                                        || archive.aberto
                                        || preferences.aberto || commands.aberto || menuEditor.aberto || endShell.aberto
                                        || browserPrefs.aberto || iconChooser.aberto
                                        || disco.aberto || entrada.aberto || lote.aberto || propVarias.aberto || apps.aberto || atalhosTela.aberto
                                        || acesso.aberto || posse.aberto
    function passarVarredura() { varredura.passar() }
    function replayReveal() { conteudo.play() }
    property alias contextMenu: menu
    property alias archiveDialog: archive
    property alias menuCustomizer: menuEditor
    property alias settingsDialog: preferences
    property alias browserSettings: browserPrefs
    property alias iconPicker: iconChooser
    property alias accessDialog: acesso
    property alias ownershipDialog: posse
    property alias commandPalette: commands
    property alias terminalPanel: terminal
    property alias detailsPanel: painelLog
    readonly property string previewPath: previa.aberto ? previa.caminho : ""
    property alias splitProgress: areaVisao.open
    readonly property real revealProgress: conteudo.progress
    property bool terminalOpen: false
    property bool terminalMaximized: false
    readonly property string workingDirectory: arquivos.folder(aba) || opcoes.home
    readonly property bool placesDefault: arquivos.profile.places !== false
    readonly property bool detailsDefault: arquivos.profile.details !== false
    onPlacesDefaultChanged: locaisVisiveis = placesDefault
    onDetailsDefaultChanged: logVisivel = detailsDefault

    function openSettings() {
        if (modalAberto || renomeando) return
        barra.fecharFiltros()
        preferences.abrir()
    }
    function openCommands() {
        if (modalAberto || renomeando) return
        barra.fecharFiltros()
        commands.show()
    }
    function focusOther() {
        if (!dividido) arquivos.alternarDivisao()
        else arquivos.ladoAtivo = arquivos.ladoAtivo === "direito" ? "esquerdo" : "direito"
        focarArea()
    }
    function hideTerminal() {
        terminalOpen = false
        terminalMaximized = false
        focarArea()
    }
    function openTerminal(path) {
        terminalOpen = true
        const directory = path && path.startsWith("/") ? path : workingDirectory
        terminal.openAt(directory)
        Qt.callLater(terminal.focusTerminal)
    }
    // The desktop's own terminal, and the one inside Fyzen.
    function terminalItems(path) {
        return [{ key: "terminal", texto: Ds.t("menu.terminal"), atalho: at("externalTerminal"), desabilitado: !arquivos.terminal, acao: () => arquivos.abrirTerminal(path) },
                { key: "builtinTerminal", texto: Ds.t("menu.terminalFyzen"), atalho: at("terminal"), acao: () => openTerminal(path) }]
    }
    function toggleTerminal() {
        if (terminalOpen) hideTerminal()
        else if (!terminal.running) openTerminal(workingDirectory)
        else { terminalOpen = true; Qt.callLater(terminal.focusTerminal) }
    }
    function maximizeTerminal() {
        if (!terminalOpen) toggleTerminal()
        terminalMaximized = !terminalMaximized
        Qt.callLater(terminal.focusTerminal)
    }

    Settings {
        id: prefsUi
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/furarchy/fyzen-explorer/interface.ini"
        category: "stacks"
        property bool groupTypes: false
        property int terminalHeight: 268
        property real splitRatio: 0.5
    }
    Settings {
        id: prefsListaObj
        location: prefsUi.location
        category: "list"
        property bool fileType: true
        property bool size: true
        property bool modified: true
        property bool hex: true
        property bool permissions: true
    }
    property alias prefsLista: prefsListaObj
    function abrirMenu(lista, ponto) { menu.abrir(lista, ponto) }
    function agruparTiposDe(a) { return a && typeof a.agruparTipos === "boolean" ? a.agruparTipos : prefsUi.groupTypes }
    function alternarAgruparTipos() {
        if (aba && typeof aba.agruparTipos === "boolean") aba.agruparTipos = !aba.agruparTipos
        else prefsUi.groupTypes = !prefsUi.groupTypes
    }
    property string roteiroJs: ""
    function depois(ms, f) {
        const t = Qt.createQmlObject("import QtQuick; Timer { repeat: false }", janela)
        t.interval = ms
        t.triggered.connect(() => { f(); t.destroy() })
        t.start()
    }
    onRoteiroJsChanged: if (roteiroJs) { try { (new Function("janela", "arquivos", roteiroJs))(janela, arquivos) } catch (e) { console.error("Test script failed", e); Qt.exit(1) } }

    Binding { target: Tema; property: "efeitos"; value: janela.contentItem.GraphicsInfo.api !== GraphicsInfo.Software }

    Binding { target: Ds; property: "catalogo"; value: arquivos.textos }
    Binding { target: Txt; property: "textos"; value: ({ "comum.off": "OFF", "comum.on": "ON" }) }
    Component.onCompleted: {
        Ds.janela = janela
        if (logGaveta) logVisivel = false
        focarArea()
        if (opcoes.settings) Qt.callLater(openSettings)
    }

    function avisar(nivel, texto) { avisos.mostrar(nivel, texto, "", false) }
    Connections {
        target: arquivos
        function onNotificar(nivel, texto) { avisos.mostrar(nivel, texto, "", false) }
        function onPedirPropriedades(caminho) { props.mostrar(caminho) }
        function onConfirmacaoNecessaria(acao, mapa) { disco.pedir(acao, mapa) }
        function onAcessoNegado(pedido) { acesso.pedir(pedido) }
        function onAdminChanged() { if (Tema.full) janela.passarVarredura() }
        function onItemCriado(caminho) { janela._renomearNovo = caminho }
        function onOperacaoTerminou(id, estado, texto, criados) {
            avisos.mostrar(estado === "ok" ? "ok" : estado === "cancelada" ? "info" : "erro", texto + " · " + Ds.t("op." + estado),
                           "op" + id, estado === "ok")
            if (props.aberto && (arquivos.operacoes || []).some(o => o.id === id && ["posse", "permissoes"].includes(o.tipo))) arquivos.propriedades(props.caminho)
            if (estado === "ok") { if (criados && criados.length) janela.selecionarCriados(criados); else janela.procurarNovos() }
        }
        function onOperacoesMudou() {
            const c = (arquivos.operacoes || []).find(o => o.estado === "conflito")
            if (c && (!conflito.aberto || conflito.op.id !== c.id)) conflito.pedir(c)
            else if (!c && conflito.aberto) conflito.fechar()
        }
    }

    function focarArea() { if (painelAtivo && !modalAberto) painelAtivo.focar() }
    function pressionar(i, mods, jaSel) {
        focarArea()
        if (i < 0) return
        if (mods & Qt.ControlModifier || mods & Qt.ShiftModifier) return
        if (!jaSel) aba.selecionar(i, "unico")
    }
    function clicar(i, mods) {
        if (i < 0) return
        if (mods & Qt.ShiftModifier) aba.selecionar(i, "intervalo")
        else if (mods & Qt.ControlModifier) aba.selecionar(i, "alternar")
        else aba.selecionar(i, "unico")
        if (visao && visao.sincronizarCursor) visao.sincronizarCursor()
    }
    function visualizavel(it) {
        return ["imagem", "video", "audio", "codigo"].indexOf(it.grupo) >= 0 || /^text\//.test(it.mime) || it.mime === "application/pdf"
    }
    function isArchive(it) {
        return !!(it && !it.ehPasta && arquivos.compactadores.extrair && arquivos.archiveBase(it.caminho))
    }
    function previewItem(it) {
        if (isArchive(it)) archive.preview(it.caminho)
        else previa.mostrar(it.caminho)
    }
    function ativar(i) {
        if (i < 0) return
        const it = aba.item(i)
        if (isArchive(it)) archive.preview(it.caminho)
        else if (it.ehPasta || !visualizavel(it)) aba.ativar(i)
        else previa.mostrar(it.caminho)
    }
    function selecao() { return aba ? aba.selecionados : [] }
    function indiceAtual() { return visao && visao.indiceAtual ? visao.indiceAtual() : (aba ? aba.atual : -1) }

    function copiar() { if (selecao().length) arquivos.copiarArea(selecao()) }
    function recortar() { if (selecao().length) arquivos.recortarArea(selecao()) }
    function colar(destino) { marcarAntes(destino || aba.caminho); if (arquivos.colar(destino || aba.caminho) < 0) avisar("aviso", "Nothing to paste.") }

    property var _antes: null
    property var _abaAntes: null
    function marcarAntes(destino) {
        if (!aba || destino !== aba.caminho) return
        let m = {}
        for (let i = 0; i < aba.modelo.rowCount(); i++) m[aba.item(i).caminho] = true
        _antes = m; _abaAntes = aba
    }
    property bool _esperandoNovos: false
    property var _criados: null
    function selecionarCriados(l) {
        if (!aba) return
        const daqui = l.filter(c => c.substring(0, c.lastIndexOf("/")) === aba.caminho)
        if (!daqui.length) { _antes = null; return }
        _criados = daqui; _antes = null
        if (!_selecionarCriadosJa()) _esperandoNovos = true
    }
    function _selecionarCriadosJa() {
        if (!_criados || !aba) return false
        const ix = _criados.map(c => aba.indiceDe(c)).filter(i => i >= 0)
        if (!ix.length) return false
        aba.selecionarIndices(ix, false); aba.atual = ix[0]
        if (visao && visao.mostrar) visao.mostrar(ix[0])
        if (visao && visao.sincronizarCursor) visao.sincronizarCursor()
        _criados = null; _esperandoNovos = false
        return true
    }
    function procurarNovos() { if (_antes) { _esperandoNovos = true; Qt.callLater(selecionarNovos) } }
    function selecionarNovos() {
        if (!_antes || !aba || aba !== _abaAntes) return false
        let novos = []
        for (let i = 0; i < aba.modelo.rowCount(); i++) if (!_antes[aba.item(i).caminho]) novos.push(i)
        if (!novos.length) return false
        aba.selecionarIndices(novos, false)
        aba.atual = novos[0]
        if (visao && visao.mostrar) visao.mostrar(novos[0])
        if (visao && visao.sincronizarCursor) visao.sincronizarCursor()
        _antes = null; _esperandoNovos = false
        return true
    }
    Connections { target: janela.aba; function onCarregou() { if (janela._esperandoNovos) { if (janela._criados) janela._selecionarCriadosJa(); else janela.selecionarNovos() } } }
    function paraLixeira() { if (selecao().length && !aba.ehLixeira) arquivos.lixeira(selecao()) }
    function duplicar() { if (selecao().length && !aba.ehLixeira) { marcarAntes(aba.caminho); arquivos.duplicar(selecao()) } }
    function desfazer() {
        const d = arquivos.desfazerInfo || {}
        if (!d.pode) { avisar("info", Ds.t("desf.nada")); return }
        arquivos.desfazer()
    }
    function criarLinkPara() {
        entrada.pedir({ titulo: Ds.t("novo.linkTitulo"), texto: Ds.t("novo.linkTexto"), dica: "~/…", mono: true, botao: Ds.t("novo.criar"), codigo: "LN -S // " + aba.titulo },
                      (v) => { const c = arquivos.novoLink(v.trim(), aba.caminho, ""); if (c) janela._renomearNovo = c })
    }
    function novoDeModelo(m) { const c = arquivos.novoDeModelo(m.id, aba.caminho, ""); if (c) janela._renomearNovo = c }
    function selecionarPorPadrao() {
        entrada.pedir({ titulo: Ds.t("selp.titulo"), texto: Ds.t("selp.texto"), valor: "*.", dica: "*.jpg *.png · re:^IMG_\\d+", mono: true, marcador: Ds.t("selp.somar"), botao: Ds.t("selp.botao"), codigo: "GLOB // " + aba.titulo },
                      (v, somar) => { const n = aba.selecionarPorPadrao(v, somar); avisar(n < 0 ? "erro" : "info", n < 0 ? Ds.t("selp.invalido") : Ds.t("selp.feito", { n: n })) })
    }
    function escolherApp(lista, mime, padrao) { apps.pedir(lista, mime, padrao) }
    function abrirAtalhos() { atalhosTela.mostrar() }
    function zoom(d) { arquivos.zoom = d === 0 ? 100 : Math.max(50, Math.min(300, arquivos.zoom + d * 10)) }
    function outroLado(mover) {
        if (!dividido || !selecao().length) return
        if (mover) arquivos.moverParaOutroLado(selecao()); else arquivos.copiarParaOutroLado(selecao())
    }
    function apagarDefinitivo() { if (selecao().length) confirmar.pedir(arquivos.prepararApagar(selecao()), false) }
    function esvaziar() { confirmar.pedir(arquivos.prepararEsvaziar(), true) }
    function renomear() {
        const s = selecao()
        if (s.length > 1) { lote.pedir(s); return }
        const c = s[0] || aba.item(indiceAtual()).caminho
        if (c) comecarRenomear(c)
    }
    // Edit the name in place. rascunho holds what has been typed so far.
    property string rascunho: ""
    function comecarRenomear(c) {
        guardarNome()
        renomeando = c
        Qt.callLater(mostrarNome)
    }
    function mostrarNome() {
        const i = renomeando && visao ? aba.indiceDe(renomeando) : -1
        if (i < 0) return
        if (visao.revelar) visao.revelar(i)
        else visao.mostrar(i)
    }
    // Clicking elsewhere keeps the new name without selecting that file again.
    function guardarNome() {
        const c = renomeando, nome = rascunho.trim()
        fecharNome()
        if (!c || !nome || nome === c.slice(c.lastIndexOf("/") + 1)) return
        const e = arquivos.renomear(c, nome)
        if (e) { avisar("erro", e); return }
        const novo = c.slice(0, c.lastIndexOf("/") + 1) + nome
        for (const t of arquivos.panes()) t._focus = t._focus.filter(p => p !== novo)
    }
    function fecharNome() { renomeando = ""; rascunho = "" }
    onVisaoChanged: if (renomeando) Qt.callLater(mostrarNome)
    onAbaChanged: guardarNome()
    function confirmarRenomear(c, nome) {
        const e = arquivos.renomear(c, nome)
        if (e) avisar("erro", e)
        else fimRenomear()
    }
    function fimRenomear() { fecharNome(); focarArea() }
    property string _renomearNovo: ""
    function novaPasta() {
        const c = arquivos.novaPasta(aba.caminho, "")
        if (c) { _renomearNovo = c }
    }
    function novoArquivo() { const c = arquivos.novoArquivo(aba.caminho, ""); if (c) _renomearNovo = c }
    Connections {
        target: janela.aba
        function onCarregou() {
            if (janela._renomearNovo) {
                const i = janela.aba.indiceDe(janela._renomearNovo)
                if (i >= 0) { janela.aba.selecionar(i, "unico"); if (janela.visao && janela.visao.mostrar) janela.visao.mostrar(i); janela.comecarRenomear(janela._renomearNovo) }
                janela._renomearNovo = ""
            } else if (janela.renomeando) {
                if (janela.aba.indiceDe(janela.renomeando) < 0) janela.fimRenomear()
                else Qt.callLater(janela.mostrarNome)
            }
        }
    }
    function propriedades() {
        const s = selecao()
        if (s.length > 1) propVarias.mostrar(s)
        else props.mostrar(s.length ? s[0] : aba.caminho)
    }
    function abrirFila() { fila.abrir() }
    function alternarAdmin() {
        arquivos.setAdmin(!arquivos.admin)
    }
    function tomarPosse(caminhos) { if (caminhos.length) posse.pedir(caminhos) }
    function itemAdmin(caminhos, pasta) {
        const m = []
        if (caminhos.length) m.push({ texto: Ds.t("admin.posse"), acao: () => tomarPosse(caminhos) })
        if (pasta && !arquivos.admin) m.push({ texto: Ds.t("admin.abrir"), acao: () => arquivos.setAdmin(true, () => aba.irPara(pasta)) })
        m.push({ texto: Ds.t(arquivos.admin ? "admin.desligar" : "admin.ligar"), atalho: at("admin"), acao: () => alternarAdmin() })
        return { key: "admin", texto: Ds.t("admin.menu"), sub: m }
    }

    property bool allowShellClose: false
    property bool exitReady: false
    onClosing: event => {
        if (arquivos.ocupado) {
            event.accepted = false
            if (!modalAberto) abrirFila()
            avisar("aviso", "File operations are still running. Finish or cancel them before closing.")
        } else if (terminal.busy && !allowShellClose) {
            event.accepted = false
            if (!modalAberto) endShell.abrir()
            else avisar("aviso", "A terminal command is still running.")
        } else if (!exitReady && conteudo.animateWindow && visible) {
            event.accepted = false
            conteudo.dismiss()
        }
    }
    function abrirPrevia() {
        const i = indiceAtual(), parte = visao && visao.parteAtual ? visao.parteAtual() : null
        if (parte) previewItem(parte)
        else if (i >= 0) previewItem(aba.item(i))
    }
    function vizinhoPrevia(d) {
        const i = aba.indiceDe(previa.caminho)
        if (i < 0) return
        let k = i + d
        while (k >= 0 && k < aba.modelo.rowCount() && aba.item(k).ehPasta && !aba.item(i).ehPasta) k += d
        if (k < 0 || k >= aba.modelo.rowCount()) return
        aba.selecionar(k, "unico")
        previa.mostrar(aba.item(k).caminho)
    }

    property int arrastando: 0
    function urisDoDrop(d) {
        if (d.hasUrls && d.urls.length) return d.urls.map(u => String(u)).join("\r\n") + "\r\n"
        return d.getDataAsString ? d.getDataAsString("text/uri-list") : ""
    }
    function caminhosDe(d) {
        const l = d.hasUrls && d.urls.length ? d.urls.map(u => String(u)) : (urisDoDrop(d) || "").split(/\r?\n/)
        return l.map(u => Native.local(u)).filter(p => p)
    }
    function acaoDoDrop(d) {
        if (typeof arquivos.modificadores === "function") {
            const m = arquivos.modificadores() || {}
            return m.ctrl && m.shift ? "link" : m.shift ? "mover" : m.ctrl ? "copiar" : "menu"
        }
        return d.proposedAction === Qt.LinkAction ? "link" : d.proposedAction === Qt.CopyAction ? "copiar" : "menu"
    }
    function soltarEm(d, destino, ponto) {
        const uris = urisDoDrop(d)
        if (!uris) return
        const acao = acaoDoDrop(d)
        d.action = acao === "mover" ? Qt.MoveAction : acao === "link" ? Qt.LinkAction : Qt.CopyAction
        d.accept()
        marcarAntes(destino)
        if (acao !== "menu") { arquivos.soltar(uris, destino, acao); return }
        const n = uris.split(/\r?\n/).filter(x => x).length
        menu.abrir([
            { texto: Ds.t("soltar.moverAqui", { n: n }), atalho: "Shift", acao: () => arquivos.soltar(uris, destino, "mover") },
            { texto: Ds.t("soltar.copiarAqui", { n: n }), atalho: "Ctrl", acao: () => arquivos.soltar(uris, destino, "copiar") },
            { texto: Ds.t("soltar.linkAqui"), atalho: "Ctrl+Shift", acao: () => arquivos.soltar(uris, destino, "link") },
            { sep: true },
            { texto: Ds.t("soltar.cancelar"), atalho: "Esc", acao: () => {} }
        ], ponto || Qt.point(janela.width / 2, janela.height / 2))
    }
    function soltarNaLixeira(d) {
        const l = caminhosDe(d)
        d.action = Qt.CopyAction; d.accept()
        if (l.length) arquivos.lixeira(l)
    }

    function at(acao) { return (arquivos.atalhos || {})[acao] || "" }
    function itemDesfazer() {
        const d = arquivos.desfazerInfo || {}
        return { key: "undo", texto: d.pode ? d.texto + (d.efeito ? " — " + d.efeito : "") : Ds.t("desf.rotulo"), atalho: at("desfazer"), desabilitado: !d.pode, acao: () => desfazer() }
    }
    function subCriarNovo() {
        let l = [{ texto: Ds.t("menu.novaPasta"), atalho: at("novaPasta"), acao: () => novaPasta() },
                 { texto: Ds.t("menu.novoArquivo"), atalho: at("novoArquivo"), acao: () => novoArquivo() },
                 { texto: Ds.t("novo.link"), acao: () => criarLinkPara() }]
        const ms = arquivos.modelos || []
        if (ms.length) l.push({ sep: true })
        for (const m of ms) l.push({ texto: m.nome + (m.extensao ? "  " + m.extensao : ""), acao: () => novoDeModelo(m) })
        return l
    }
    function itensServicos(s) {
        const sv = arquivos.servicosPara ? (arquivos.servicosPara(s) || []) : []
        if (!sv.length) return []
        let soltos = [], grupos = Object.create(null), ordem = []
        for (const x of sv) {
            const e = { texto: x.nome, acao: () => arquivos.executarServico(x.id, s) }
            if (x.submenu) { if (!grupos[x.submenu]) { grupos[x.submenu] = []; ordem.push(x.submenu) } grupos[x.submenu].push(e) }
            else soltos.push(e)
        }
        let out = [{ sep: true }]
        if (soltos.length) out.push({ key: "services", texto: Ds.t("menu.acoes"), sub: soltos })
        for (const g of ordem) out.push({ key: "service:" + g, texto: g, sub: grupos[g] })
        return out
    }
    function menuItem(i, ponto) {
        focarArea()
        if (i < 0 && aba) aba.limparSelecao()
        if (i >= 0 && !aba.item(i).selecionado) aba.selecionar(i, "unico")
        const s = selecao()
        const it = i >= 0 ? aba.item(i) : null
        const varios = s.length > 1
        let m = []
        if (aba.ehLixeira) {
            if (s.length) m.push({ texto: Ds.t("menu.restaurar"), acao: () => arquivos.restaurar(s) },
                                 { texto: Ds.t("menu.apagar"), atalho: at("apagar"), perigo: true, acao: () => apagarDefinitivo() }, { sep: true })
            m.push(itemDesfazer(), { texto: Ds.t("menu.esvaziar"), perigo: true, acao: () => esvaziar() }, { sep: true }, itemAdmin(Array.from(s), ""))
        } else if (it) {
            const compactado = isArchive(it)
            m.push({ key: "open", texto: Ds.t("menu.abrir"), atalho: "Enter", acao: () => compactado ? archive.preview(it.caminho) : aba.ativar(i) })
            if (!it.ehPasta) {
                const apps0 = arquivos.appsPara(it.caminho)
                let sub = apps0.map(a => ({ texto: a.nome + (a.padrao ? "  ★" : ""), acao: () => { for (const c of s) arquivos.abrirCom(c, a.id) } }))
                if (sub.length) sub.push({ sep: true })
                sub.push({ texto: Ds.t("apps.outro"), acao: () => escolherApp(s, it.mime, false) },
                         { texto: Ds.t("apps.padraoMenu"), acao: () => escolherApp([it.caminho], it.mime, true) })
                m.push({ key: "openWith", texto: Ds.t("menu.abrirCom"), sub: sub })
                m.push({ key: "preview", texto: Ds.t(compactado ? "archive.contents" : "menu.previa"), atalho: at("previa"), acao: () => previewItem(it) })
            } else m.push({ key: "newTab", texto: Ds.t("menu.novaAba"), atalho: "Middle", acao: () => arquivos.novaAba(it.caminho) },
                          { key: "newWindow", texto: Ds.t("menu.novaJanela"), acao: () => arquivos.novaJanela(it.caminho) })
            if (!varios) m.push(...terminalItems(it.ehPasta ? it.caminho : aba.caminho))
            m.push({ sep: true },
                   { key: "cut", texto: Ds.t("menu.recortar"), atalho: at("recortar"), acao: () => recortar() },
                   { key: "copy", texto: Ds.t("menu.copiar"), atalho: at("copiar"), acao: () => copiar() },
                   { key: "paste", texto: Ds.t("menu.colar"), atalho: at("colar"), desabilitado: !arquivos.area || !arquivos.area.quantidade, acao: () => colar(it.ehPasta && !varios ? it.caminho : aba.caminho) },
                   { key: "duplicate", texto: Ds.t("menu.duplicar"), atalho: at("duplicar"), acao: () => duplicar() },
                   { key: "copyPath", texto: Ds.t("menu.copiarCaminho"), atalho: at("copiarCaminho"), acao: () => arquivos.copiarCaminhos(s) },
                   { key: "copyTo", texto: Ds.t("menu.copiarPara"), acao: () => arquivos.copiarPara(s) },
                   { key: "moveTo", texto: Ds.t("menu.moverPara"), acao: () => arquivos.moverPara(s) })
            if (dividido) m.push({ key: "copyAcross", texto: Ds.t("menu.copiarLado"), atalho: at("copiarOutroLado"), acao: () => outroLado(false) },
                                 { key: "moveAcross", texto: Ds.t("menu.moverLado"), atalho: at("moverOutroLado"), acao: () => outroLado(true) })
            m.push({ sep: true },
                   { key: "rename", texto: varios ? Ds.t("menu.renomearLote", { n: s.length }) : Ds.t("menu.renomear"), atalho: at("renomear"), acao: () => renomear() },
                   { key: "link", texto: Ds.t("novo.linkAqui"), acao: () => { for (const c of s) arquivos.novoLink(c, aba.caminho, "") } },
                   { key: "trash", texto: Ds.t("menu.lixeira"), atalho: at("lixeira"), perigo: true, acao: () => paraLixeira() },
                   { key: "delete", texto: Ds.t("menu.apagar"), atalho: at("apagar"), perigo: true, acao: () => apagarDefinitivo() })
            if (arquivos.compactadores.zip) {
                const selection = Array.from(s)
                m.push({ sep: true }, { key: "compress", texto: Ds.t("menu.compactar"), sub: [
                    { texto: Ds.t("archive.quick"), acao: () => arquivos.compactar(selection, "", "zip") },
                    { texto: Ds.t("archive.compress"), acao: () => archive.create(selection) }
                ] })
                if (compactado && selection.every(path => isArchive(aba.item(aba.indiceDe(path))))) {
                    const base = arquivos.archiveBase(it.caminho)
                    m.push({ key: "extractHere", texto: Ds.t("archive.direct"), acao: () => archive.extractHere(selection) },
                           { key: "extractNamed", texto: varios ? "Extract each into a new folder" : Ds.t("archive.item", {name:base}),
                             acao: () => archive.extractNamed(selection) },
                           { key: "extractTo", texto: Ds.t("archive.choose"), acao: () => archive.extractTo(selection) })
                }
            }
            if (s.some(c => !aba.item(aba.indiceDe(c)).ehPasta)) m.push({ key: "email", texto: Ds.t("menu.email"), acao: () => arquivos.enviarEmail(s) })
            m = m.concat(itensServicos(s))
            m.push({ sep: true }, itemDesfazer())
            if (it.ehPasta && !varios) m.push({ key: "addPlace", texto: Ds.t("menu.addLocal"), acao: () => arquivos.adicionarLocal(it.caminho) })
            if (!opcoes.classic && !varios && arquivos.iconKey(it.caminho, it.ehPasta))
                m.push({ key: it.ehPasta ? "folderIcon" : "fileIcon", texto: it.ehPasta ? "Change folder icon…" : "Change file type icon…", acao: () => iconChooser.show(it) })
            m.push(itemAdmin(Array.from(s), it.ehPasta && !varios ? it.caminho : ""),
                   { key: "properties", texto: Ds.t("menu.propriedades"), atalho: at("propriedades"), acao: () => propriedades() })
        } else {
            m.push({ key: "create", texto: Ds.t("novo.menu"), sub: subCriarNovo() },
                   { key: "paste", texto: Ds.t("menu.colar"), atalho: at("colar"), desabilitado: !arquivos.area || !arquivos.area.quantidade, acao: () => colar(aba.caminho) },
                   itemDesfazer(),
                   { sep: true },
                   { key: "selectAll", texto: Ds.t("menu.selTudo"), atalho: at("selecionarTudo"), acao: () => aba.selecionarTudo() },
                   { key: "invert", texto: Ds.t("menu.inverter"), atalho: at("inverterSelecao"), acao: () => aba.inverterSelecao() },
                   { key: "pattern", texto: Ds.t("menu.selPadrao"), atalho: at("selecionarPorPadrao"), acao: () => selecionarPorPadrao() },
                   { sep: true },
                   { key: "hidden", texto: Ds.t("menu.ocultos") + (aba.mostrarOcultos ? "  ✓" : ""), atalho: at("ocultos"), acao: () => aba.mostrarOcultos = !aba.mostrarOcultos },
                   { key: "group", texto: Ds.t("menu.agrupar") + (aba.agrupar ? "  ✓" : ""), acao: () => aba.agrupar = !aba.agrupar },
                   { key: "split", texto: Ds.t("menu.dividir") + (dividido ? "  ✓" : ""), atalho: at("dividir"), acao: () => arquivos.alternarDivisao() },
                   { key: "refresh", texto: Ds.t("menu.recarregar"), atalho: at("recarregar"), acao: () => aba.recarregar() },
                   { sep: true },
                   ...terminalItems(aba.caminho),
                   { key: "newWindow", texto: Ds.t("menu.novaJanela"), atalho: at("novaJanela"), acao: () => arquivos.novaJanela(aba.caminho) },
                   itemAdmin(arquivos.folder(aba) ? [aba.caminho] : [], ""),
                   { key: "properties", texto: Ds.t("menu.propriedades"), atalho: at("propriedades"), acao: () => props.mostrar(aba.caminho) })
        }
        menu.abrir(m, ponto, aba.ehLixeira ? "" : !it ? "background" : it.ehPasta ? "folder" : "file")
    }
    function menuLocal(l, secao, ponto) {
        let m = []
        if (secao === "dispositivos") {
            if (l.montado) m.push({ texto: Ds.t("menu.desmontar"), acao: () => arquivos.desmontar(l.dispositivo) })
            else m.push({ texto: Ds.t("menu.montar"), acao: () => arquivos.montar(l.dispositivo) })
            if (l.removivel) m.push({ texto: Ds.t("disco.ejetar"), acao: () => { const f = arquivos.prepararEjetar(l.dispositivo); if (f && f.ficha) disco.pedir("ejetar", f) } })
        }
        if (l.caminho) m.push({ texto: Ds.t("menu.novaAba"), acao: () => arquivos.novaAba(l.caminho) },
                              { texto: Ds.t("menu.novaJanela"), acao: () => arquivos.novaJanela(l.caminho) },
                              ...terminalItems(l.caminho))
        if (l.tipo === "favorito") m.push({ sep: true }, { texto: Ds.t("menu.remLocal"), acao: () => arquivos.removerLocal(l.caminho) })
        if (m.length) menu.abrir(m, ponto)
    }
    // An item that is shown inside another, such as a slot of a rack.
    function menuParte(it, ponto) {
        focarArea()
        const pasta = it.ehPasta ? it.caminho : it.pastaPai
        const m = [{ texto: Ds.t("menu.abrir"), atalho: "Enter", acao: () => it.ehPasta ? aba.irPara(it.caminho) : isArchive(it) ? archive.preview(it.caminho) : arquivos.abrir(it.caminho) }]
        if (it.ehPasta) m.push({ texto: Ds.t("menu.novaAba"), atalho: "Middle", acao: () => arquivos.novaAba(it.caminho) },
                               { texto: Ds.t("menu.novaJanela"), acao: () => arquivos.novaJanela(it.caminho) })
        else m.push({ texto: Ds.t(isArchive(it) ? "archive.contents" : "menu.previa"), atalho: at("previa"), acao: () => previewItem(it) },
                    { texto: Ds.t("menu.mostrarNaPasta"), acao: () => aba.focar(it.pastaPai, [it.caminho]) })
        m.push(...terminalItems(pasta), { sep: true },
               { texto: Ds.t("menu.copiar"), acao: () => arquivos.copiarArea([it.caminho]) },
               { texto: Ds.t("menu.copiarCaminho"), acao: () => arquivos.copiarCaminhos([it.caminho]) },
               { sep: true }, { texto: Ds.t("menu.propriedades"), acao: () => props.mostrar(it.caminho) })
        menu.abrir(m, ponto)
    }
    function menuLixeira(ponto) { menu.abrir([{ texto: Ds.t("menu.esvaziar"), perigo: true, acao: () => esvaziar() }], ponto) }
    function menuHistorico(d, ponto) {
        const h = (aba ? aba.historico : []).filter(x => d < 0 ? x.k < 0 : x.k > 0).sort((a, b) => Math.abs(a.k) - Math.abs(b.k)).slice(0, 15)
        if (!h.length) return
        menu.abrir(h.map(x => ({ texto: x.titulo, atalho: (x.k > 0 ? "+" : "−") + Math.abs(x.k), acao: () => aba.irHistorico(x.k) })), ponto)
    }

    property string _digitado: ""
    Timer { id: limpaDigitado; interval: 900; onTriggered: janela._digitado = "" }
    readonly property var _acoesArea: ({
        desfazer: () => desfazer(), duplicar: () => duplicar(), copiar: () => copiar(), recortar: () => recortar(),
        colar: () => colar(""), selecionarTudo: () => aba.selecionarTudo(), inverterSelecao: () => aba.inverterSelecao(),
        selecionarPorPadrao: () => selecionarPorPadrao(), renomear: () => renomear(), lixeira: () => paraLixeira(),
        apagar: () => apagarDefinitivo(), propriedades: () => propriedades(), previa: () => abrirPrevia(),
        copiarCaminho: () => { if (selecao().length) arquivos.copiarCaminhos(selecao()) },
        copiarOutroLado: () => outroLado(false), moverOutroLado: () => outroLado(true),
        voltar: () => aba.voltar(), avancar: () => aba.avancar(), subir: () => aba.subir(), home: () => aba.irPara("~"),
        novoArquivo: () => novoArquivo()
    })
    function tecla(e) {
        const shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier, ctrl = e.modifiers & Qt.ControlModifier
        const lequeAberto = visao && visao.leque
        for (const acao in _acoesArea) if (Ds.casa(e, acao)) { _acoesArea[acao](); return true }
        switch (e.key) {
        case Qt.Key_Left: visao.moverFoco(-1, 0, shift); return true
        case Qt.Key_Right: visao.moverFoco(1, 0, shift); return true
        case Qt.Key_Up: visao.moverFoco(0, -1, shift); return true
        case Qt.Key_Down: visao.moverFoco(0, 1, shift); return true
        case Qt.Key_PageDown: if (visao.paginar) visao.paginar(1); return true
        case Qt.Key_PageUp: if (visao.paginar) visao.paginar(-1); return true
        case Qt.Key_Home: aba.selecionar(0, "unico"); if (visao.mostrar) visao.mostrar(0); return true
        case Qt.Key_End: { const n = aba.modelo.rowCount() - 1; aba.selecionar(n, "unico"); if (visao.mostrar) visao.mostrar(n); return true }
        case Qt.Key_Return: case Qt.Key_Enter: {
            const i = indiceAtual()
            if (i >= 0 && isArchive(aba.item(i))) archive.preview(aba.item(i).caminho)
            else if (visao.ativarAtual && !lequeAberto) visao.ativarAtual()
            else if (i >= 0) aba.ativar(i)
            return true
        }
        case Qt.Key_Backspace: if (lequeAberto) visao.fecharLeque(); else aba.subir(); return true
        case Qt.Key_Tab: case Qt.Key_Backtab:
            if (visao.ciclarSub && visao.ciclarSub(e.key === Qt.Key_Backtab || shift ? -1 : 1)) return true
            return false
        case Qt.Key_Escape:
            if (renomeando) fimRenomear()
            else if (barra.filtrosAbertos) barra.fecharFiltros()
            else if (logGaveta && logVisivel) logVisivel = false
            else if (lequeAberto) visao.fecharLeque()
            else if (visao.sairSub && visao.sairSub()) {}
            else if (aba.modoBusca) aba.sairBusca()
            else if (aba.filtro) aba.filtro = ""
            else aba.limparSelecao()
            return true
        case Qt.Key_Menu: menuItem(indiceAtual(), Qt.point(meio.x + areaVisao.x + painelAtivo.x + painelAtivo.width / 3, meio.y + 120)); return true
        }
        if (ctrl || alt) return false
        if (e.text && e.text.length === 1 && e.text.trim() !== "" && e.text.charCodeAt(0) >= 32) {
            _digitado += e.text
            limpaDigitado.restart()
            const i = aba.pularPara(_digitado)
            if (i >= 0) { aba.selecionar(i, "unico"); if (visao.mostrar) visao.mostrar(i); if (visao.sincronizarCursor) visao.sincronizarCursor() }
            return true
        }
        return false
    }
    component Atalho: Shortcut {
        property string acao: ""
        property var extra: []
        sequences: [((arquivos.atalhos || {})[acao] || "")].concat(extra).filter(x => x)
        enabled: !janela.modalAberto && !menu.aberto && (!terminal.terminalFocused || acao === "terminal" || acao === "expandTerminal")
        context: Qt.WindowShortcut
    }
    Atalho { acao: "busca"; onActivated: barra.focarBusca() }
    Atalho { acao: "filtro"; onActivated: barra.focarFiltro() }
    Atalho { acao: "caminho"; onActivated: barra.editarCaminho() }
    Atalho { acao: "novaAba"; onActivated: arquivos.novaAba("") }
    Atalho { acao: "fecharAba"; onActivated: arquivos.fecharAba(arquivos.abaAtual) }
    Atalho { acao: "proximaAba"; onActivated: arquivos.abaAtual = (arquivos.abaAtual + 1) % arquivos.abas.length }
    Atalho { acao: "abaAnterior"; onActivated: arquivos.abaAtual = (arquivos.abaAtual - 1 + arquivos.abas.length) % arquivos.abas.length }
    Atalho { acao: "novaJanela"; onActivated: arquivos.novaJanela(aba.caminho) }
    Atalho { acao: "dividir"; onActivated: arquivos.alternarDivisao() }
    Atalho { acao: "terminal"; onActivated: janela.toggleTerminal() }
    Atalho { acao: "externalTerminal"; onActivated: arquivos.abrirTerminal(janela.workingDirectory) }
    Atalho { acao: "expandTerminal"; onActivated: janela.maximizeTerminal() }
    Atalho { acao: "otherPane"; onActivated: janela.focusOther() }
    Atalho { acao: "reopenTab"; onActivated: arquivos.reopenTab() }
    Atalho { acao: "settings"; onActivated: janela.openSettings() }
    Atalho { acao: "commands"; onActivated: janela.openCommands() }
    Atalho { acao: "admin"; onActivated: janela.alternarAdmin() }
    Atalho { acao: "recarregar"; onActivated: aba.recarregar() }
    Atalho { acao: "locais"; onActivated: janela.locaisVisiveis = !janela.locaisVisiveis }
    Atalho { acao: "painelLog"; onActivated: janela.logVisivel = !janela.logVisivel }
    Atalho { acao: "ocultos"; onActivated: aba.mostrarOcultos = !aba.mostrarOcultos }
    Atalho { acao: "visaoPilhas"; onActivated: aba.visao = "pilhas" }
    Atalho { acao: "visaoLista"; onActivated: aba.visao = "lista" }
    Atalho { acao: "visaoGrade"; onActivated: aba.visao = "grade" }
    Atalho { acao: "visaoRacks"; onActivated: aba.visao = "racks" }
    Atalho { acao: "agruparTipos"; extra: (arquivos.atalhos || {}).agruparTipos ? [] : ["Ctrl+G"]; onActivated: janela.alternarAgruparTipos() }
    Atalho { acao: "novaPasta"; onActivated: janela.novaPasta() }
    Atalho { acao: "zoomMais"; extra: ["Ctrl+=", "Ctrl+Shift+="]; onActivated: janela.zoom(1) }
    Atalho { acao: "zoomMenos"; onActivated: janela.zoom(-1) }
    Atalho { acao: "zoomPadrao"; onActivated: janela.zoom(0) }
    Shortcut { sequence: "F1"; enabled: !janela.modalAberto && !terminal.terminalFocused; onActivated: janela.abrirAtalhos() }
    Shortcut {
        sequence: "F6"; enabled: !janela.modalAberto && !terminal.terminalFocused
        onActivated: {
            if (locais.focado) barra.focarBusca()
            else if (barra.buscaFocada) janela.focarArea()
            else if (janela.locaisVisiveis) locais.focar()
            else barra.focarBusca()
        }
    }
    Shortcut { sequence: "Left"; enabled: previa.aberto; onActivated: janela.vizinhoPrevia(-1) }
    Shortcut { sequence: "Right"; enabled: previa.aberto; onActivated: janela.vizinhoPrevia(1) }
    Shortcut { sequence: "1"; enabled: previa.aberto; onActivated: previa.zoom = 1 }
    Shortcut { sequence: "Space"; enabled: previa.aberto; onActivated: previa.espaco() }

    DenReveal {
        id: conteudo
        compositorManaged: opcoes.hyprland
        anchors.fill: parent
        enabled: !closing
        onDismissed: { janela.exitReady = true; janela.close() }

        Rectangle { anchors.fill: parent; color: Tema.base }
        Repeater {
            model: Tema.desktop ? 0 : Math.ceil(conteudo.width / 64)
            Rectangle { required property int index; x: index * 64; width: 1; height: conteudo.height; color: Tema.alfa(Tema.linha, 0.18) }
        }

        DsCabecalho { id: cabecalho; width: parent.width }
        BarraAbas { id: abas; y: cabecalho.height + 4; width: parent.width }
        BarraComando { id: barra; y: abas.y + abas.height + 2; width: parent.width; z: 20 }
        MouseArea {
            anchors.fill: parent
            z: 19
            visible: barra.filtrosAbertos
            onPressed: barra.fecharFiltros()
        }

        Item {
            id: meio
            y: barra.y + barra.height + 4
            width: parent.width
            height: Math.max(0, rodape.y - y - 4 - terminalDrawer.height)
            visible: height > 1
            clip: true
            readonly property real available: rodape.y - y - 4
            property real placeExtent: janela.locaisVisiveis ? 1 : 0
            property real detailExtent: janela.logVisivel ? 1 : 0
            Behavior on placeExtent { NumberAnimation { duration: Tema.panelTime; easing.type: Easing.OutCubic } }
            Behavior on detailExtent { NumberAnimation { duration: Tema.panelTime; easing.type: Easing.OutCubic } }

            Locais {
                id: locais
                x: (Tema.desktop ? 8 : 0) - (width + 8) * (1 - meio.placeExtent)
                width: 210
                opacity: meio.placeExtent
                height: parent.height
                visible: meio.placeExtent > 0
                enabled: janela.locaisVisiveis
                clip: true
            }

            Item {
                id: areaVisao
                x: 8 + Math.round(meio.placeExtent * (locais.width + (Tema.desktop ? 8 : 0)))
                width: parent.width - x - 8 - (janela.logGaveta ? 0 : Math.round(meio.detailExtent * (log.width + 8)))
                height: parent.height
                property real open: janela.dividido ? 1 : 0
                readonly property real limit: Math.min(0.5, 245 / Math.max(1, width - 8))
                readonly property real fraction: Math.max(limit, Math.min(1 - limit, prefsUi.splitRatio))
                readonly property int rightWidth: Math.round((width - 8) * (1 - fraction))
                Behavior on open { NumberAnimation { duration: Tema.panelTime; easing.type: Easing.InOutCubic } }
                PainelVisao {
                    id: painelE
                    lado: "esquerdo"
                    width: parent.width - Math.round(parent.open * (parent.rightWidth + 8))
                    height: parent.height
                    aba: arquivos.painelEsquerdo || arquivos.aba
                    dividido: janela.dividido
                    ativo: !janela.dividido || arquivos.ladoAtivo !== "direito"
                }
                Item {
                    x: painelE.width + 8
                    width: Math.max(0, areaVisao.width - x)
                    height: parent.height
                    clip: areaVisao.open < 1
                    visible: areaVisao.open > 0
                    enabled: janela.dividido
                    opacity: areaVisao.open
                    PainelVisao {
                        id: painelD
                        lado: "direito"
                        width: areaVisao.rightWidth
                        height: parent.height
                        aba: janela.dividido ? arquivos.painelDireito : null
                        dividido: janela.dividido
                        ativo: janela.dividido && arquivos.ladoAtivo === "direito"
                    }
                }
                MouseArea {
                    id: divider
                    visible: janela.dividido && Tema.desktop
                    x: painelE.width - 2
                    height: parent.height; width: 12; hoverEnabled: true
                    cursorShape: Qt.SplitHCursor
                    onDoubleClicked: prefsUi.splitRatio = 0.5
                    onPositionChanged: e => {
                        if (pressed) prefsUi.splitRatio = Math.min(1 - areaVisao.limit,
                            Math.max(areaVisao.limit, (x + e.x - 4) / (areaVisao.width - 8)))
                    }
                    Rectangle {
                        anchors.centerIn: parent; width: 2
                        height: divider.pressed ? parent.height : divider.containsMouse ? 90 : 38
                        color: divider.containsMouse ? Tema.destaque : Tema.linhaMarca
                        Behavior on height { NumberAnimation { duration: Tema.rapido } }
                    }
                }
            }
            Connections { target: arquivos; function onAbasMudou() { Qt.callLater(janela.focarArea) } }

            MouseArea {
                anchors.fill: parent
                z: 4
                visible: janela.logGaveta && janela.logVisivel
                onPressed: janela.logVisivel = false
            }
            Item {
                id: log
                width: Tema.desktop ? Math.max(310, Math.min(380, Math.floor(parent.width * 0.245))) : 310
                height: parent.height
                x: parent.width - (width + 8) * meio.detailExtent
                visible: meio.detailExtent > 0
                opacity: meio.detailExtent
                enabled: janela.logVisivel
                clip: true
                z: janela.logGaveta ? 5 : 0
                DenFrame { tone: Tema.secundaria; focusLight: janela.logGaveta ? 0.65 : 0.18 }
                Chanfro { visible: !Tema.desktop; anchors.fill: parent; corte: Tema.chanfroG; preenchimento: janela.logGaveta ? Tema.elevado : Tema.alfa(Tema.painel, 0.35); borda: Tema.alfa(Tema.destaque, 0.3) }
                PainelLog {
                    id: painelLog
                    x: 14; y: 10; width: parent.width - 28; height: Math.max(0, parent.height - 20)
                    dados: janela.dadosLog
                    extra: janela.extraLog
                    carregando: !!janela.aba && janela.aba.carregando && !janela.aba.atualizacao
                }
            }
        }

        Item {
            id: terminalDrawer
            x: 8; width: parent.width - 16; y: rodape.y - height - 4
            property real open: janela.terminalOpen ? 1 : 0
            property real large: janela.terminalMaximized ? 1 : 0
            readonly property real normal: Math.min(Math.max(148, prefsUi.terminalHeight), meio.available - 156)
            readonly property real targetHeight: Math.round(normal + (meio.available - normal) * large)
            height: Math.round(open * targetHeight)
            visible: open > 0
            enabled: janela.terminalOpen
            clip: open < 1
            Behavior on open { NumberAnimation { duration: Tema.panelTime; easing.type: Easing.OutCubic } }
            Behavior on large { NumberAnimation { duration: Tema.panelTime; easing.type: Easing.InOutCubic } }
            TerminalPanel {
                id: terminal
                toggleShortcut: janela.at("terminal")
                maximizeShortcut: janela.at("expandTerminal")
                y: 5; width: parent.width; height: parent.targetHeight - 5
                expanded: janela.terminalOpen
                maximized: janela.terminalMaximized
                directory: janela.workingDirectory
                fontSize: arquivos.profile.terminalFont || 13
                wheelSpeed: arquivos.profile.scrollSpeed || 1
                onHideRequested: janela.hideTerminal()
                onToggleMaximized: janela.maximizeTerminal()
                onHeightRequested: pixels => {
                    janela.terminalMaximized = false
                    prefsUi.terminalHeight = Math.max(148, Math.min(meio.available - 156, pixels + 5))
                }
            }
        }

        DsRodape {
            id: rodape
            width: parent.width
            anchors.bottom: parent.bottom
            onAbrirFila: janela.abrirFila()
        }
        Varredura { id: varredura; anchors.fill: parent }

        Column {
            id: avisos
            z: 60
            anchors.right: parent.right; anchors.rightMargin: 16
            anchors.bottom: rodape.top; anchors.bottomMargin: 10
            spacing: 6
            ListModel { id: avisosAtivos }
            function mostrar(n, t, chave, desfazer) {
                if (chave) {
                    for (let i = avisosAtivos.count - 1; i >= 0; --i)
                        if (avisosAtivos.get(i).chave === chave) avisosAtivos.remove(i)
                }
                if (avisosAtivos.count >= 4) avisosAtivos.remove(0)
                avisosAtivos.append({ n: n, t: t, chave: chave || "", desfazer: !!desfazer })
            }
            Repeater {
                model: avisosAtivos
                Item {
                    id: av
                    required property int index
                    required property var model
                    property bool leaving: false
                    property bool ready: false
                    Component.onCompleted: ready = true
                    opacity: ready && !leaving ? 1 : 0
                    transform: Translate { x: Tema.full ? (1 - av.opacity) * 30 : 0 }
                    Behavior on opacity { NumberAnimation { duration: Tema.rapido; easing.type: Easing.OutCubic } }
                    onOpacityChanged: if (leaving && opacity === 0 && index >= 0) avisosAtivos.remove(index)
                    width: Math.min(460, tx.implicitWidth + 36 + (bDesf.visible ? bDesf.width + 10 : 0)); height: 32
                    readonly property color cor: model.n === "erro" || model.n === "aviso" ? Tema.alerta : model.n === "ok" ? Tema.sucesso : Tema.secundaria
                    Timer { interval: av.model.desfazer ? 7000 : 4000; running: !hvA.hovered && !av.leaving; onTriggered: av.leaving = true }
                    HoverHandler { id: hvA }
                    Chanfro { anchors.fill: parent; corte: 6; preenchimento: Tema.elevado; borda: av.cor }
                    Rectangle { x: 0; y: 7; width: 3; height: 18; color: av.cor }
                    Text { textFormat: Text.PlainText; id: tx; x: 14; width: Math.min(implicitWidth, 400); anchors.verticalCenter: parent.verticalCenter; text: av.model.t; elide: Text.ElideRight; font.family: Tema.fTexto; font.pixelSize: 12; color: Tema.texto }
                    Botao {
                        id: bDesf
                        visible: av.model.desfazer && !!(arquivos.desfazerInfo || {}).pode
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                        text: Ds.t("aviso.desfazer"); tipo: "sutil"; tamanho: 10
                        onClicado: { av.leaving = true; Ds.janela.desfazer() }
                    }
                }
            }
        }

        MenuContexto { id: menu; editor: menuEditor }
        MenuEditor { id: menuEditor; onAbertoChanged: if (!aberto) janela.focarArea() }
        ExplorerSettings { id: preferences; onAbertoChanged: if (!aberto) janela.focarArea() }
        BrowserSettings { id: browserPrefs; onAbertoChanged: if (!aberto) janela.focarArea() }
        IconPicker { id: iconChooser; onAbertoChanged: if (!aberto) janela.focarArea() }
        CommandPalette { id: commands; onAbertoChanged: if (!aberto) janela.focarArea() }
        Modal {
            id: endShell
            titulo: "Close the terminal?"
            codigo: "TERMINAL"
            cor: Tema.alerta
            focoInicial: "cancelar"
            onCancelado: { fechar(); if (!janela.terminalOpen) janela.toggleTerminal(); else terminal.focusTerminal() }
            Leitura { width: parent.width; text: "A command is still running. Closing Fyzen will end the terminal session and may interrupt that command." }
            acoes: [
                Botao { text: "Keep open"; onClicado: endShell.cancelado() },
                Botao { text: "End session and close"; cor: Tema.alerta; tipo: "primario"; onClicado: { janela.allowShellClose = true; endShell.fechar(); janela.close() } }
            ]
        }
        ModalPrevia { id: previa; onVizinho: (d) => janela.vizinhoPrevia(d); onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalPropriedades { id: props; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalConfirmar { id: confirmar; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalConflito { id: conflito; z: 55 }
        ModalFila { id: fila; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalDisco { id: disco; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalEntrada { id: entrada; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalRenomearLote { id: lote; onAbertoChanged: if (!aberto) janela.focarArea() }
        ArchiveDialog { id: archive; onAbertoChanged: if (!aberto) { stopPreview(); janela.focarArea() } }
        ModalPropVarias { id: propVarias; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalApps { id: apps; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalPosse { id: posse; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalAcesso { id: acesso; onAbertoChanged: if (!aberto) janela.focarArea() }
        ModalAtalhos { id: atalhosTela; onAbertoChanged: if (!aberto) janela.focarArea() }
    }

    property var dadosLog: null
    property string extraLog: ""
    property string _pastaPedida: ""
    function atualizarLog() {
        const d = aba ? lerLog(aba.selecionados) : null
        // What the panel is about, so a refresh of the same thing stays calm.
        if (d) d.alvo = JSON.stringify([aba.caminho, aba.selecionados, !aba.qtdSelecionados && visao && visao.grupoAtual ? visao.grupoAtual.id : ""])
        if (!d || !dadosLog || d.alvo !== dadosLog.alvo) extraLog = ""
        if (JSON.stringify(d) !== JSON.stringify(dadosLog)) dadosLog = d
    }
    function lerLog(s) {
        if (s.length > 1) {
            const d = arquivos.detalhesSelecao(s)
            return { linhas: [{ rotulo: Ds.t("log.selecao"), valor: d.quantidade + " · " + d.tamanhoTexto }].concat(d.linhas || []), codigo: aba.codigo,
                     meta: aba.ehLixeira ? null : { caminhos: s, tags: [], avaliacao: 0, comentario: "" } }
        }
        if (s.length === 1) {
            let d = arquivos.detalhes(s[0])
            const k = aba.indiceDe(s[0]), it = k >= 0 ? aba.item(k) : {}
            if (!aba.ehLixeira) d.meta = { caminhos: [s[0]], tags: it.tags || [], avaliacao: it.avaliacao || 0, comentario: it.comentario || "" }
            if (d.ehPasta) { _pastaPedida = s[0]; arquivos.propriedades(s[0]) }
            return d
        }
        if (visao && visao.grupoAtual) {
            const g = visao.grupoAtual
            return { codigo: g.codigo.replace(/_.*/, "") + "00", linhas: [{ rotulo: "GROUP", valor: g.rotulo }, { rotulo: "ITEMS", valor: String(g.quantidade) }, { rotulo: "SIZE", valor: g.tamanhoTexto }] }
        }
        if (aba.ehLixeira || aba.ehRecentes || aba.modoBusca) return null
        let d = arquivos.detalhes(aba.caminho)
        d.linhas = [{ rotulo: Ds.t("log.pastaAtual"), valor: aba.contagem || "" }].concat(d.linhas || [])
        return d
    }
    Timer { id: atrasoLog; interval: 40; onTriggered: janela.atualizarLog() }
    Connections { target: janela.aba; function onSelecaoMudou() { atrasoLog.restart() } function onCarregou() { atrasoLog.restart() } }
    Connections { target: janela.visao; ignoreUnknownSignals: true; function onGrupoAtualChanged() { atrasoLog.restart() } }
    Connections {
        target: arquivos
        function onPropriedadesProntas(c, mapa) { if (c === janela._pastaPedida) janela.extraLog = ("TOTAL ") + (mapa.tamanhoRecursivoTexto || mapa.tamanhoTexto || "") }
        function onAbasMudou() { atrasoLog.restart() }
    }

}
