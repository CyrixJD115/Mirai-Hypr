use super::*;
use std::{
    os::unix::fs::{PermissionsExt, symlink},
    process::Command,
};
use tempfile::tempdir;

fn run(action: &str, args: Value) -> Value {
    call(action, &args).unwrap().unwrap()
}

#[test]
fn aggregate_totals_and_distinct_fields() {
    let tmp = tempdir().unwrap();
    let sub = tmp.path().join("items");
    fs::create_dir(&sub).unwrap();
    fs::write(sub.join("a.txt"), b"a").unwrap();
    fs::write(sub.join("b.txt"), b"abc").unwrap();
    let single = tmp.path().join("c.txt");
    fs::write(&single, b"1234567").unwrap();
    fs::set_permissions(&single, fs::Permissions::from_mode(0o600)).unwrap();
    fs::set_permissions(&sub, fs::Permissions::from_mode(0o700)).unwrap();
    let details = run("detalhesSelecao", json!([[sub, single]]));
    assert_eq!(details["arquivos"], 1);
    assert_eq!(details["pastas"], 1);
    assert_eq!(details["tamanhoTexto"], "7 B");
    let props = run("propriedadesVarias", json!([[sub, single]]));
    assert_eq!(props["arquivos"], 3);
    assert_eq!(props["pastas"], 1);
    assert_eq!(props["tamanho"], 11);
    assert_eq!(props["quantidade"], 2);
    assert_eq!(props["misto"]["modo"], true);
    assert_eq!(props["modo"], "");
    assert_eq!(props["misto"]["dono"], false);
    assert_ne!(props["dono"], "");
    let one = run("propriedades", json!([single]));
    assert_eq!(one["modo"], "600");
    assert_eq!(one["tamanho"], 7);
    assert_eq!(one["pastaPai"], json!(tmp.path()));
    assert!(one["montagem"].as_str().is_some_and(|m| m.starts_with('/')));
    assert_ne!(one["criadoTexto"], "");
    assert_ne!(one["acessadoTexto"], "");
    assert!(!one["ehPasta"].as_bool().unwrap());
}

#[test]
fn recursive_properties_do_not_follow_symlink_cycles() {
    let tmp = tempdir().unwrap();
    fs::write(tmp.path().join("doc"), "abc").unwrap();
    let link = tmp.path().join("self");
    symlink(".", &link).unwrap();
    let props = run("propriedades", json!([tmp.path()]));
    assert_eq!(props["arquivos"], 2);
    assert_eq!(props["pastas"], 0);
    assert_eq!(props["tamanho"], 4);
    let linked = run("propriedades", json!([link]));
    assert_eq!(linked["ehLink"], true);
    assert_eq!(linked["alvoLink"], ".");
    assert_eq!(linked["tamanho"], 4);
}

#[test]
fn preview_text_and_bounded_folder_sample() {
    let tmp = tempdir().unwrap();
    let path = tmp.path().join("doc.rs");
    fs::write(&path, format!("// αβγ\n{}", "x".repeat(300_000))).unwrap();
    let preview = run("previa", json!([path]));
    assert_eq!(preview["truncado"], true);
    assert_eq!(preview["linhas"], 2);
    assert_eq!(preview["tipo"], "codigo");
    assert_eq!(preview["linguagem"], "rust");
    assert_eq!(string(&preview["texto"]).len(), 256 * 1024);
    for i in 1..=20 {
        fs::create_dir(tmp.path().join(format!("a{i}"))).unwrap();
    }
    let list = run("previa", json!([tmp.path()]));
    assert_eq!(list["tipo"], "pasta");
    let sample = list["amostra"].as_array().unwrap();
    assert_eq!(sample.len(), 12);
    assert_eq!(sample[1]["nome"], "a2");
    assert_eq!(sample[11]["nome"], "a12");
}

