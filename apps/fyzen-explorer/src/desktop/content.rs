use super::*;
use nix::unistd::{Gid, Group, Uid, User};
use std::{
    collections::{BinaryHeap, HashSet},
    io::{self, Read},
    os::unix::fs::{MetadataExt, OpenOptionsExt},
};
use walkdir::WalkDir;

fn owner(st: &fs::Metadata) -> (String, String) {
    let user = User::from_uid(Uid::from_raw(st.uid()))
        .ok()
        .flatten()
        .map(|u| u.name)
        .unwrap_or_else(|| st.uid().to_string());
    let group = Group::from_gid(Gid::from_raw(st.gid()))
        .ok()
        .flatten()
        .map(|g| g.name)
        .unwrap_or_else(|| st.gid().to_string());
    (user, group)
}

fn row(label: &str, value: impl ToString) -> Value {
    json!({"rotulo":label,"valor":value.to_string()})
}

fn grouped_digits(n: u64) -> String {
    let s = n.to_string();
    let mut result = String::new();
    for (i, c) in s.chars().enumerate() {
        if i != 0 && (s.len() - i).is_multiple_of(3) {
            result.push(' ');
        }
        result.push(c);
    }
    result
}

pub(super) fn details(path: &str, cached: &Value) -> Value {
    let t = |key| tr(key);
    let item = if cached["caminho"] == path && cached["nome"].is_string() {
        cached.clone()
    } else if let Ok(item) = items::read(path) {
        item
    } else {
        return json!({"nome":name(path),"caminho":path,"codigo":"0x000000","ehPasta":false,
            "mime":"","tipo":"","icone":"dialog-error","iconeUrl":"image://icone/dialog-error",
            "miniatura":"","tamanho":-1,"tamanhoTexto":"","modificadoTexto":"","grupo":"outro",
            "linhas":[row(t("det.nome"),t("erro.naoExiste"))]});
    };
    let get = |key: &str| string(&item[key]);
    let (user, group) = fs::symlink_metadata(path)
        .map(|s| owner(&s))
        .unwrap_or_else(|_| ("?".into(), "?".into()));
    let mut lines = vec![
        row("FILE_ID", get("codigo")),
        row(t("det.nome"), get("nome")),
        row(t("det.tipo"), format!("{} · {}", get("mime"), get("tipo"))),
    ];
    if item["ehPasta"] == true {
        if let Some(n) = item["filhos"].as_u64() {
            lines.push(row(
                t("det.itens"),
                if n >= 999 {
                    "999+".into()
                } else {
                    n.to_string()
                },
            ));
        }
    } else {
        let bytes = grouped_digits(item["tamanho"].as_u64().unwrap_or_default());
        lines.push(row(
            t("det.tamanho"),
            format!("{} ({} B)", get("tamanhoTexto"), bytes),
        ));
    }
    lines.push(row(t("det.modificado"), get("modificadoTexto")));
    lines.push(row(
        t("det.permissoes"),
        format!("{} · {user}:{group}", get("permissoes")),
    ));
    if item["ehLink"] == true {
        lines.push(row(t("det.link"), get("alvoLink")));
    }
    if !get("origem").is_empty() {
        lines.push(row(t("det.origem"), items::brief(get("origem"))));
        lines.push(row(t("det.apagadoEm"), get("apagadoEm")));
    } else {
        lines.push(row(t("det.local"), items::brief(get("pastaPai"))));
    }
    let mut result = json!({"linhas":lines});
    for key in [
        "nome",
        "caminho",
        "codigo",
        "ehPasta",
        "mime",
        "tipo",
        "icone",
        "iconeUrl",
        "miniatura",
        "tamanho",
        "tamanhoTexto",
        "modificadoTexto",
        "grupo",
    ] {
        result[key] = item[key].clone();
    }
    result
}

#[derive(Default)]
struct Counts {
    bytes: u64,
    files: u64,
    dirs: u64,
}
impl Counts {
    fn add(&mut self, st: &fs::Metadata) {
        if st.is_dir() {
            self.dirs += 1
        } else {
            self.files += 1;
            self.bytes = self.bytes.saturating_add(st.len());
        }
    }
    // Follow only the directory explicitly being inspected. Descendant
    // symlinks (including links back to an ancestor) are never traversed.
    fn contents(&mut self, path: &str) -> Result<(), String> {
        for entry in WalkDir::new(path)
            .min_depth(1)
            .follow_links(false)
            .into_iter()
            .flatten()
        {
            if crate::cancelled() {
                return Err("Cancelled".into());
            }
            if let Ok(st) = entry.metadata() {
                self.add(&st);
            }
        }
        Ok(())
    }
}

pub(super) fn selection(paths: &[&str]) -> Value {
    let mut counts = Counts::default();
    for path in paths {
        if let Ok(st) = fs::metadata(path).or_else(|_| fs::symlink_metadata(path)) {
            counts.add(&st);
        }
    }
    let size = items::size(counts.bytes);
    json!({"quantidade":paths.len(),"pastas":counts.dirs,"arquivos":counts.files,"tamanhoTexto":size,
        "linhas":[row(tr("det.selecao"),paths.len()),row(tr("det.pastas"),counts.dirs),
                  row(tr("det.arquivos"),counts.files),row(tr("det.tamanho"),&size)]})
}

