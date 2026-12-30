pragma Singleton
import QtQuick
import "../components"

// The backend catalog takes precedence over built-in English UI strings.
QtObject {
    id: d
    property var catalogo: ({})
    property var janela: null

    // Qt Wayland can send both deltas and label both devices as a touchpad.
    // Wheel steps have no gesture phase. Prefer pixels for a real gesture
    // (including its momentum), or if the device only provided pixels.
    function usePixelDelta(event) {
        return (event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0)
            && (event.phase !== Qt.NoScrollPhase || (!event.angleDelta.x && !event.angleDelta.y))
    }

    function t(k, a) {
        let s = catalogo && catalogo[k] !== undefined ? catalogo[k] : (_en[k] !== undefined ? _en[k] : k)
        if (a) for (const n in a) s = s.split("{" + n + "}").join(a[n])
        return s
    }

    function tipoDe(it) {
        if (!it) return ""
        if (it.ehPasta) return t("tipo.pasta")
        const r = t("tipo." + (it.grupo || "outro")), nome = it.nome || "", p = nome.lastIndexOf(".")
        return p > 0 && nome.length - p <= 6 ? r + " · " + nome.slice(p + 1).toUpperCase() : r
    }
    // A name that is only partly known yet, for files being written on screen.
    function decifrar(texto, parte) {
        if (parte >= 1 || !Tema.full || !Tema.hologram) return texto
        const passo = Math.floor(parte * 26), n = Math.floor(texto.length * passo / 26)
        let s = texto.slice(0, n)
        for (let i = n; i < texto.length; i++) s += texto[i] === " " ? " " : "0123456789ABCDEF"[(i * 7 + passo * 11 + texto.charCodeAt(i)) % 16]
        return s
    }

    function linhasDe(d) {
        if (!d || !d.linhas) return []
        const rt = t("det.tipo")
        return d.linhas.map(l => l.rotulo === rt && d.mime !== undefined ? { rotulo: l.rotulo, valor: tipoDe(d) } : l)
    }

    readonly property var _nomesTecla: ({
        [Qt.Key_Delete]: "Del", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "Space",
        [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right", [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down",
        [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "PgUp", [Qt.Key_PageDown]: "PgDown",
        [Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab", [Qt.Key_Backspace]: "Backspace", [Qt.Key_Insert]: "Ins",
        [Qt.Key_Plus]: "+", [Qt.Key_Minus]: "-", [Qt.Key_Equal]: "=", [Qt.Key_Escape]: "Esc", [Qt.Key_Menu]: "Menu"
    })
    function seqDe(e) {
        const k = e.key
        if (k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_Meta || k === 0 || k === Qt.Key_unknown) return ""
        let nome = _nomesTecla[k]
        if (!nome && k >= Qt.Key_F1 && k <= Qt.Key_F35) nome = "F" + (k - Qt.Key_F1 + 1)
        if (!nome && k >= 0x20 && k <= 0x7e) nome = String.fromCharCode(k).toUpperCase()
        if (!nome) return ""
        let m = ""
        if (e.modifiers & Qt.ControlModifier) m += "Ctrl+"
        if (e.modifiers & Qt.AltModifier) m += "Alt+"
        if ((e.modifiers & Qt.ShiftModifier) && !(nome === "+" )) m += "Shift+"
        if (e.modifiers & Qt.MetaModifier) m += "Meta+"
        return m + nome
    }
    function _norm(s) {
        s = (s || "").replace(/\s+/g, "")
        const parts = s.split("+"), ult = s.endsWith("++") ? "+" : parts.pop()
        if (s.endsWith("++")) { parts.pop(); parts.pop() }
        const ord = ["Ctrl", "Alt", "Shift", "Meta"]
        const mods = ord.filter(o => parts.some(p => p.toLowerCase() === o.toLowerCase()))
        const al = { "Delete": "Del", "Enter": "Return", "Esc": "Esc", "Escape": "Esc", "PageUp": "PgUp", "PageDown": "PgDown" }
        const t = al[ult] || (ult.length === 1 ? ult.toUpperCase() : ult)
        return mods.concat([t]).join("+")
    }
    function casa(e, acao) {
        const seq = (arquivos.atalhos || {})[acao]
        if (!seq) return false
        const a = _norm(seq), b = _norm(seqDe(e))
        if (a === b) return true
        if (a === "Ctrl++") return b === "Ctrl+=" || b === "Ctrl+Shift+=" || b === "Ctrl+Shift++"
        return false
    }

    function hexDe(txt) {
        let h = 2166136261
        for (let i = 0; i < (txt || "").length; i++) { h ^= txt.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0 }
        return "0x" + (h & 0xFFFFFF).toString(16).toUpperCase().padStart(6, "0")
    }
    function barras(txt, n) {
        let h = 2166136261
        const s = String(txt || "")
        for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0 }
        let l = []
        for (let i = 0; i < n; i++) { h ^= h << 13; h ^= h >>> 17; h ^= h << 5; h >>>= 0; l.push(1 + (h % 4)) }
        return l
    }

    readonly property var _en: ({
        "apps.titulo": "Open with another application",
        "apps.padraoTitulo": "Default application for the type",
        "apps.filtrar": "filter applications…",
        "apps.lembrar": "Always use for this file type",
        "apps.definir": "Set as default",
        "apps.outro": "Other application…",
        "apps.padraoMenu": "Set default application…",
        "apps.padraoBotao": "Default app…",
        "at.titulo": "Keyboard shortcuts",
        "at.gravando": "press…",
        "at.restaurar": "Restore defaults",
        "at.fixas": "Fixed: arrows move · Shift+arrows extend · Enter opens · Backspace goes up · Tab/↑↓ in the stack panels · Esc leaves/clears · Menu opens the menu · typing jumps to the name · F1 this screen.",
        "busca.filtrar": "filter this folder…  Ctrl+I",
        "desf.nada": "Nothing to undo.",
        "desf.rotulo": "Undo",
        "disco.desmontarTitulo": "Unmount {n}?",
        "disco.ejetarTitulo": "Eject {n}?",
        "disco.desmontarTexto": "The disk mounted at {m} will be unmounted. Tabs open on it go to the home folder.",
        "disco.ejetarTexto": "The disk mounted at {m} will be unmounted and powered off, so it can be removed safely.",
        "disco.abas": "AFFECTED TABS",
        "disco.ops": "RUNNING OPERATIONS (will be interrupted)",
        "disco.nada": "No tab or operation is using this disk.",
        "disco.desmontar": "Unmount",
        "disco.ejetar": "Eject",
        "div.esquerdo": "LEFT",
        "div.direito": "RIGHT",
        "filtro.titulo": "FILTERS",
        "filtro.semTexto": "no text: filters only",
        "filtro.conteudo": "Also search inside files",
        "filtro.tipo": "TYPE",
        "filtro.data": "DATE",
        "filtro.tamanho": "SIZE",
        "filtro.tag": "TAG",
        "filtro.avaliacao": "RATING",
        "filtro.todos": "all",
        "filtro.todas": "all",
        "filtro.limpar": "Clear",
        "filtro.buscar": "Search",
        "filtro.d0": "any",
        "filtro.d1": "today",
        "filtro.d7": "7 days",
        "filtro.d30": "30 days",
        "filtro.d365": "1 year",
        "filtro.t0": "any",
        "filtro.t1": "< 1 MB",
        "filtro.t2": "1–100 MB",
        "filtro.t3": "> 100 MB",
        "lote.titulo": "Rename {n} items",
        "lote.padrao": "PATTERN ###",
        "lote.substituir": "FIND & REPLACE",
        "lote.caixa": "CASE",
        "lote.acrescentar": "PREFIX/SUFFIX",
        "lote.padraoInicial": "File ###",
        "lote.padraoRot": "PATTERN",
        "lote.inicio": "START",
        "lote.passo": "STEP",
        "lote.padraoDica": "# becomes the number (### = 001). The extension is kept.",
        "lote.buscar": "FIND",
        "lote.trocar": "REPLACE WITH",
        "lote.regex": "Regular expression",
        "lote.caixaSens": "Case sensitive",
        "lote.ext": "Include the extension",
        "lote.c.minusculas": "lowercase",
        "lote.c.maiusculas": "UPPERCASE",
        "lote.c.titulo": "Title Case",
        "lote.prefixo": "PREFIX",
        "lote.sufixo": "SUFFIX (before the extension)",
        "lote.previa": "PREVIEW",
        "lote.resumo": "{m} change · {p} with problems",
        "lote.cf.igual": "unchanged",
        "lote.cf.invalido": "invalid name",
        "lote.cf.existe": "already exists",
        "lote.cf.repetido": "duplicate",
        "lote.aplicar": "Rename {n}",
        "lote.erro": "Could not rename.",
        "menu.acoes": "Actions",
        "menu.agrupar": "Show in groups",
        "menu.copiarLado": "Copy to the other side",
        "menu.moverLado": "Move to the other side",
        "menu.copiarPara": "Copy to…",
        "menu.moverPara": "Move to…",
        "menu.dividir": "Split view",
        "menu.duplicar": "Duplicate",
        "menu.email": "Send by e-mail",
        "menu.inverter": "Invert selection",
        "menu.novaJanela": "Open in new window",
        "menu.renomearLote": "Rename {n} items…",
        "menu.selPadrao": "Select by pattern…",
        "meta.titulo": "TAGS",
        "meta.avaliacao": "RATING",
        "meta.tags": "TAGS",
        "meta.comentario": "COMMENT",
        "meta.comentarioDica": "type and press Enter",
        "meta.novaTag": "+ tag",
        "novo.menu": "Create new",
        "novo.link": "Link to…",
        "novo.linkAqui": "Create link here",
        "novo.linkTitulo": "Create link",
        "novo.linkTexto": "Path of the file or folder the link points to.",
        "novo.criar": "Create",
        "pv.titulo": "Properties of {n} items",
        "pv.misto": "(mixed)",
        "pv.itens": "CONTENTS",
        "pv.contagem": "{a} files · {p} folders",
        "pv.permDica": "Octal (644) or chmod style (u+x,go-w · a+X makes only folders executable). Links are skipped.",
        "pv.recursivo": "Also apply to folder contents",
        "pv.permInvalida": "Invalid permission.",
        "pv.grupoTitulo": "GROUP",
        "selp.titulo": "Select by pattern",
        "selp.texto": "Case-insensitive wildcards (several separated by space or ;), or a regular expression starting with re:",
        "selp.somar": "Add to the current selection",
        "selp.botao": "Select",
        "selp.feito": "{n} selected.",
        "selp.invalido": "Invalid pattern.",
        "admin.menu": "Administrator",
        "admin.ligar": "Turn on admin mode",
        "admin.desligar": "Leave admin mode",
        "admin.posse": "Take ownership…",
        "admin.abrir": "Open as administrator",
        "admin.titulo": "ADMINISTRATOR RIGHTS NEEDED",
        "admin.tituloAbrir": "THIS FOLDER IS CLOSED TO YOU",
        "admin.texto": "Your account may not do this. An administrator can, or you can make the files yours first.",
        "admin.textoAbrir": "Your account may not read this folder. Admin mode shows it as root sees it. Everything you do is done as root until you leave.",
        "admin.senha": "Your password is asked for by the desktop, not by Fyzen.",
        "admin.ficar": "Stay in admin mode afterwards",
        "admin.fazer": "Do it as administrator",
        "admin.apagar": "Delete as administrator",
        "posse.titulo": "TAKE OWNERSHIP",
        "posse.texto1": "“{n}” will belong to {u}.",
        "posse.texto": "{n} items will belong to {u}.",
        "posse.lendo": "LOOKING AT WHOSE FILES THESE ARE…",
        "posse.outros": "{o} OF {t} BELONG TO {d}",
        "posse.pelomenos": "AT LEAST {o} OF {t} BELONG TO {d}",
        "posse.suas": "ALL {t} ARE YOURS ALREADY",
        "posse.dentro": "Everything inside too",
        "posse.abrir": "Also let me read and change them",
        "posse.sistema": "“{n}” belongs to the system or to another account. Giving it away could stop this computer from working, so Fyzen leaves its owner alone.",
        "posse.botao": "Take ownership",
        "at.admin": "Turn admin mode on or off",
        "at.desfazer": "Undo",
        "at.duplicar": "Duplicate",
        "at.copiar": "Copy",
        "at.recortar": "Cut",
        "at.colar": "Paste",
        "at.selecionarTudo": "Select all",
        "at.inverterSelecao": "Invert selection",
        "at.selecionarPorPadrao": "Select by pattern",
        "at.renomear": "Rename",
        "at.lixeira": "Move to trash",
        "at.apagar": "Delete permanently",
        "at.novaPasta": "New folder",
        "at.novoArquivo": "New text file",
        "at.propriedades": "Properties",
        "at.busca": "Search",
        "at.filtro": "Filter the folder",
        "at.caminho": "Edit the path",
        "at.novaAba": "New tab",
        "at.fecharAba": "Close tab",
        "at.proximaAba": "Next tab",
        "at.abaAnterior": "Previous tab",
        "at.novaJanela": "New window",
        "at.dividir": "Split view",
        "at.terminal": "Show or hide the terminal panel",
        "at.reopenTab": "Reopen a closed tab",
        "at.commands": "Find a command or tab",
        "at.settings": "Explorer settings",
        "at.externalTerminal": "Open external terminal",
        "at.expandTerminal": "Expand or restore terminal",
        "at.otherPane": "Focus the other pane",
        "at.recarregar": "Reload",
        "at.copiarOutroLado": "Copy to the other side",
        "at.moverOutroLado": "Move to the other side",
        "at.locais": "Places panel",
        "at.painelLog": "LOG panel",
        "at.ocultos": "Show hidden",
        "at.visaoPilhas": "STACKS view",
        "at.visaoLista": "LIST view",
        "at.visaoGrade": "GRID view",
        "at.visaoRacks": "RACKS view",
        "mov.escrever": "WRITE",
        "mov.apagar": "ERASE",
        "at.zoomMais": "Zoom in",
        "at.zoomMenos": "Zoom out",
        "at.zoomPadrao": "Reset zoom",
        "at.voltar": "Back",
        "at.avancar": "Forward",
        "at.subir": "Up",
        "at.home": "Home folder",
        "at.previa": "Preview",
        "at.copiarCaminho": "Copy path",
        "visao.pilhas": "STACKS", "visao.lista": "LIST", "visao.grade": "GRID", "visao.racks": "RACKS",
        "busca.dica": "search…", "busca.varrendo": "SCANNING… {n}", "busca.resultados": "SEARCH: “{q}” · {n}",
        "busca.sair": "Esc leaves search",
        "col.nome": "NAME", "col.tipo": "TYPE", "col.tamanho": "SIZE", "col.modificado": "MODIFIED", "col.permissoes": "PERM.", "col.pasta": "FOLDER", "col.origem": "ORIGIN", "col.apagadoEm": "DELETED ON",
        "log.titulo": "LOG // DETAILS", "log.vazio": "> AWAITING SELECTION_", "log.selecao": "SELECTION", "log.pastaAtual": "CURRENT FOLDER", "lix.faixa": "{n} ITEMS IN THE TRASH", "lix.restaurar": "RESTORE SELECTION", "lix.esvaziar": "EMPTY TRASH", "dicas.lista": "F2 RENAMES · SPACE PREVIEW · CTRL+F SEARCH · F3 SPLITS · F1 SHORTCUTS", "dicas.sel": "DEL TRASH · CTRL+C COPIES · CTRL+X CUTS · F2 RENAMES · ALT+ENTER PROPERTIES", "vazio.acoes": "Ctrl+Shift+N new folder · Ctrl+V paste · drop files here", "dica.voltar": "Back · {a} · right click: history", "dica.avancar": "Forward · {a} · right click: history", "dica.subir": "Parent folder · {a}", "filtro.dica": "Search filters: type, date, size…", "aba.fechar": "Close tab · middle click", "aviso.desfazer": "UNDO", "log.carregando": "> READING FOLDER…",
        "soltar.mover": "MOVE", "soltar.copiar": "COPY", "soltar.link": "LINK", "soltar.menu": "MOVE / COPY ▾", "soltar.lixeira": "TO TRASH",
        "soltar.moverAqui": "Move here ({n})", "soltar.copiarAqui": "Copy here ({n})", "soltar.linkAqui": "Link here", "soltar.cancelar": "Cancel",
        "pilhas.agruparTipos": "GROUP TYPES", "at.agruparTipos": "Group files by type (stacks)", "dica.raiz": "FOLDER", "dica.abre": "CLICK OPENS", "dica.previa": "CLICK PREVIEWS", "dica.maisItens": "+{n} MORE", "dica.itens": "{n} ITEMS", "dica.mais": "+{n} SUBFOLDERS", "dica.abreMae": "CLICK OPENS THE FOLDER",
        "dicas.racks": "↑↓ ALONG THE AISLE · TAB PICKS A SLOT · ENTER OPENS · SPACE PREVIEW · F1 SHORTCUTS",
        "atalhos.pilhas": "←→ STACKS · TAB/↑↓ SUBFOLDERS · ENTER OPENS · SPACE PREVIEW · ESC LEAVES",
        "rod.atalhos": "F1 SHORTCUTS", "rod.itens": "{n} ITEMS", "rod.sel": "{n} SEL", "rod.livre": "FREE {v}", "rod.semOp": "QUEUE EMPTY",
        "rod.area": "CLIPBOARD: {n} ({m})", "rod.copiar": "COPY", "rod.recortar": "CUT",
        "op.rodando": "RUNNING", "op.contando": "COUNTING…", "op.conflito": "CONFLICT", "op.ok": "DONE", "op.erro": "ERROR", "op.cancelada": "CANCELED", "op.fila": "QUEUED",
        "menu.abrir": "Open", "menu.mostrarNaPasta": "Show in its folder", "menu.abrirCom": "Open with", "menu.novaAba": "Open in new tab", "menu.previa": "Preview",
        "tipo.pasta": "Folder", "tipo.imagem": "Image", "tipo.video": "Video", "tipo.audio": "Audio", "tipo.codigo": "Code",
        "tipo.documento": "Document", "tipo.compactado": "Archive", "tipo.executavel": "Executable", "tipo.outro": "File",
        "menu.recortar": "Cut", "menu.copiar": "Copy", "menu.colar": "Paste", "menu.copiarCaminho": "Copy path",
        "menu.renomear": "Rename", "menu.lixeira": "Move to trash", "menu.apagar": "Delete permanently",
        "menu.compactar": "Compress", "menu.extrairAqui": "Extract here", "menu.extrairPara": "Extract to…",
        "menu.novaPasta": "New folder", "menu.novoArquivo": "New text file", "menu.terminal": "Open terminal here", "menu.terminalFyzen": "Open built-in terminal",
        "menu.addLocal": "Add to places", "menu.remLocal": "Remove from places", "menu.propriedades": "Properties",
        "menu.restaurar": "Restore", "menu.esvaziar": "Empty trash", "menu.montar": "Mount", "menu.desmontar": "Unmount",
        "menu.selTudo": "Select all", "menu.ocultos": "Show hidden", "menu.recarregar": "Reload",
        "modal.previa": "PREVIEW // {c}", "modal.prop": "PROPERTIES // {c}", "modal.fechar": "Close", "modal.abrir": "Open",
        "prev.semPrevia": "No preview for this type.", "prev.truncado": "… (truncated at 256 KB)", "prev.dim": "{l} × {a} px",
        "prev.amostra": "CONTENTS // {n}",
        "prop.geral": "GENERAL", "prop.datas": "DATES", "prop.perm": "PERMISSIONS", "prop.disco": "DISK",
        "prop.nome": "NAME", "prop.tipo": "TYPE", "prop.local": "LOCATION", "prop.tamanho": "SIZE", "prop.conteudo": "CONTENTS",
        "prop.modificado": "MODIFIED", "prop.criado": "CREATED", "prop.acessado": "ACCESSED",
        "prop.dono": "OWNER", "prop.grupo": "GROUP", "prop.outros": "OTHERS", "prop.ler": "READ", "prop.escrever": "WRITE", "prop.executar": "EXECUTE",
        "prop.montagem": "MOUNT", "prop.livre": "{l} FREE OF {t}", "prop.aplicar": "Apply", "prop.lendo": "READING…",
        "conf.apagarTitulo": "DELETE PERMANENTLY", "conf.apagarTexto": "{n} items · {t} will be deleted without the trash. This cannot be undone.", "conf.apagarTexto1": "1 item · {t} will be deleted without the trash. This cannot be undone.",
        "conf.esvaziarTitulo": "EMPTY THE TRASH", "conf.esvaziarTexto": "{n} items in the trash will be deleted forever.", "conf.esvaziarTexto1": "1 item in the trash will be deleted forever.",
        "conf.apagar": "Delete", "conf.cancelar": "Cancel",
        "confl.titulo": "Conflict: {n}", "confl.texto": "An item with this name already exists at the destination.",
        "confl.origem": "SOURCE", "confl.destino": "DESTINATION", "confl.substituir": "Replace", "confl.mesclar": "Merge",
        "confl.pular": "Skip", "confl.renomear": "Rename", "confl.todos": "Apply to all",
        "fila.titulo": "OPERATION QUEUE", "fila.vazia": "No operations.", "fila.limpar": "Clear finished", "fila.cancelar": "Cancel",
        "ren.dica": "Enter confirms · Esc cancels", "aba.nova": "New tab",
        "vazio.pasta": "EMPTY FOLDER", "vazio.filtro": "NOTHING MATCHES “{f}”", "erro.leitura": "READ FAILURE",
        "leque.fechar": "Esc closes the fan", "leque.pagina": "{a}–{b} OF {n}",
        "local.livre": "{v} free", "local.naoMontado": "not mounted",
        "nav.voltar": "Back", "nav.avancar": "Forward", "nav.subir": "Up", "nav.caminho": "Path (Ctrl+L)",
        "nav.log": "LOG panel (Ctrl+I)", "nav.locais": "Places (F9)"
    })
}