#[test]
fn special_files_never_block_a_preview() {
    let tmp = tempdir().unwrap();
    let pipe = tmp.path().join("pipe");
    nix::unistd::mkfifo(&pipe, nix::sys::stat::Mode::S_IRUSR).unwrap();
    assert_eq!(run("previa", json!([pipe]))["tipo"], "outro");
    assert_eq!(
        run("previa", json!([tmp.path().join("missing")]))["tipo"],
        "outro"
    );
}

#[test]
fn details_preserve_trash_metadata_and_localized_labels() {
    let tmp = tempdir().unwrap();
    let file = tmp.path().join("note.txt");
    fs::write(&file, [b'x'; 1024]).unwrap();
    let mut item = items::read(file.to_str().unwrap()).unwrap();
    item["origem"] = json!("/missing/original.txt");
    item["apagadoEm"] = json!("2025-12-25 20:25");
    let detail = run("detalhes", json!([file, item]));
    let lines = detail["linhas"].as_array().unwrap();
    assert_eq!(lines[0]["valor"], item["codigo"]);
    assert_eq!(lines[3]["valor"], "1.0 KiB (1 024 B)");
    assert_eq!(lines[6]["valor"], "/missing/original.txt");
    assert_eq!(lines[7]["rotulo"], "DELETED");
    assert_eq!(lines[1]["rotulo"], "NAME");
    let missing = run("detalhes", json!([tmp.path().join("unlinked")]));
    assert_eq!(missing["icone"], "dialog-error");
}

#[test]
fn complete_relative_absolute_hidden_utf8_and_virtual_folders() {
    let tmp = tempdir().unwrap();
    let p = tmp.path();
    for dir in ["Álpha10", "Álpha2", ".invisible", "other"] {
        fs::create_dir(p.join(dir)).unwrap();
    }
    fs::write(p.join("Álpha3"), "").unwrap();
    let results = run("completarCaminho", json!(["alpha", p]));
    assert_eq!(results.as_array().unwrap().len(), 2);
    assert_eq!(results[0]["texto"], "Álpha2/");
    assert_eq!(results[1]["nome"], "Álpha10");
    assert_eq!(run("prefixoComum", json!(["a", p])), "Álpha");
    assert_eq!(run("prefixoComum", json!([".i", p])), ".invisible/");
    assert_eq!(run("prefixoComum", json!([".", p])), ".invisible/");
    assert_eq!(run("prefixoComum", json!(["tr", p])), "trash:");
    assert_eq!(run("prefixoComum", json!(["RE", p])), "recent:");
    assert_eq!(run("prefixoComum", json!(["unmatched", p])), "unmatched");
    assert_eq!(
        run("completarCaminho", json!(["", p]))
            .as_array()
            .unwrap()
            .len(),
        3
    );
    let abs = p.join("oth");
    let url = url::Url::from_file_path(abs).unwrap().to_string();
    assert_eq!(
        run("completarCaminho", json!([url, p]))[0]["caminho"],
        json!(p.join("other"))
    );
    assert_eq!(
        run("prefixoComum", json!(["../oth", p.join("Álpha2")])),
        "../other/"
    );
    assert_eq!(
        run("tagsConhecidas", json!([["a20", "A2", "á1"]])),
        json!(["á1", "A2", "a20"])
    );
}

