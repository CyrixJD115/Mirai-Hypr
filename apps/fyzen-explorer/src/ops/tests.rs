//! Exercise the real queue, including confirmation and conflict round trips.
//! Trash is injected per test. No test enumerates the user's XDG trash.
use super::*;
use tempfile::{TempDir, tempdir};

fn fixture() -> (TempDir, Ops) {
    let d = tempdir().unwrap();
    let mut ops = Ops::default();
    ops.trash = Trash {
        home: d.path().join("house/Trash"),
        local_only: true,
    };
    (d, ops)
}
fn call(ops: &mut Ops, method: &str, args: Value) -> Value {
    ops.call(method, &args).unwrap().unwrap()
}
fn complete(ops: &mut Ops, state: &str) -> Value {
    let start = Instant::now();
    let mut events = vec![];
    loop {
        events.extend(ops.poll());
        if ops.active.is_none() {
            break;
        }
        assert!(
            start.elapsed() < Duration::from_secs(10),
            "queue stalled: {events:?}"
        );
        thread::sleep(Duration::from_millis(3))
    }
    let last = ops.history.back().unwrap();
    assert_eq!(last["estado"], state, "events: {events:?}");
    assert!(
        events
            .iter()
            .any(|e| e[0] == "operacaoTerminou" && e[1] == last["id"] && e[2] == state)
    );
    assert!(events.iter().any(|e| e[0] == "operations" && e[2] == false));
    last.clone()
}
fn run(ops: &mut Ops, method: &str, args: Value) -> Value {
    let id = call(ops, method, args);
    assert!(id.as_u64().is_some_and(|n| n > 0), "{method} rejected {id}");
    complete(ops, "ok")
}
fn conflict(ops: &mut Ops) -> Value {
    let start = Instant::now();
    loop {
        ops.poll();
        let row = &ops.active.as_ref().unwrap().status;
        if row["estado"] == "conflito" {
            return row.clone();
        }
        assert!(start.elapsed() < Duration::from_secs(5));
        thread::sleep(Duration::from_millis(2));
    }
}
#[test]
fn create_rename_link_and_undo() {
    let (d, mut ops) = fixture();
    let dir = d.path();
    let path = call(&mut ops, "novoArquivo", json!([dir, ""]));
    let p = dir.join("New file.txt");
    assert_eq!(path, json!(p));
    assert_eq!(
        call(&mut ops, "novoArquivo", json!([dir, ""])),
        json!(dir.join("New file (2).txt"))
    );
    assert_eq!(
        call(&mut ops, "novaPasta", json!([dir, "folder"])),
        json!(dir.join("folder"))
    );
    assert!(dir.join("folder").is_dir());
    assert!(
        ops.call("novaPasta", &json!([dir, "../outside"]))
            .unwrap()
            .is_err()
    );
    for name in ["", ".", "..", "a/b", "foo\0bar", "New file (2).txt"] {
        assert_ne!(call(&mut ops, "renomear", json!([p, name])), "");
        assert!(p.is_file());
    }
    assert_eq!(call(&mut ops, "renomear", json!([p, "README"])), "");
    assert!(!p.exists());
    run(&mut ops, "desfazer", json!([]));
    assert!(p.exists());
    let link = call(&mut ops, "novoLink", json!([p, dir, "Alias"]));
    assert_eq!(fs::read_link(strval(&link)).unwrap(), p);
    run(&mut ops, "desfazer", json!([]));
    assert!(p.is_file());
    assert!(!dir.join("Alias").exists());
    assert_eq!(ops.trash.paths().len(), 1);
}
#[test]
fn free_preserves_tar_extensions_and_hidden_names() {
    let (d, _) = fixture();
    for (before, after) in [
        (".bashrc", ".bashrc (2)"),
        ("abc (9).tar.gz", "abc (10).tar.gz"),
        ("img.png", "img (2).png"),
    ] {
        let path = d.path().join(before);
        symlink("absent", &path).unwrap();
        assert_eq!(free(&path), d.path().join(after));
    }
}
#[test]
fn copy_tree_undo_duplicate_and_protect_new_content() {
    let (d, mut ops) = fixture();
    let src = d.path().join("src");
    let dst = d.path().join("dst");
    fs::create_dir(&src).unwrap();
    fs::create_dir(&dst).unwrap();
    let data = vec![57_u8; 2 * 1024 * 1024 + 1];
    fs::write(src.join("big.bin"), &data).unwrap();
    symlink("big.bin", src.join("ref")).unwrap();
    symlink("missing", src.join("broken")).unwrap();
    let report = run(&mut ops, "copiar", json!([[src], dst]));
    assert_eq!(report["feitos"], 4);
    assert_eq!(report["total"], 4);
    assert_eq!(report["progresso"], 1.);
    assert_eq!(report["criados"], json!([dst.join("src")]));
    assert_eq!(fs::read(dst.join("src/big.bin")).unwrap(), data);
    assert_eq!(
        fs::read_link(dst.join("src/ref")).unwrap(),
        Path::new("big.bin")
    );
    assert!(dst.join("src/broken").is_symlink());
    run(&mut ops, "desfazer", json!([]));
    assert!(!dst.join("src").exists());
    assert!(src.join("big.bin").exists());
    let file = src.join("big.bin");
    run(&mut ops, "duplicar", json!([[file]]));
    let copy = src.join("big (2).bin");
    fs::write(&copy, "edited").unwrap();
    File::options()
        .write(true)
        .open(&copy)
        .unwrap()
        .set_modified(std::time::UNIX_EPOCH)
        .unwrap();
    call(&mut ops, "desfazer", json!([]));
    complete(&mut ops, "erro");
    assert_eq!(fs::read_to_string(copy).unwrap(), "edited");
}
#[test]
fn same_filesystem_move_and_occupied_undo() {
    let (d, mut ops) = fixture();
    let src = d.path().join("x");
    let dst = d.path().join("out");
    fs::write(&src, "A").unwrap();
    fs::create_dir(&dst).unwrap();
    let inode = src.metadata().unwrap().ino();
    run(&mut ops, "mover", json!([[src], dst]));
    assert!(!src.exists());
    assert_eq!(dst.join("x").metadata().unwrap().ino(), inode);
    fs::write(&src, "B").unwrap();
    run(&mut ops, "desfazer", json!([]));
    assert_eq!(fs::read_to_string(&src).unwrap(), "B");
    assert_eq!(fs::read_to_string(d.path().join("x (2)")).unwrap(), "A");
}
#[test]
fn conflict_responses_and_cancel_queued_job() {
    for action in ["pular", "renomear", "substituir", "cancelar"] {
        let (d, mut ops) = fixture();
        let src = d.path().join("x");
        let dst = d.path().join("dst");
        fs::create_dir(&dst).unwrap();
        fs::write(&src, "one").unwrap();
        fs::write(dst.join("x"), "two").unwrap();
        let id = call(&mut ops, "copiar", json!([[src], dst]));
        let second = call(&mut ops, "duplicar", json!([[src]]));
        let row = conflict(&mut ops);
        assert_eq!(row["conflito"]["nome"], "x");
        assert_eq!(row["conflito"]["destinoCompleto"], json!(dst.join("x")));
        call(&mut ops, "cancelar", json!([second]));
        if action == "cancelar" {
            call(&mut ops, "cancelar", json!([id]));
            complete(&mut ops, "cancelada");
        } else {
            call(&mut ops, "resolverConflito", json!([id, action, false]));
            complete(&mut ops, "ok");
        }
        assert_eq!(
            fs::read_to_string(dst.join("x")).unwrap(),
            if action == "substituir" { "one" } else { "two" }
        );
        assert_eq!(dst.join("x (2)").is_file(), action == "renomear");
        assert!(!d.path().join("x (2)").exists());
        assert_eq!(ops.history.len(), 2);
        call(&mut ops, "limparConcluidas", json!([]));
        assert!(ops.history.is_empty());
    }
}
#[test]
fn merge_never_follows_destination_links_and_skip_retains_source() {
    let (d, mut ops) = fixture();
    let src = d.path().join("src");
    let dst = d.path().join("dst");
    let other = d.path().join("other");
    fs::create_dir_all(src.join("linked")).unwrap();
    fs::create_dir_all(dst.join("src")).unwrap();
    fs::create_dir(&other).unwrap();
    fs::write(src.join("linked/new"), "A").unwrap();
    fs::write(other.join("new"), "B").unwrap();
    symlink(&other, dst.join("src/linked")).unwrap();
    let id = call(&mut ops, "mover", json!([[src], dst]));
    conflict(&mut ops);
    call(
        &mut ops,
        "resolverConflito",
        json!([id, "substituir", false]),
    );
    conflict(&mut ops);
    call(&mut ops, "resolverConflito", json!([id, "pular", false]));
    complete(&mut ops, "erro");
    assert!(src.join("linked/new").is_file());
    let id = call(&mut ops, "copiar", json!([[src], dst]));
    conflict(&mut ops);
    call(
        &mut ops,
        "resolverConflito",
        json!([id, "substituir", true]),
    );
    complete(&mut ops, "ok");
    assert_eq!(fs::read_to_string(dst.join("src/linked/new")).unwrap(), "A");
    assert_eq!(fs::read_to_string(other.join("new")).unwrap(), "B");
}
#[test]
fn recursive_copy_via_symlink_rejected() {
    let (d, mut ops) = fixture();
    let src = d.path().join("src");
    let dst = d.path().join("alias");
    fs::create_dir_all(src.join("inner")).unwrap();
    symlink(src.join("inner"), &dst).unwrap();
    call(&mut ops, "copiar", json!([[src], dst]));
    complete(&mut ops, "erro");
    assert!(!dst.join("src").exists());
}
#[test]
fn trash_roundtrip_encoded_path_and_collision() {
    let (d, mut ops) = fixture();
    let p = d.path().join("Résumé 100% #1\n.txt");
    fs::write(&p, "original").unwrap();
    run(&mut ops, "lixeira", json!([[p]]));
    let trash = ops.trash.paths().pop().unwrap();
    let ticket = ops.trash.bins()[0].ticket(&trash);
    let body = fs::read_to_string(&ticket).unwrap();
    assert!(
        body.contains("%20")
            && body.contains("%25")
            && body.contains("%0A")
            && body.contains("DeletionDate=")
    );
    assert_eq!(call(&mut ops, "lixeira", json!([[trash]])), -1);
    assert_eq!(call(&mut ops, "restaurar", json!([[p]])), -1);
    fs::write(&p, "other").unwrap();
    run(&mut ops, "restaurar", json!([[trash]]));
    assert_eq!(fs::read_to_string(&p).unwrap(), "other");
    assert_eq!(fs::read_to_string(free_name_two(&p)).unwrap(), "original");
    assert!(!ticket.exists());
    run(&mut ops, "desfazer", json!([]));
    assert_eq!(ops.trash.paths().len(), 1);
    fn free_name_two(p: &Path) -> PathBuf {
        p.with_file_name("Résumé 100% #1\n (2).txt")
    }
}
#[test]
fn trash_undo_and_confirmation_bound_to_snapshot() {
    let (d, mut ops) = fixture();
    let a = d.path().join("a");
    let b = d.path().join("b");
    fs::write(&a, "a").unwrap();
    fs::write(&b, "b").unwrap();
    run(&mut ops, "lixeira", json!([[a]]));
    run(&mut ops, "desfazer", json!([]));
    assert!(a.exists());
    run(&mut ops, "lixeira", json!([[a]]));
    let ticket = call(&mut ops, "prepararEsvaziar", json!([]));
    assert_eq!(ticket["quantidade"], 1);
    run(&mut ops, "lixeira", json!([[b]]));
    run(&mut ops, "esvaziarLixeira", json!([ticket["ficha"]]));
    let items = ops.trash.paths();
    assert_eq!(items.len(), 1);
    assert_eq!(fs::read_to_string(&items[0]).unwrap(), "b");
    assert_eq!(
        call(&mut ops, "esvaziarLixeira", json!([ticket["ficha"]])),
        -1
    );
}
#[test]
fn permanent_delete_requires_unexpired_matching_token() {
    let (d, mut ops) = fixture();
    let path = d.path().join("file");
    fs::write(&path, "test").unwrap();
    assert_eq!(call(&mut ops, "apagarPermanentemente", json!([path])), -1);
    let ticket = call(&mut ops, "prepararApagar", json!([[path]]));
    assert_eq!(ticket["tamanhoTexto"], "4 B");
    assert_eq!(
        call(&mut ops, "esvaziarLixeira", json!([ticket["ficha"]])),
        -1
    );
    let old = call(&mut ops, "prepararApagar", json!([[path]]));
    ops.tickets.get_mut(strval(&old["ficha"])).unwrap().created -= Duration::from_secs(61);
    assert_eq!(
        call(&mut ops, "apagarPermanentemente", json!([old["ficha"]])),
        -1
    );
    let ticket = call(&mut ops, "prepararApagar", json!([[path]]));
    fs::rename(&path, d.path().join("was")).unwrap();
    fs::write(&path, "new").unwrap();
    call(&mut ops, "apagarPermanentemente", json!([ticket["ficha"]]));
    complete(&mut ops, "erro");
    assert!(path.exists());
    let ticket = call(&mut ops, "prepararApagar", json!([[path]]));
    run(&mut ops, "apagarPermanentemente", json!([ticket["ficha"]]));
    assert!(!path.exists());
    assert_eq!(
        call(&mut ops, "apagarPermanentemente", json!([ticket["ficha"]])),
        -1
    );
    assert_eq!(call(&mut ops, "desfazer", json!([])), -1);
}
#[test]
fn batch_preview_modes_and_collision_detection() {
    let (d, _) = fixture();
    let inputs = [d.path().join("Owl.tar.gz"), d.path().join("Fox.jpg")];
    for (rule, a, b) in [
        (
            json!({"modo":"padrao","padrao":"Wild ###","inicio":4,"passo":2}),
            "Wild 004.tar.gz",
            "Wild 006.jpg",
        ),
        (
            json!({"modo":"acrescentar","prefixo":"@","sufixo":"!"}),
            "@Owl!.tar.gz",
            "@Fox!.jpg",
        ),
        (
            json!({"modo":"caixa","caixa":"maiusculas","extensao":true}),
            "OWL.TAR.GZ",
            "FOX.JPG",
        ),
        (
            json!({"modo":"substituir","buscar":"o","trocar":"Ω"}),
            "Ωwl.tar.gz",
            "FΩx.jpg",
        ),
        (
            json!({"modo":"substituir","buscar":"^(.)(.+)$","trocar":"\\2-\\1","regex":true}),
            "wl-O.tar.gz",
            "ox-F.jpg",
        ),
    ] {
        let rows = batch::preview(&inputs, &rule);
        assert_eq!(rows[0]["novo"], a);
        assert_eq!(rows[1]["novo"], b);
    }
    let r = batch::preview(
        &inputs,
        &json!({"modo":"substituir","regex":true,"buscar":"["}),
    );
    assert_eq!(r[0]["conflito"], "invalido");
    let r = batch::preview(
        &inputs,
        &json!({"modo":"substituir","regex":true,"buscar":"^.+$","extensao":true,"trocar":"one"}),
    );
    assert_eq!(r[1]["conflito"], "repetido");
}
#[test]
fn overlapping_batch_rename_and_undo() {
    let (d, mut ops) = fixture();
    let p = |n| d.path().join(format!("a{n}"));
    fs::write(p(1), "A").unwrap();
    fs::write(p(2), "B").unwrap();
    run(
        &mut ops,
        "renomearLote",
        json!([[p(1),p(2)],{"modo":"padrao","padrao":"a#","inicio":2}]),
    );
    assert_eq!(fs::read_to_string(p(2)).unwrap(), "A");
    assert_eq!(fs::read_to_string(p(3)).unwrap(), "B");
    run(&mut ops, "desfazer", json!([]));
    assert_eq!(fs::read_to_string(p(1)).unwrap(), "A");
    assert_eq!(fs::read_to_string(p(2)).unwrap(), "B");
    assert_eq!(fs::read_dir(d.path()).unwrap().count(), 2);
}
#[test]
fn symbolic_permissions_recursive_and_undo() {
    assert_eq!(
        metadata::apply_mode(0o664, "u+x,go-w,a+X", false),
        Some(0o755)
    );
    assert_eq!(metadata::apply_mode(0o644, "a+X", false), Some(0o644));
    assert_eq!(metadata::apply_mode(0o644, "a+X", true), Some(0o755));
    assert_eq!(
        metadata::apply_mode(0o777, "u=rw,g=r,o=", false),
        Some(0o640)
    );
    for bad in ["999", "", "a+z", "rwx", "x+r", "u+x,"] {
        assert_eq!(metadata::apply_mode(0o600, bad, false), None)
    }
    let (d, mut ops) = fixture();
    let dir = d.path().join("dir");
    fs::create_dir(&dir).unwrap();
    let p = dir.join("file");
    fs::write(&p, "").unwrap();
    let other = d.path().join("outside");
    fs::write(&other, "").unwrap();
    symlink(&other, dir.join("link")).unwrap();
    let mode = |p: &Path| p.metadata().unwrap().mode() & 0o777;
    let before = mode(&p);
    let safe = mode(&other);
    run(
        &mut ops,
        "alterarPermissoesLote",
        json!([[dir], "0700", true]),
    );
    assert_eq!(mode(&p), 0o700);
    assert_eq!(mode(&other), safe);
    run(&mut ops, "desfazer", json!([]));
    assert_eq!(mode(&p), before);
    assert_eq!(call(&mut ops, "alterarPermissoes", json!([p, "600"])), "");
    assert_eq!(mode(&p), 0o600);
    assert_eq!(
        call(&mut ops, "alterarGrupo", json!([[p], "invalid/group"])),
        tr("erro.grupo")
    );
}
#[test]
fn baloo_metadata_and_undo() {
    let (d, mut ops) = fixture();
    let p = d.path().join("file");
    fs::write(&p, "").unwrap();
    if xattr::set(&p, "user.test", b"1").is_err() {
        return;
    }
    assert_eq!(
        call(
            &mut ops,
            "definirTags",
            json!([[p], ["foo", "bar", "foo", " baz,root "]])
        ),
        ""
    );
    assert_eq!(call(&mut ops, "removerTag", json!([[p], "foo"])), "");
    assert_eq!(call(&mut ops, "adicionarTag", json!([[p], "α"])), "");
    assert_eq!(call(&mut ops, "definirAvaliacao", json!([[p], 99])), "");
    assert_eq!(call(&mut ops, "definirComentario", json!([[p], "wow"])), "");
    let attr = |k: &str| {
        xattr::get(&p, k)
            .unwrap()
            .map(|v| String::from_utf8(v).unwrap())
    };
    assert_eq!(attr("user.xdg.tags").as_deref(), Some("bar,baz root,α"));
    assert_eq!(attr("user.baloo.rating").as_deref(), Some("10"));
    assert_eq!(attr("user.xdg.comment").as_deref(), Some("wow"));
    run(&mut ops, "desfazer", json!([]));
    assert_eq!(attr("user.xdg.comment"), None);
    assert_eq!(attr("user.xdg.tags").as_deref(), Some("bar,baz root,α"));
}
#[test]
fn archive_roundtrip_and_existing_destination_collision() {
    if compactadores()["zip"] != true {
        return;
    }
    for (fmt, ext) in [("zip", "zip"), ("7z", "7z"), ("targz", "tar.gz")] {
        let (d, mut ops) = fixture();
        let p = d.path().join("- file #β");
        fs::write(&p, "sample").unwrap();
        let output = d.path().join(format!("bundle.{ext}"));
        run(&mut ops, "compactar", json!([[p], output, fmt]));
        run(&mut ops, "extrair", json!([output, ""]));
        assert_eq!(
            fs::read_to_string(d.path().join("bundle/- file #β")).unwrap(),
            "sample"
        );
        run(&mut ops, "extrair", json!([output, d.path()]));
        assert_eq!(
            fs::read_to_string(d.path().join("- file #β (2)")).unwrap(),
            "sample"
        );
    }
}
#[test]
fn bad_archive_preserves_destination() {
    let (d, mut ops) = fixture();
    let p = d.path().join("x.zip");
    fs::write(&p, b"\x00\x01\x03broken archive").unwrap();
    call(&mut ops, "extrair", json!([p, ""]));
    complete(&mut ops, "erro");
    assert!(p.exists());
    assert_eq!(fs::read_dir(d.path()).unwrap().count(), 1);
}

