#!/usr/bin/env python3
"""Compare whole-window PNG captures against CyberKDE on identical fixtures."""
import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops

SELECT = 'const t = arquivos.aba; const i = t.indiceDe(t.caminho + "/notes.txt"); t.selecionar(i, "unico"); '
VIEWS = {
    "stacks": ("pilhas", ""),
    "list": ("lista", ""),
    "grid": ("grade", ""),
    "grouped": ("pilhas", "arquivos.aba.agruparTipos = true"),
    "split": ("lista", 'arquivos.alternarDivisao(); arquivos.aba.visao = "grade"'),
    "preview": ("lista", SELECT + "janela.abrirPrevia()"),
    "properties": ("lista", SELECT + "janela.propriedades()"),
    "batch": ("lista", SELECT + 't.selecionarPorPadrao("*.txt", false); janela.renomear()'),
    "shortcuts": ("pilhas", "janela.abrirAtalhos()"),
    "menu": ("lista", SELECT + "janela.menuItem(i, Qt.point(390, 210))"),
    "compact": ("lista", ""),
    "accent": ("grade", SELECT),
}


def capture(args, root, case, app):
    view, script = VIEWS[case]
    work = root / (case + "-" + app)
    cfg = work / "config/cyberkde"
    cfg.mkdir(parents=True)
    (work / "runtime").mkdir(mode=0o700)
    lang = "en"
    (cfg / "painel.json").write_text(json.dumps({"idioma": lang}))
    (cfg / "efeitos").write_text("[movimento]\nnivel=minimo\n")
    if case == "accent":
        (cfg / "cor").write_text("#F0B221")
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               QT_FORCE_STDERR_LOGGING="1", PYTHONDONTWRITEBYTECODE="1",
               DBUS_SESSION_BUS_ADDRESS="unix:path=" + str(work / "absent"),
               HOME=str(root / "home"), XDG_CONFIG_HOME=str(work / "config"),
               XDG_RUNTIME_DIR=str(work / "runtime"), XDG_CACHE_HOME=str(work / "cache"),
               XDG_DATA_HOME=str(work / "data"), XDG_STATE_HOME=str(work / "state"),
               CYBERKDE_ARQUIVOS_LIXEIRAS="home",
               CYBERKDE_ARQUIVOS_DISPOSITIVOS=str(root / "devices.json"))
    command = [sys.executable, "-B", args.reference] if app == "python" else [args.binary, "--cyberkde"]
    png = args.output / f"{case}-{app}.png"
    if app == "python":
        command += ["--sem-dbus", "--visao", view, "--captura", png, "--espera"]
    else:
        env["FYZEN_DEVICES"] = str(root / "devices.json")
        env["FYZEN_TRASH"] = "home"
        view = {"pilhas": "stacks", "lista": "list", "grade": "grid"}[view]
        command += ["--no-dbus", "--view", view, "--capture", png, "--wait"]
    command.append("2200" if script else "1200")
    if case == "compact":
        command += (["--largura", "960", "--altura", "590"] if app == "python" else ["--width", "960", "--height", "590"])
    if script:
        (work / "drive.js").write_text(script)
        command += ["--roteiro" if app == "python" else "--script", work / "drive.js"]
    p = subprocess.run(command, cwd=work, env=env, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, timeout=20)
    if p.returncode or not png.is_file() or any(s in p.stdout for s in (
            "Error:", "TypeError", "ReferenceError", "roteiro:", "is not a function",
            "Cannot assign", "Unable to assign", "Binding loop", "panicked")):
        raise RuntimeError(f"{case} {app} {p.returncode}\n{p.stdout}")
    return png


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=lambda x: Path(x).resolve(), nargs="?")
    for name in ("reference", "output"):
        parser.add_argument(name, type=lambda x: Path(x).resolve())
    args = parser.parse_args()
    if args.binary is None:
        finder = Path(__file__).with_name("find-binary.sh")
        args.binary = Path(subprocess.check_output(["bash", finder], text=True).strip())
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="fyzen-explorer-visual-") as tmp:
        root = Path(tmp)
        home = root / "home"
        for name in ("Downloads", "Pictures", "Projects/client", "Projects/server", "Documents"):
            (home / name).mkdir(parents=True)
        for name in ("notes.txt", "readme.txt", "main.rs", "log 10.md", ".hidden"):
            (home / name).write_text("Example text\nNext line\n")
        (home / "image.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="48"><circle fill="red" r="16" cx="32" cy="24"/></svg>')
        (root / "devices.json").write_text('[{"nome":"Test","caminho":"/","raiz":true,"uso":0.42,"tamanho":100000000}]')
        failed = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            jobs = {(case, app): pool.submit(capture, args, root, case, app)
                    for case in VIEWS for app in ("python", "rust")}
            for case in VIEWS:
                images = [Image.open(jobs[case, app].result()).convert("RGB") for app in ("python", "rust")]
                if images[0].size != images[1].size:
                    raise AssertionError("different window sizes")
                diff = ImageChops.difference(*images)
                pixels = diff.width * diff.height
                equal = sum(n for n, rgb in diff.getcolors(pixels) if rgb == (0, 0, 0))
                # No masking. Even the clock, live disk space and animated
                # counters are included in the reported exact pixel counts.
                print(f"{case:12}  {equal}/{pixels} pixels equal  {100*equal/pixels:.4f}%")
                if equal / pixels < 0.99:
                    failed.append(case)
        if failed:
            sys.exit("Inspect visual differences in " + ", ".join(failed))


if __name__ == "__main__":
    main()