fn mode(st: &fs::Metadata) -> String {
    format!("{:03o}", st.mode() & 0o7777)
}
fn mountpoint(path: &str) -> PathBuf {
    let path = fs::canonicalize(path).unwrap_or_else(|_| PathBuf::from(path));
    fs::read_to_string("/proc/self/mountinfo")
        .unwrap_or_default()
        .lines()
        .filter_map(|line| line.split_whitespace().nth(4))
        .map(|s| {
            PathBuf::from(
                s.replace("\\040", " ")
                    .replace("\\011", "\t")
                    .replace("\\012", "\n")
                    .replace("\\134", "\\"),
            )
        })
        .filter(|mnt| path.starts_with(mnt))
        .max_by_key(|mnt| mnt.as_os_str().len())
        .unwrap_or_else(|| PathBuf::from("/"))
}

pub(super) fn properties(path: &str) -> Reply {
    let st = fs::symlink_metadata(path).map_err(|e| e.to_string())?;
    let target = fs::metadata(path).unwrap_or_else(|_| st.clone());
    let (user, group) = owner(&target);
    let mut item = items::read(path)?;
    let parent = string(&item["pastaPai"]);
    let born = target
        .created()
        .ok()
        .map(|time| {
            chrono::DateTime::<chrono::Local>::from(time)
                .format("%Y-%m-%d %H:%M")
                .to_string()
        })
        .unwrap_or_default();
    let changed = items::date(target.ctime());
    let (total, free, used) = usage(if target.is_dir() { path } else { parent })
        .map(|(t, f, u)| (items::size(t), items::size(f), u))
        .unwrap_or_default();
    let mut c = Counts::default();
    let summary = if target.is_dir() {
        c.contents(path)?;
        tr("prop.modeloConteudo")
            .replace("{arquivos}", &c.files.to_string())
            .replace("{pastas}", &c.dirs.to_string())
    } else {
        c.add(&st);
        String::new()
    };
    let size = items::size(c.bytes);
    let mut result = json!({
        "pasta":parent,"dono":user,"grupoDono":group,"modo":mode(&target),
        "modificado":item["modificadoTexto"],"acessado":items::date(target.atime()),
        "acessadoTexto":items::date(target.atime()),"alterado":changed,"criado":born,
        "criadoTexto":if born.is_empty(){&changed}else{&born},"inode":st.ino(),
        "tamanho":c.bytes,"arquivos":c.files,"pastas":c.dirs,"conteudo":summary,
        "tamanhoTexto":size,"tamanhoRecursivoTexto":size,
        "totalTexto":total,"livreTexto":free,"uso":used,
        "discoTotal":total,"discoLivre":free,"discoUso":used,"montagem":mountpoint(path)
    });
    for key in [
        "grupo",
        "nome",
        "caminho",
        "mime",
        "tipo",
        "ehPasta",
        "ehLink",
        "alvoLink",
        "permissoes",
        "modificadoTexto",
        "pastaPai",
        "local",
        "codigo",
        "gravavel",
        "tags",
        "avaliacao",
        "comentario",
    ] {
        result[key] = item[key].take();
    }
    Ok(result)
}

pub(super) fn multiple(paths: &[&str]) -> Reply {
    let mut c = Counts::default();
    let mut fields: [HashSet<String>; 4] = Default::default();
    for path in paths {
        if crate::cancelled() {
            return Err("Cancelled".into());
        }
        let Ok(st) = fs::symlink_metadata(path) else {
            continue;
        };
        let (user, group) = owner(&st);
        let mime = if st.is_dir() {
            "inode/directory".into()
        } else {
            crate::mime(path).0
        };
        for (field, value) in fields.iter_mut().zip([mode(&st), user, group, mime]) {
            field.insert(value);
        }
        c.add(&st);
        if st.is_dir() {
            c.contents(path)?;
        }
    }
    let mut result = json!({"quantidade":paths.len(),"arquivos":c.files,"pastas":c.dirs,
        "tamanho":c.bytes,"tamanhoTexto":items::size(c.bytes),"misto":{}});
    for (key, field) in ["modo", "dono", "grupoDono", "mime"]
        .into_iter()
        .zip(fields)
    {
        result["misto"][key] = json!(field.len() > 1);
        result[key] = if field.len() == 1 {
            json!(field.into_iter().next())
        } else {
            json!("")
        };
    }
    Ok(result)
}

// Keep the smallest twelve names without allocating a vector for the entire folder.
fn sample(path: &str) -> Vec<Value> {
    let mut names = BinaryHeap::new();
    for entry in fs::read_dir(path).into_iter().flatten().flatten() {
        let Some(s) = entry.file_name().to_str().map(str::to_owned) else {
            continue;
        };
        names.push((items::natural(&s), s));
        if names.len() > 12 {
            names.pop();
        }
    }
    names.into_sorted_vec().into_iter().filter_map(|(_,n)| {
        let item=items::read(Path::new(path).join(n).to_str()?).ok()?;
        Some(json!({"nome":item["nome"],"iconeUrl":item["iconeUrl"],"ehPasta":item["ehPasta"],"codigo":item["codigo"]}))
    }).collect()
}