#[test]
fn replaced_while_confirmation_pending_is_not_overwritten() {
    let (d, mut ops) = fixture();
    let p = d.path().join("x");
    let dir = d.path().join("destination");
    fs::create_dir(&dir).unwrap();
    fs::write(&p, "src").unwrap();
    fs::write(dir.join("x"), "first").unwrap();
    let id = call(&mut ops, "mover", json!([[p], dir]));
    conflict(&mut ops);
    fs::rename(dir.join("x"), dir.join("previous")).unwrap();
    fs::write(dir.join("x"), "new").unwrap();
    call(
        &mut ops,
        "resolverConflito",
        json!([id, "substituir", true]),
    );
    complete(&mut ops, "erro");
    assert_eq!(fs::read_to_string(&p).unwrap(), "src");
    assert_eq!(fs::read_to_string(dir.join("x")).unwrap(), "new");
    assert_eq!(fs::read_to_string(dir.join("previous")).unwrap(), "first");
}
#[test]
fn changing_source_or_destination_during_merge_keeps_source() {
    for action in ["new file", "source edit", "destination edit", "close"] {
        let (d, mut ops) = fixture();
        let src = d.path().join("src");
        let dst = d.path().join("dst");
        fs::create_dir_all(src.join("a")).unwrap();
        fs::create_dir_all(dst.join("src")).unwrap();
        fs::write(src.join("a/one"), "source").unwrap();
        fs::write(src.join("b"), "B").unwrap();
        fs::write(dst.join("src/b"), "old").unwrap();
        let id = call(&mut ops, "mover", json!([[src], dst]));
        conflict(&mut ops);
        call(
            &mut ops,
            "resolverConflito",
            json!([id, "substituir", false]),
        );
        let row = conflict(&mut ops);
        assert_eq!(row["conflito"]["nome"], "b");
        assert_eq!(fs::read_to_string(dst.join("src/a/one")).unwrap(), "source");
        match action {
            "new file" => fs::write(src.join("a/added"), "late").unwrap(),
            "source edit" => fs::write(src.join("a/one"), "changed source").unwrap(),
            "destination edit" => fs::write(dst.join("src/a/one"), "changed target").unwrap(),
            _ => {}
        }
        if action == "close" {
            drop(ops)
        } else {
            call(&mut ops, "resolverConflito", json!([id, "renomear", false]));
            complete(&mut ops, "erro");
        }
        assert!(src.join("b").exists());
        assert!(src.join("a/one").exists());
        if action == "new file" {
            assert!(src.join("a/added").exists())
        }
    }
}
#[test]
fn cross_device_move_and_undo_preserve_non_utf8_children() {
    use std::os::unix::ffi::OsStrExt;
    let (d, mut ops) = fixture();
    let Ok(other) = tempfile::tempdir_in("/dev/shm") else {
        return;
    };
    if d.path().metadata().unwrap().dev() == other.path().metadata().unwrap().dev() {
        return;
    }
    let src = d.path().join("tree");
    let dst = other.path().join("tree");
    let raw = std::ffi::OsStr::from_bytes(b"file-\xff");
    fs::create_dir(&src).unwrap();
    fs::write(src.join(raw), "payload").unwrap();
    symlink(raw, src.join("alias")).unwrap();
    run(&mut ops, "mover", json!([[src], other.path()]));
    assert!(!src.exists());
    assert_eq!(fs::read_to_string(dst.join(raw)).unwrap(), "payload");
    assert_eq!(fs::read_link(dst.join("alias")).unwrap(), Path::new(raw));
    run(&mut ops, "desfazer", json!([]));
    assert!(!dst.exists());
    assert_eq!(fs::read_to_string(src.join(raw)).unwrap(), "payload");
    assert_eq!(fs::read_link(src.join("alias")).unwrap(), Path::new(raw));
}
#[test]
fn nested_non_utf8_conflict_keeps_both_names() {
    use std::os::unix::ffi::OsStrExt;
    let (d, mut ops) = fixture();
    let src = d.path().join("src");
    let dst = d.path().join("out");
    let raw = std::ffi::OsStr::from_bytes(b"file-\xff");
    let renamed = std::ffi::OsStr::from_bytes(b"file-\xff (2)");
    fs::create_dir(&src).unwrap();
    fs::create_dir_all(dst.join("src")).unwrap();
    fs::write(src.join(raw), "new").unwrap();
    fs::write(dst.join("src").join(raw), "old").unwrap();
    let id = call(&mut ops, "copiar", json!([[src], dst]));
    conflict(&mut ops);
    call(
        &mut ops,
        "resolverConflito",
        json!([id, "substituir", false]),
    );
    conflict(&mut ops);
    call(&mut ops, "resolverConflito", json!([id, "renomear", false]));
    complete(&mut ops, "ok");
    assert_eq!(
        fs::read_to_string(dst.join("src").join(raw)).unwrap(),
        "old"
    );
    assert_eq!(
        fs::read_to_string(dst.join("src").join(renamed)).unwrap(),
        "new"
    );
}