#[test]
fn xdg_desktop_integration() {
    // A fresh process isolates XDG variables, Qt's MIME cache and the fake disk
    // list. No desktop settings, data directories or real drives are modified.
    const KEY: &str = "FYZEN_DESKTOP_TEST_HOME";
    if env::var_os(KEY).is_some() {
        assert_xdg_fixture();
        return;
    }
    let root = tempdir().unwrap();
    let base = root.path();
    let config = base.join("config");
    let data = base.join("data");
    let system = base.join("system");
    for d in [
        "bin",
        "config",
        "data/applications",
        "data/templates",
        "data/kio/servicemenus",
        "system",
        "Bookmarks",
        "Invisible",
        "My templates",
        "Files",
        "Files/A 1",
        "Files/B",
    ] {
        fs::create_dir_all(base.join(d)).unwrap();
    }
    // A recording executable for each command. This child sees no real
    // launchers, default-app tool or e-mail client in its PATH.
    for tool in [
        "kioclient",
        "gio",
        "konsole",
        "kitty",
        "inspect",
        "xdg-mime",
        "xdg-email",
    ] {
        let path = base.join("bin").join(tool);
        fs::write(
            &path,
            format!("#!/bin/sh\nprintf '%s\\0' \"$@\" > \"$HOME/{tool}.result\"\n"),
        )
        .unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
    }
    fs::write(
        base.join("drives.json"),
        r#"[{"nome":"Sample","dispositivo":"/dev/fixture","caminho":"/example","removivel":true}]"#,
    )
    .unwrap();
    fs::write(
        config.join("user-dirs.dirs"),
        "XDG_TEMPLATES_DIR=\"$HOME/My templates\"\nXDG_DOCUMENTS_DIR=\"$HOME/Files\"\n",
    )
    .unwrap();
    fs::write(config.join("mimeapps.list"),"[Default Applications]\ntext/plain=editor.desktop;\n[Removed Associations]\ntext/plain=deleted.desktop;\n").unwrap();
    fs::write(
        data.join("applications/editor.desktop"),
        "[Desktop Entry]\nType=Application\nName=Editor\nExec=editor %f\nIcon=edit\n",
    )
    .unwrap();
    fs::write(
        data.join("applications/deleted.desktop"),
        "[Desktop Entry]\nType=Application\nName=Removed app\nExec=removed %U\n",
    )
    .unwrap();
    fs::write(
        data.join("applications/hidden.desktop"),
        "[Desktop Entry]\nType=Application\nHidden=true\nName=Hidden\nExec=hidden %U\n",
    )
    .unwrap();
    fs::write(
        data.join("applications/mimeinfo.cache"),
        "[MIME Cache]\ntext/plain=hidden.desktop;deleted.desktop;editor.desktop;\n",
    )
    .unwrap();
    symlink("/usr/share/mime", system.join("mime")).unwrap();
    fs::write(base.join("My templates/Untitled.txt"), "sample").unwrap();
    fs::write(base.join("My templates/.hidden.txt"), "sample").unwrap();
    fs::write(
        data.join("templates/office.desktop"),
        "[Desktop Entry]\nType=Link\nName=New document…\nURL=sample.odt\nIcon=office\n",
    )
    .unwrap();
    fs::write(data.join("templates/sample.odt"), "document").unwrap();
    let dir = data.join("kio/servicemenus");
    let content = "[Desktop Entry]\nType=Service\nX-KDE-ServiceTypes=KonqPopupMenu/Plugin\nMimeType=inode/directory;\nActions=inspect;\n[Desktop Action inspect]\nName=Inspect\nExec=inspect %F\n";
    for file in ["good.desktop", "untrusted.desktop"] {
        fs::write(dir.join(file), content).unwrap();
    }
    fs::set_permissions(dir.join("good.desktop"), fs::Permissions::from_mode(0o700)).unwrap();
    let url = url::Url::from_directory_path(base).unwrap();
    fs::write(data.join("user-places.xbel"),format!(r#"<!DOCTYPE xbel><xbel xmlns:bookmark="http://example.invalid/"><bookmark href="{url}Bookmarks"><title>Star</title><bookmark:icon name="fav"/></bookmark><bookmark href="{url}Invisible"><IsHidden>true</IsHidden></bookmark></xbel>"#)).unwrap();
    fs::write(data.join("recently-used.xbel"),format!(r#"<xbel><bookmark href="{url}Files/A%201" visited="2025"/><bookmark href="{url}Files/B" modified="2026"/><bookmark href="{url}Files/A%201" visited="2027"/><bookmark href="{url}missing"/><bookmark href="file://remote/"/></xbel>"#)).unwrap();
    let output = Command::new(env::current_exe().unwrap())
        .args([
            "--exact",
            "desktop::tests::xdg_desktop_integration",
            "--nocapture",
        ])
        .env(KEY, base)
        .env("PATH", base.join("bin"))
        .env_remove("TERMINAL")
        .env("FYZEN_TRASH", "home")
        .env("HOME", base)
        .env("XDG_DATA_HOME", data)
        .env("XDG_DATA_DIRS", system)
        .env("XDG_CONFIG_HOME", config)
        .env("XDG_CONFIG_DIRS", base.join("system-config"))
        .env("FYZEN_DEVICES", base.join("drives.json"))
        .output()
        .unwrap();
    assert!(
        output.status.success(),
        "{}\n{}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    );
    assert!(String::from_utf8_lossy(&output.stdout).contains("1 passed"));
}

fn assert_xdg_fixture() {
    let base = home();
    assert_eq!(env::var_os("PATH"), Some(base.join("bin").into_os_string()));
    assert_eq!(
        env::var_os("FYZEN_DEVICES"),
        Some(base.join("drives.json").into_os_string())
    );
    let services = run("servicosPara", json!([[base]]));
    assert_eq!(
        services,
        json!([{"id":"good.desktop#inspect","nome":"Inspect","icone":"","submenu":""}])
    );
    assert_eq!(run("todosApps", json!([])).as_array().unwrap().len(), 2);
    let apps = run("appsPara", json!([base.join("My templates/Untitled.txt")]));
    assert_eq!(apps.as_array().unwrap().len(), 1);
    assert_eq!(apps[0]["id"], "editor.desktop");
    assert_eq!(apps[0]["padrao"], true);
    let file = base.join("Files/example %c ' name.txt");
    fs::write(&file, "example").unwrap();
    let path = file.to_str().unwrap();
    run("abrir", json!([file]));
    run("abrirCom", json!([file, "editor.desktop"]));
    run("abrirTerminal", json!([base]));
    // Den's choice wins over what is merely installed, arguments included.
    let den = base.join("config/furarchy");
    fs::create_dir_all(&den).unwrap();
    fs::write(den.join("hypr-shell.json"), r#"{"terminal":"kitty -1"}"#).unwrap();
    assert_eq!(run("terminal", json!([])), "kitty -1");
    run("abrirTerminal", json!([base]));
    fs::write(
        den.join("hypr-shell.json"),
        r#"{"terminal":"not-installed"}"#,
    )
    .unwrap();
    assert_eq!(run("terminal", json!([])), "konsole");
    run("enviarEmail", json!([[base, file]]));
    run("executarServico", json!(["good.desktop#inspect", [base]]));
    assert_eq!(
        run("definirAppPadrao", json!(["text/plain", "editor.desktop"])),
        ""
    );
    assert_ne!(
        run(
            "definirAppPadrao",
            json!(["inode/directory", "editor.desktop"])
        ),
        ""
    );
    assert!(
        call("abrirCom", &json!([file, "../../unknown.desktop"]))
            .unwrap()
            .is_err()
    );
    assert!(
        call(
            "executarServico",
            &json!(["untrusted.desktop#inspect", [base]])
        )
        .unwrap()
        .is_err()
    );
    let editor = base.join("data/applications/editor.desktop");
    for (tool, args) in [
        ("kioclient", vec!["exec", path]),
        ("gio", vec!["launch", editor.to_str().unwrap(), path]),
        ("konsole", vec!["--workdir", base.to_str().unwrap()]),
        ("kitty", vec!["-1"]),
        ("xdg-email", vec!["--attach", path]),
        ("xdg-mime", vec!["default", "editor.desktop", "text/plain"]),
        ("inspect", vec![base.to_str().unwrap()]),
    ] {
        let expected = args.join("\0") + "\0";
        let record = base.join(format!("{tool}.result"));
        for _ in 0..100 {
            if fs::read_to_string(&record).ok().as_ref() == Some(&expected) {
                break;
            }
            std::thread::sleep(std::time::Duration::from_millis(10));
        }
        assert_eq!(fs::read_to_string(record).unwrap(), expected);
    }
    let templates = run("modelos", json!([]));
    assert_eq!(templates.as_array().unwrap().len(), 2);
    assert_eq!(templates[0]["nome"], "Untitled");
    assert_eq!(templates[0]["extensao"], ".txt");
    assert_eq!(templates[1]["nome"], "New document");
    assert_eq!(templates[1]["extensao"], ".odt");
    assert_eq!(run("prefixoComum", json!(["~/Fil", base])), "~/Files/");
    assert_eq!(
        xdg_icon(base.join("Files").to_str().unwrap()),
        "folder-documents"
    );
    let sidebar = run(
        "locais",
        json!([[base.join("Bookmarks"), base.join("Files/A 1")]]),
    );
    let places = sidebar[0]["itens"].as_array().unwrap();
    assert!(
        places
            .iter()
            .any(|p| p["nome"] == "Star" && p["icone"] == "fav")
    );
    assert!(!places.iter().any(|p| p["nome"] == "Invisible"));
    assert_eq!(places.iter().filter(|p| p["tipo"] == "favorito").count(), 1);
    assert_eq!(sidebar[2]["itens"].as_array().unwrap().len(), 2);
    assert_eq!(sidebar[2]["itens"][0]["nome"], "A 1");
    assert_eq!(sidebar[2]["itens"][1]["nome"], "B");
    assert_eq!(sidebar[1]["itens"][0]["montado"], true);
    assert_eq!(
        run("prepararDesmontar", json!(["/dev/fixture"]))["montagem"],
        "/example"
    );
    run("desmontar", json!(["/dev/fixture"]));
    assert_eq!(run("locais", json!([]))[1]["itens"][0]["montado"], false);
    run("montar", json!(["/dev/fixture"]));
    assert_eq!(
        run("locais", json!([]))[1]["itens"][0]["caminho"],
        "/example"
    );
    assert_eq!(
        run("prepararEjetar", json!(["/dev/fixture"]))["ejetar"],
        true
    );
    run("ejetar", json!(["/dev/fixture"]));
    assert_eq!(run("locais", json!([]))[1]["itens"], json!([]));
    assert!(call("montar", &json!(["/dev/fixture"])).unwrap().is_err());
}

#[test]
fn hex_rows_and_media_detection() {
    let tmp = tempdir().unwrap();
    let file = tmp.path().join("data.bin");
    let mut bytes = vec![0u8; 2048];
    bytes[1] = 0xff;
    bytes[2] = b'A';
    fs::write(&file, bytes).unwrap();
    let preview = run("previa", json!([file]));
    assert_eq!(preview["tipo"], "hex");
    assert_eq!(preview["hex"].as_array().unwrap().len(), 32);
    assert_eq!(preview["hex"][0]["bytes"][1], 255);
    assert!(string(&preview["hex"][0]["ascii"]).starts_with("··A"));
    assert_eq!(preview["hex"][1]["offset"], "00000010");
    for (ext, kind) in [("mp3", "audio"), ("mp4", "video"), ("pdf", "pdf")] {
        let path = tmp.path().join(format!("example.{ext}"));
        fs::write(&path, []).unwrap();
        assert_eq!(run("previa", json!([path]))["tipo"], kind);
    }
    let img = tmp.path().join("pixels.ppm");
    fs::write(&img, "P3\n2 1\n255\n255 0 0 0 255 0\n").unwrap();
    let preview = run("previa", json!([img]));
    assert_eq!(preview["tipo"], "imagem");
    assert_eq!(preview["largura"], 2);
    assert_eq!(preview["altura"], 1);
}