fn language(path: &str) -> &'static str {
    match Path::new(path)
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or_default()
        .to_ascii_lowercase()
        .as_str()
    {
        "py" => "python",
        "js" => "javascript",
        "ts" => "typescript",
        "qml" => "qml",
        "sh" => "bash",
        "json" => "json",
        "rs" => "rust",
        "c" | "h" => "c",
        "cpp" | "hpp" => "cpp",
        "go" => "go",
        "java" => "java",
        "kt" => "kotlin",
        "html" => "html",
        "css" => "css",
        "md" => "markdown",
        "yml" | "yaml" => "yaml",
        "toml" => "toml",
        "xml" => "xml",
        "sql" => "sql",
        "gd" => "gdscript",
        "lua" => "lua",
        "rb" => "ruby",
        "php" => "php",
        "cs" => "csharp",
        "ini" | "conf" => "ini",
        _ => "",
    }
}
const LIMIT: usize = 256 * 1024;
fn read_prefix(path: &str) -> io::Result<Vec<u8>> {
    // A path may have been replaced with a FIFO since the last directory scan.
    let file = fs::OpenOptions::new()
        .read(true)
        .custom_flags(nix::libc::O_NONBLOCK | nix::libc::O_NOCTTY)
        .open(path)?;
    if !file.metadata()?.is_file() {
        return Err(io::Error::other("Not a regular file"));
    }
    let mut buf = Vec::new();
    file.take(LIMIT as u64 + 1).read_to_end(&mut buf)?;
    Ok(buf)
}
fn preview_bytes(path: &str, item: &Value, result: &mut Value) {
    let data = match read_prefix(path) {
        Ok(data) => data,
        Err(e) => {
            result["erro"] = json!(e.to_string());
            return;
        }
    };
    let head = &data[..data.len().min(4096)];
    let textlike = !head.is_empty()
        && !head.contains(&0)
        && std::str::from_utf8(head)
            .map(|_| true)
            .unwrap_or_else(|e| e.error_len().is_none());
    if string(&item["mime"]).starts_with("text/") || item["grupo"] == "codigo" || textlike {
        let text = String::from_utf8_lossy(&data[..data.len().min(LIMIT)]);
        let lang = language(path);
        result["tipo"] = json!(if item["grupo"] == "codigo" || !lang.is_empty() {
            "codigo"
        } else {
            "texto"
        });
        result["truncado"] = json!(data.len() > LIMIT);
        result["linguagem"] = json!(lang);
        result["linhas"] = json!(text.matches('\n').count() + 1);
        result["texto"] = json!(text);
    } else {
        result["tipo"] = json!("hex");
        // ModalPrevia expects integer bytes and formats each one in base 16.
        result["hex"] = Value::Array(
            data.chunks(16)
                .take(32)
                .enumerate()
                .map(|(i, bytes)| {
                    let ascii: String = bytes
                        .iter()
                        .map(|&b| {
                            if (32..127).contains(&b) {
                                char::from(b)
                            } else {
                                '·'
                            }
                        })
                        .collect();
                    json!({"offset":format!("{:08X}",i*16),"bytes":bytes,"ascii":ascii})
                })
                .collect(),
        );
    }
}
pub(super) fn preview(path: &str, cached: &Value) -> Value {
    let fresh;
    let item = if cached["caminho"] == path && cached["mime"].is_string() {
        cached
    } else if let Ok(value) = items::read(path) {
        fresh = value;
        &fresh
    } else {
        return json!({"tipo":"outro"});
    };
    let mime = string(&item["mime"]);
    let mut result = json!({"tipo":"outro","url":item["url"],"miniatura":item["miniatura"],"texto":"","linguagem":"",
        "truncado":false,"hex":[],"amostra":[],"largura":0,"altura":0,"linhas":0,"nome":item["nome"],"mime":mime});
    let meta = match fs::metadata(path) {
        Ok(st) => st,
        Err(e) => {
            result["erro"] = json!(format!("{path}: {e}"));
            return result;
        }
    };
    if meta.is_dir() {
        result["tipo"] = json!("pasta");
        result["amostra"] = Value::Array(sample(path));
    } else if !meta.is_file() {
        return result;
    } else if mime.starts_with("image/") {
        let (w, h) = crate::image_size(path);
        result["tipo"] = json!("imagem");
        result["largura"] = json!(w);
        result["altura"] = json!(h);
    } else if mime.starts_with("video/") {
        result["tipo"] = json!("video");
    } else if mime.starts_with("audio/") {
        result["tipo"] = json!("audio");
    } else if mime == "application/pdf" {
        result["tipo"] = json!("pdf");
    } else {
        preview_bytes(path, item, &mut result);
    }
    result
}