/// Optional differential test against an independent CyberKDE checkout.
/// FYZEN_REFERENCE must point to its app/arquivos directory. Python is
/// used only by this test, never by the packaged application or its build.
#[test]
#[ignore = "requires FYZEN_REFERENCE and Python + PyQt6"]
fn python_reference_operations() {
    let reference = std::env::var("FYZEN_REFERENCE").expect("set FYZEN_REFERENCE");
    let dir = tempdir().unwrap();
    let fixture = dir.path();
    let output=std::process::Command::new("python3")
        .args(["-B","-c",r#"
from nucleo import lote, operacoes, itens
import json, os, sys
directory=sys.argv[1]
names=["Owl.tar.gz","Fox.txt",".bashrc","2 (3).jpg","UPPER.TAR.XZ","00","fílé 图.gif","hello.world.js","two words","nested.tar.tar.xz","file.",".a.b","-option","single"," space .txt","Straße.txt"]
paths=[os.path.join(directory,name) for name in names]
for path in paths:
    with open(path,"xb"): pass
rules=[
    {"modo":"padrao","padrao":"name ##","inicio":-3,"passo":2},
    {"modo":"padrao","padrao":"T ##-###","inicio":9,"passo":1},
    {"modo":"padrao","padrao":"basename"},
    {"modo":"padrao","padrao":"Bad/Name"},
    {"modo":"padrao","padrao":"same #","passo":0},
    {"modo":"substituir","buscar":"o","trocar":"Q"},
    {"modo":"substituir","buscar":"^(.)(.+)$","trocar":r"\2-\1","regex":True},
    {"modo":"substituir","buscar":"^.+$","trocar":"Fox.txt","regex":True,"extensao":True},
    {"modo":"substituir","buscar":"[","trocar":"B","regex":True},
    {"modo":"substituir","buscar":".","trocar":"_","extensao":True},
    {"modo":"caixa","caixa":"maiusculas"},
    {"modo":"caixa","caixa":"minusculas","extensao":True},
    {"modo":"caixa","caixa":"titulo"},
    {"modo":"acrescentar","prefixo":"pre-","sufixo":"!"},
]
modes=[]
for mode in [0,0o10,0o111,0o222,0o644,0o777,0o1000,0o4755,0o6777,0o7777]:
    for rule in ["644","0700","u+rw","a+X","go-w","u=rwx,g=rx,o=","g+s","a+t","+x","a=rw","u+x,go-w,a+X","ug-s,o-t"]:
        for directory_flag in (False,True):
            modes.append([mode,rule,directory_flag,operacoes.aplicar_modo(mode,rule,directory_flag)])
print(json.dumps({"paths":paths,"modes":modes,"names":[itens.nome_livre(directory,n) for n in names],
                  "batch":[[rule,lote.previa(paths,rule)] for rule in rules]}))
"#])
        .arg(fixture).current_dir(reference).output().unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let expected: Value = serde_json::from_slice(&output.stdout).unwrap();
    let files = paths(&expected["paths"]);
    for (i, p) in files.iter().enumerate() {
        assert_eq!(name(&free(p)), expected["names"][i]);
    }
    for case in expected["modes"].as_array().unwrap() {
        let value = metadata::apply_mode(
            case[0].as_u64().unwrap() as u32,
            strval(&case[1]),
            case[2] == true,
        );
        assert_eq!(json!(value), case[3], "mode: {case}");
    }
    for case in expected["batch"].as_array().unwrap() {
        let result = batch::preview(&files, &case[0]);
        for i in 0..files.len() {
            assert_eq!(result[i], case[1][i], "rule: {}", case[0])
        }
    }
}

#[test]
fn unsafe_archive_paths_do_not_escape_staging() {
    if compactadores()["extrair"] != true {
        return;
    }
    let (d, mut ops) = fixture();
    let p = d.path().join("unsafe.tar");
    fs::write(d.path().join("file"), "payload").unwrap();
    let result = std::process::Command::new("bsdtar")
        .current_dir(d.path())
        .args(["-cf", "unsafe.tar", "-s", "|file|../outside|", "file"])
        .status()
        .unwrap();
    assert!(result.success());
    call(&mut ops, "extrair", json!([p, ""]));
    complete(&mut ops, "erro");
    assert!(!d.path().join("outside").exists());
    assert!(!d.path().join("unsafe").exists());
    assert_eq!(fs::read_dir(d.path()).unwrap().count(), 2);
}
#[test]
fn failed_trash_keeps_source_and_never_follows_a_symlink_bin() {
    let (d, mut ops) = fixture();
    let p = d.path().join("file");
    let decoy = d.path().join("decoy");
    fs::write(&p, "payload").unwrap();
    fs::create_dir(&decoy).unwrap();
    fs::create_dir_all(ops.trash.home.parent().unwrap()).unwrap();
    symlink(&decoy, &ops.trash.home).unwrap();
    call(&mut ops, "lixeira", json!([[p]]));
    complete(&mut ops, "erro");
    assert_eq!(fs::read_to_string(p).unwrap(), "payload");
    assert_eq!(fs::read_dir(decoy).unwrap().count(), 0);
    assert!(ops.trash.paths().is_empty());
}

#[test]
fn archive_formats_listing_levels_and_named_extraction() {
    if compactadores()["zip"] != true {
        return;
    }
    for (fmt, ext, level) in [
        ("zip", "zip", "fast"),
        ("7z", "7z", "small"),
        ("targz", "tar.gz", "small"),
        ("tarxz", "tar.xz", "fast"),
        ("tarzst", "tar.zst", "small"),
        ("tar", "tar", "normal"),
    ] {
        let (d, mut ops) = fixture();
        let p = d.path().join("β Ω.txt");
        let tree = d.path().join("@tree");
        fs::create_dir(&tree).unwrap();
        fs::write(tree.join("hello.txt"), "world").unwrap();
        fs::write(&p, "sample").unwrap();
        let output = d.path().join(format!("package.{ext}"));
        run(
            &mut ops,
            "compactar",
            json!([[p, tree], output, fmt, level]),
        );
        let preview = call(&mut ops, "archiveContents", json!([output]));
        let members = preview["entries"].as_array().unwrap();
        assert_eq!(members.len(), 3, "{preview}");
        assert!(
            members
                .iter()
                .any(|m| m["path"] == "β Ω.txt" && m["kind"] == "file")
        );
        assert!(members.iter().any(|m| m["path"] == "@tree/hello.txt"));
        assert_eq!(preview["truncated"], false);
        let target = d.path().join("restored");
        fs::create_dir(&target).unwrap();
        run(&mut ops, "extrair", json!([output, target, "named"]));
        assert_eq!(
            fs::read_to_string(d.path().join("restored (2)/@tree/hello.txt")).unwrap(),
            "world"
        );
        assert_eq!(fs::read_dir(&target).unwrap().count(), 0);
        run(&mut ops, "desfazer", json!([]));
        assert!(!d.path().join("restored (2)").exists());
        assert!(target.exists());
    }
}

#[test]
fn archive_rejects_escaping_links_keeps_existing_data_and_cleans_staging() {
    if compactadores()["zip"] != true {
        return;
    }
    let (d, mut ops) = fixture();
    let root = d.path().join("root");
    let safe = d.path().join("safe");
    fs::create_dir(&root).unwrap();
    fs::create_dir(&safe).unwrap();
    fs::write(safe.join("existing"), "unchanged").unwrap();
    fs::write(root.join("sample"), "sample").unwrap();
    symlink("../../outside", root.join("escape")).unwrap();
    let output = d.path().join("bad.zip");
    run(&mut ops, "compactar", json!([[root], output, "zip"]));
    call(&mut ops, "extrair", json!([output, safe, "direct"]));
    complete(&mut ops, "erro");
    assert_eq!(fs::read_dir(&safe).unwrap().count(), 1);
    assert_eq!(
        fs::read_to_string(safe.join("existing")).unwrap(),
        "unchanged"
    );
    assert!(!d.path().join("outside").exists());
    assert_eq!(
        call(
            &mut ops,
            "compactar",
            json!([[root, "../bad"], output, "zip"])
        ),
        -1
    );
    assert_eq!(
        call(&mut ops, "compactar", json!([[root], output, "extrair"])),
        -1
    );
    assert!(archive::contents(&root).is_err());
}

#[test]
fn archive_empty_directory_and_duplicate_destinations() {
    if compactadores()["zip"] != true {
        return;
    }
    let (d, mut ops) = fixture();
    let root = d.path().join("folder");
    fs::create_dir(&root).unwrap();
    let output = d.path().join("Archive.zip");
    fs::write(&output, "original").unwrap();
    run(&mut ops, "compactar", json!([[root], output, "zip"]));
    let numbered = d.path().join("Archive (2).zip");
    assert_eq!(fs::read_to_string(&output).unwrap(), "original");
    assert!(numbered.is_file());
    run(&mut ops, "extrair", json!([numbered, d.path(), "direct"]));
    assert!(d.path().join("folder (2)").is_dir());
    assert!(root.is_dir());
    assert!(archive::contents(&output).is_err());
}
#[test]
fn erasing_a_folder_reports_what_is_gone_and_stays_inside() {
    let (d, mut ops) = fixture();
    let (dir, outside) = (d.path().join("big"), d.path().join("outside"));
    fs::create_dir_all(&outside).unwrap();
    fs::write(outside.join("keep"), "keep").unwrap();
    for i in 0..40 {
        let sub = dir.join(format!("{i}/deep/er"));
        fs::create_dir_all(&sub).unwrap();
        for k in 0..60 {
            fs::write(sub.join(k.to_string()), "x").unwrap();
        }
        symlink(&outside, sub.join("link")).unwrap();
    }
    symlink(&outside, dir.join("link")).unwrap();
    let ticket = call(&mut ops, "prepararApagar", json!([[dir]]));
    call(&mut ops, "apagarPermanentemente", json!([ticket["ficha"]]));
    let mut parts = vec![];
    while ops.active.is_some() || !ops.pending.is_empty() {
        for e in ops.poll().iter().filter(|e| e[0] == "operations") {
            for row in e[1].as_array().unwrap() {
                let live = &row["vivo"];
                if live["apagar"] == true && live["caminho"] == json!(dir) {
                    parts.push(live["parte"].as_f64().unwrap());
                }
            }
        }
        thread::sleep(Duration::from_millis(1));
    }
    assert!(parts.is_sorted() && parts.iter().all(|p| (0. ..=1.).contains(p)));
    let last = ops.history.back().unwrap();
    assert_eq!(last["estado"], "ok", "{last}");
    assert!(last["vivo"].is_null());
    assert!(!exists(&dir));
    assert_eq!(fs::read_to_string(outside.join("keep")).unwrap(), "keep");
}

fn refused(ops: &mut Ops) -> Vec<Value> {
    let start = Instant::now();
    let mut events = vec![];
    loop {
        events.extend(ops.poll());
        if ops.active.is_none() {
            break events.into_iter().filter(|e| e[0] == "negado").collect();
        }
        assert!(start.elapsed() < Duration::from_secs(5));
        thread::sleep(Duration::from_millis(3));
    }
}
#[test]
fn what_is_refused_can_be_done_over() {
    if nix::unistd::geteuid().is_root() {
        return;
    }
    let (d, mut ops) = fixture();
    let closed = d.path().join("closed");
    let mine = d.path().join("mine");
    fs::create_dir_all(closed.join("inside")).unwrap();
    fs::write(closed.join("inside/file"), "x").unwrap();
    fs::write(&mine, "y").unwrap();
    let mode = |p: &Path, m| fs::set_permissions(p, fs::Permissions::from_mode(m)).unwrap();
    mode(&closed, 0o555);

    // Only the part that was refused, and with no ticket in it.
    let ticket = call(&mut ops, "prepararApagar", json!([[closed, mine]]));
    call(&mut ops, "apagarPermanentemente", json!([ticket["ficha"]]));
    assert_eq!(refused(&mut ops), [json!(["negado", "apagar", [[closed]]])]);
    assert!(!mine.exists() && closed.join("inside").exists());

    fs::write(&mine, "y").unwrap();
    call(&mut ops, "copiar", json!([[mine], closed]));
    assert_eq!(
        refused(&mut ops),
        [json!(["negado", "copiar", [[mine], closed]])]
    );
    // Quick changes report it too, next to their own answer.
    let folder = json!([closed, "new"]);
    assert!(ops.call("novaPasta", &folder).unwrap().is_err());
    assert_eq!(refused(&mut ops), [json!(["negado", "novaPasta", folder])]);
    let name = json!([closed.join("inside"), "other"]);
    assert_ne!(call(&mut ops, "renomear", name.clone()), "");
    assert_eq!(refused(&mut ops), [json!(["negado", "renomear", name])]);
    // Other failures are nothing an administrator could help with.
    assert_ne!(
        call(&mut ops, "renomear", json!([d.path().join("no"), "x"])),
        ""
    );
    assert!(refused(&mut ops).is_empty());
    mode(&closed, 0o755);
}
#[test]
fn ownership_of_own_files_opens_them_and_undoes() {
    let (d, mut ops) = fixture();
    let dir = d.path().join("dir");
    fs::create_dir(&dir).unwrap();
    let (file, tool) = (dir.join("file"), dir.join("tool"));
    for (p, mode) in [(&file, 0o040), (&tool, 0o4555)] {
        fs::write(p, "").unwrap();
        fs::set_permissions(p, fs::Permissions::from_mode(mode)).unwrap();
    }
    let mode = |p: &Path| p.metadata().unwrap().mode() & 0o7777;
    run(&mut ops, "assumirPosse", json!([[dir], false, true]));
    assert_eq!(mode(&file), 0o040, "not without what is inside");
    run(&mut ops, "assumirPosse", json!([[dir], true, true]));
    assert_eq!((mode(&file), mode(&tool)), (0o640, 0o755));
    run(&mut ops, "desfazer", json!([]));
    assert_eq!((mode(&file), mode(&tool)), (0o040, 0o4555));
}
#[test]
fn the_system_keeps_its_owner() {
    for p in [
        "/etc",
        "/etc/sudoers",
        "/usr/bin/sudo",
        "/bin/sh",
        "/home",
        "/mnt",
        "/run/media",
        "/run/media/someone",
        "/var/lib/pacman",
        "/boot",
    ] {
        assert!(owner::protected(Path::new(p)), "{p}");
    }
    let (d, _) = fixture();
    symlink("/etc", d.path().join("innocent")).unwrap();
    assert!(owner::protected(&d.path().join("innocent/passwd")));
    // The link itself may change hands.
    assert!(!owner::protected(&d.path().join("innocent")));
    for p in [
        "/mnt/drive",
        "/run/media/someone/USB",
        "/srv/files",
        "/opt/game",
    ] {
        assert!(!owner::protected(Path::new(p)), "{p}");
    }
}
