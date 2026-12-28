#!/usr/bin/env python3
"""Compare the original PyQt6 Datashard and Fyzen Explorer.

    python3 tests/compare.py target/debug/fyzen-explorer /path/to/cyberkde-arquivos.py

Run with an interpreter that has PyQt6. All test data, preferences, caches,
device lists, capture files and the home trash live in a temporary directory.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
import difflib
import errno
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

STATES = (
    "initial", "range", "sections", "size", "type", "date", "pattern",
    "regex", "filter", "hidden", "enter", "up", "history", "forward",
    "name-search", "content-search", "exit-search",
)

# Both launchers accept the same local script hook. Wait on model readiness,
# including asynchronous badge counts and previews, before comparing rows.
SCRIPT = """
const t = arquivos.aba
const say = (name, extra) => {
    const rows = Array.from({length:t.modelo.rowCount()}, (_,i) => t.item(i))
    console.log("TAB-SNAPSHOT " + JSON.stringify({
        name, rows, extra, groups:t.grupos, selection:t.selecionados, current:t.atual,
        breadcrumbs:t.migalhas, history:t.historico, code:t.codigo, count:t.contagem,
        size:t.tamanhoSelecao, title:t.titulo, location:t.caminho, error:t.erro,
        back:t.podeVoltar, forward:t.podeAvancar, searching:t.modoBusca,
        query:t.textoBusca, hidden:t.mostrarOcultos
    }))
}
function ready() {
    if (t.carregando || t.buscando) return false
    for (let i=0; i<t.modelo.rowCount(); i++) {
        const row=t.item(i)
        if (row.ehPasta && (row.filhos<0 || row.subpastasEstado!=="ok")) return false
    }
    return true
}
const steps = [
    () => {
        say("initial")
        t.selecionar(1,"unico")
        t.selecionar(3,"intervalo")
        say("range")
        t.agrupar=true
        say("sections")
        t.ordem="tamanho"
        t.decrescente=true
        say("size")
        t.ordem="tipo"
        say("type")
        t.ordem="data"
        say("date")
        t.ordem="nome"
        t.decrescente=false
        say("pattern", t.selecionarPorPadrao("*.TXT;*.rs",false))
        say("regex", t.selecionarPorPadrao("re:^caf",false))
        t.filtro="CAFE"
        say("filter", t.pularPara("café"))
        t.filtro=""
        t.agrupar=false
        t.mostrarOcultos=true
    },
    () => { say("hidden"); t.abrirIndice(t.indiceDe(t.caminho+"/One")) },
    () => { say("enter"); t.subir() },
    () => { say("up"); t.irHistorico(-1) },
    () => { say("history"); t.avancar() },
    () => { say("forward"); t.buscar("cafe", {grupo:"documento"}) },
    () => { say("name-search"); t.buscar("needle", {conteudo:true,tamanhoMin:3}) },
    () => { say("content-search"); t.sairBusca() },
    () => { say("exit-search") }
]
function advance() {
    if (ready()) steps.shift()()
    if (steps.length) janela.depois(25, advance)
}
advance()
"""


def populate(home):
    fixture = home / "fixture"
    for folder in ("One/Sub1", "One/Sub10", "One/Sub2", "Two", "Empty"):
        (fixture / folder).mkdir(parents=True)
    (fixture / "Link").symlink_to("Two")
    (fixture / "Broken").symlink_to("missing")
    files = {
        ".hidden": b"",
        "One/.hidden": b"",
        "One/example.txt": b"the NEEDLE",
        "One/Sub2/a.txt": b"another example",
        "Two/binary.dat": b"\0needle",
        "Café #3.txt": b"test" * 256,
        "cafe10.txt": b"other",
        "main.rs": b"fn main() {}",
        "archive.tar.gz": b"",
        "a%test.svg": b'<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>',
    }
    for filename, data in files.items():
        (fixture / filename).write_bytes(data)
    try:
        file = fixture / "main.rs"
        for attr, value in (("xdg.tags", "one, two"), ("baloo.rating", "7"), ("xdg.comment", "Test")):
            os.setxattr(file, "user." + attr, value.encode())
    except OSError as exc:
        if exc.errno not in (errno.ENOTSUP, errno.EPERM):
            raise
    for index, path in enumerate(sorted(fixture.rglob("*"))):
        timestamp = 1600000000 + 67 * index
        os.utime(path, (timestamp, timestamp), follow_symlinks=False)
    return fixture


def capture(root, command, variant):
    work = root / variant
    config = work / "config"
    (config / "cyberkde").mkdir(parents=True)
    (config / "cyberkde" / "painel.json").write_text(json.dumps({"idioma": "en"}))
    (work / "runtime").mkdir(mode=0o700)
    (work / "devices.json").write_text("[]")
    environment = dict(
        os.environ, HOME=str(root / "home"), XDG_CONFIG_HOME=str(config),
        XDG_RUNTIME_DIR=str(work / "runtime"), XDG_DATA_HOME=str(work / "data"),
        XDG_CACHE_HOME=str(work / "cache"), XDG_STATE_HOME=str(work / "state"),
        DBUS_SESSION_BUS_ADDRESS="unix:path=" + str(work / "no-session"),
        QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
        QT_FORCE_STDERR_LOGGING="1", QT_LOGGING_RULES="qml.debug=true",
        CYBERKDE_ARQUIVOS_DISPOSITIVOS=str(work / "devices.json"),
        CYBERKDE_ARQUIVOS_LIXEIRAS="home", PYTHONDONTWRITEBYTECODE="1",
    )
    reference = variant == "python"
    if not reference:
        environment["FYZEN_DEVICES"] = str(work / "devices.json")
        environment["FYZEN_TRASH"] = "home"
    flags = (["--sem-dbus", "--captura", work / "window.png", "--espera", "3300", "--roteiro"]
             if reference else ["--no-dbus", "--capture", work / "window.png", "--wait", "3300", "--script"])
    proc = subprocess.run(
        [*command, *flags, root / "drive.js", root / "home/fixture"],
        env=environment, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        cwd=work, encoding="utf-8", timeout=25,
    )
    output = proc.stdout.splitlines()
    snapshots = [json.loads(line.split("TAB-SNAPSHOT ", 1)[1])
                 for line in output if "TAB-SNAPSHOT " in line]
    seen = tuple(state["name"] for state in snapshots)
    if proc.returncode or seen != STATES:
        log = "\n".join(line for line in output if "TAB-SNAPSHOT " not in line)
        raise RuntimeError(f"{variant} exit {proc.returncode}, received {seen}\n{log}")
    return snapshots


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path, nargs="?")
    parser.add_argument("reference", type=Path)
    args = parser.parse_args()
    if args.binary is None:
        finder = Path(__file__).with_name("find-binary.sh")
        args.binary = Path(subprocess.check_output(["bash", finder], text=True).strip())
    with tempfile.TemporaryDirectory(prefix="fyzen-explorer-compare-") as folder:
        root = Path(folder).resolve()
        populate(root / "home")
        (root / "drive.js").write_text(SCRIPT)
        commands = {"python": [sys.executable, "-B", args.reference.resolve()],
                    "rust": [args.binary.resolve(), "--cyberkde"]}
        with ThreadPoolExecutor(max_workers=2) as pool:
            jobs = {label: pool.submit(capture, root, cmd, label) for label, cmd in commands.items()}
            reference = jobs["python"].result()
            rust = jobs["rust"].result()
        for a, b in zip(reference, rust, strict=True):
            if a != b:
                def lines(item):
                    return json.dumps(item, sort_keys=True, indent=2, ensure_ascii=False).splitlines()
                diff = difflib.unified_diff(lines(a), lines(b), "python", "rust", lineterm="")
                sys.exit(f"{a['name']} differed\n" + "\n".join(diff))
        print(f"Matched {len(rust)} states, {sum(len(s['rows']) for s in rust)} model rows")


if __name__ == "__main__":
    main()
