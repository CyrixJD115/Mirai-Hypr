//! User places, local XBEL history, storage and location-bar completion.
use super::*;
use std::{
    collections::HashSet,
    os::unix::fs::MetadataExt,
    path::Component,
    process::Command,
    sync::{LazyLock, Mutex, OnceLock},
};
use url::Url;

type Folder = (PathBuf, &'static str);
fn folders() -> &'static [Folder] {
    static DIRS: OnceLock<Vec<Folder>> = OnceLock::new();
    DIRS.get_or_init(|| {
        let mut result = vec![(home(), "user-home")];
        for (dir, fallback, icon) in [
            (dirs::desktop_dir(), "Desktop", "user-desktop"),
            (dirs::document_dir(), "Documents", "folder-documents"),
            (dirs::download_dir(), "Downloads", "folder-download"),
            (dirs::audio_dir(), "Music", "folder-music"),
            (dirs::picture_dir(), "Pictures", "folder-pictures"),
            (dirs::video_dir(), "Videos", "folder-videos"),
        ] {
            let path = dir.unwrap_or_else(|| home().join(fallback));
            if !result.iter().any(|(p, _)| *p == path) {
                result.push((path, icon));
            }
        }
        result
    })
}

pub fn xdg_icon(path: &str) -> &'static str {
    folders()
        .iter()
        .find(|(p, _)| p == Path::new(path))
        .map_or("folder", |(_, icon)| *icon)
}

fn local_file(url: &str) -> Option<String> {
    let url = Url::parse(url).ok()?;
    if url.scheme() != "file" || (url.host_str().is_some() && url.host_str() != Some("localhost")) {
        return None;
    }
    let path = url
        .to_file_path()
        .ok()?
        .into_os_string()
        .into_string()
        .ok()?;
    (!path.contains('\0')).then_some(path)
}

fn bookmarks<T>(
    file: &Path,
    mut convert: impl FnMut(roxmltree::Node<'_, '_>, String) -> Option<T>,
) -> Vec<T> {
    let Ok(xml) = fs::read_to_string(file) else {
        return vec![];
    };
    // KFilePlacesModel emits an empty document type declaration. Remove
    // that exact marker while leaving entity expansion disabled.
    let xml = xml.replacen("<!DOCTYPE xbel>", "", 1);
    let Ok(doc) = roxmltree::Document::parse(&xml) else {
        return vec![];
    };
    doc.descendants()
        .filter(|node| node.has_tag_name("bookmark"))
        .filter_map(|node| {
            let path = local_file(node.attribute("href")?)?;
            convert(node, path)
        })
        .collect()
}

fn recent_from(file: &Path, limit: usize) -> Vec<String> {
    let mut list = bookmarks(file, |node, path| {
        let date = node
            .attribute("visited")
            .or_else(|| node.attribute("modified"))
            .unwrap_or_default();
        Some((date.to_string(), path))
    });
    list.sort_unstable_by(|a, b| b.cmp(a));
    let mut seen = HashSet::new();
    list.into_iter()
        .map(|(_, p)| p)
        .filter(|p| seen.insert(p.clone()) && Path::new(p).exists())
        .take(limit)
        .collect()
}

pub fn recent(limit: usize) -> Vec<String> {
    recent_from(&data().join("recently-used.xbel"), limit)
}

fn code(path: &str) -> String {
    fs::metadata(path)
        .map(|st| items::code(st.ino(), st.dev()))
        .unwrap_or_else(|_| "0x000000".into())
}

fn place(path: &str, title: &str, icon: &str, kind: &str) -> Value {
    json!({"nome":title,"caminho":path,"icone":icon,"codigo":code(path),"tipo":kind})
}

fn places(additional: &[&str]) -> Vec<Value> {
    let mut seen = HashSet::new();
    let mut result = Vec::new();
    for (folder, icon) in folders() {
        if let Some(path) = folder.to_str().filter(|_| folder.is_dir()) {
            seen.insert(path.to_string());
            result.push(place(
                path,
                if *icon == "user-home" {
                    "HOME"
                } else {
                    name(path)
                },
                icon,
                "xdg",
            ));
        }
    }
    let mut fav = bookmarks(&data().join("user-places.xbel"), |node, path| {
        if !Path::new(&path).is_dir()
            || node.descendants().any(|n| {
                n.tag_name().name().ends_with("IsHidden")
                    && n.text().is_some_and(|s| s.trim() == "true")
            })
            || !seen.insert(path.clone())
        {
            return None;
        }
        let title = node
            .children()
            .find(|n| n.has_tag_name("title"))
            .and_then(|n| n.text())
            .unwrap_or_else(|| name(&path));
        let icon = node
            .descendants()
            .find(|n| n.tag_name().name() == "icon")
            .and_then(|n| n.attribute("name"))
            .unwrap_or("folder");
        Some(place(&path, title, icon, "dolphin"))
    });
    for &path in additional {
        if Path::new(path).is_dir() && seen.insert(path.to_string()) {
            fav.push(place(path, name(path), "folder-favorites", "favorito"));
        }
    }
    fav.sort_by_cached_key(|p| items::natural(string(&p["nome"])));
    result.extend(fav);
    result
}

pub(super) fn sidebar(additional: &[&str]) -> Value {
    let recents: Vec<_> = recent(12)
        .into_iter()
        .map(|path| {
            let folder = Path::new(&path).is_dir();
            json!({"nome":name(&path),"caminho":path,"ehPasta":folder,"codigo":code(&path),
            "icone":if folder {"folder".to_string()}else{crate::mime(&path).2}})
        })
        .collect();
    let count = crate::ops::trash_count();
    json!([
        {"secao":"locais","titulo":tr("locais.locais"),"itens":places(additional)},
        {"secao":"dispositivos","titulo":tr("locais.dispositivos"),"itens":devices(false)},
        {"secao":"recentes","titulo":tr("locais.recentes"),"caminho":"recent:","itens":recents},
        {"secao":"lixeira","titulo":tr("locais.lixeira"),"caminho":"trash:","itens":[],"quantidade":count,"cheia":count>0}
    ])
}

fn visit(d: &Value, parent: &Value, result: &mut Vec<Value>) {
    for child in d["children"].as_array().into_iter().flatten() {
        visit(child, d, result);
    }
    let fs = string(&d["fstype"]);
    if d["type"] == "loop"
        || matches!(
            fs,
            "" | "swap" | "crypto_LUKS" | "LVM2_member" | "linux_raid_member"
        )
    {
        return;
    }
    let mounts = strings(&d["mountpoints"]);
    if mounts
        .iter()
        .any(|&p| matches!(p, "/boot" | "/boot/efi" | "[SWAP]") || p.starts_with("/snap"))
    {
        return;
    }
    // lsblk emits one mountpoint per Btrfs subvolume in reverse mount order.
    let mnt = if mounts.contains(&"/") {
        "/"
    } else {
        mounts.first().copied().unwrap_or_default()
    };
    let removable = [d, parent]
        .iter()
        .any(|item| item["rm"] == true || item["hotplug"] == true);
    let bytes = d["size"].as_u64().unwrap_or_default();
    let title = string(&d["label"]);
    let device_name = string(&d["name"]);
    let path = d["path"]
        .as_str()
        .map(str::to_owned)
        .unwrap_or_else(|| format!("/dev/{device_name}"));
    let (free, used) = usage(mnt).map_or((-1, -1.), |(_, free, used)| (free as i64, used));
    result.push(json!({
        "nome":if !title.is_empty(){title.to_owned()}else{format!("{} {fs}",items::size(bytes))},
        "caminho":mnt,"dispositivo":path,"montado":!mnt.is_empty(),"removivel":removable,"sistema":fs,
        "tamanho":bytes,"livre":free,"uso":used,"raiz":mnt=="/","codigo":format!("DEV_{}",device_name.to_uppercase()),
        "icone":if removable {"drive-removable-media-usb"} else if mnt=="/" {"drive-harddisk-root"}else{"drive-harddisk"},
        "modelo":parent["model"].as_str().or_else(||d["model"].as_str()).unwrap_or_default()
    }));
}

fn probe() -> Vec<Value> {
    let Ok(output) = bounded_command("lsblk")
        .args([
            "-J",
            "-b",
            "-o",
            "NAME,PATH,LABEL,SIZE,FSTYPE,MOUNTPOINTS,RM,HOTPLUG,TYPE,MODEL",
        ])
        .output()
    else {
        return vec![];
    };
    let Ok(tree) = serde_json::from_slice::<Value>(&output.stdout) else {
        return vec![];
    };
    let mut result = Vec::new();
    for entry in tree["blockdevices"].as_array().into_iter().flatten() {
        visit(entry, &Value::Null, &mut result);
    }
    result.sort_by_cached_key(|d| {
        (
            d["raiz"] != true,
            d["removivel"] == true,
            items::natural(string(&d["nome"])),
        )
    });
    result
}

// Test fixture mode never runs lsblk or udisksctl, including on parse failure.
fn fake_from(file: &Path) -> Vec<Value> {
    let list: Vec<Value> = fs::read(file)
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default();
    let mut result = Vec::new();
    for (i, value) in list.into_iter().enumerate() {
        let Some(obj) = value.as_object() else {
            continue;
        };
        let mut d = json!({"nome":"","caminho":"","dispositivo":"","removivel":false,"sistema":"",
            "tamanho":0,"livre":-1,"uso":-1,"raiz":false,"icone":"drive-harddisk","codigo":"","modelo":""});
        for (k, v) in obj {
            d[k] = v.clone();
        }
        if string(&d["dispositivo"]).is_empty() {
            d["dispositivo"] = json!(format!("/dev/falso{i}"));
        }
        if string(&d["codigo"]).is_empty() {
            d["codigo"] = json!(format!(
                "DEV_{}",
                name(string(&d["dispositivo"])).to_uppercase()
            ));
        }
        if !obj.contains_key("montado") {
            d["montado"] = json!(!string(&d["caminho"]).is_empty());
        }
        if !string(&d["caminho"]).is_empty() {
            d["pontoFalso"] = d["caminho"].clone();
        }
        result.push(d);
    }
    result
}
static FAKE: LazyLock<Option<Mutex<Vec<Value>>>> = LazyLock::new(|| {
    env::var_os("FYZEN_DEVICES")
        .filter(|v| !v.is_empty())
        .map(|p| Mutex::new(fake_from(Path::new(&p))))
});

fn raw_devices(refresh: bool) -> Vec<Value> {
    if let Some(fake) = &*FAKE {
        return fake.lock().unwrap_or_else(|p| p.into_inner()).clone();
    }
    static CACHE: Mutex<(String, Vec<Value>)> = Mutex::new((String::new(), Vec::new()));
    let mut signature = fs::read_to_string("/proc/mounts").unwrap_or_default();
    let mut ids: Vec<_> = fs::read_dir("/dev/disk/by-uuid")
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.file_name())
        .collect();
    ids.sort();
    for id in ids {
        signature.push_str(&id.to_string_lossy());
    }
    let mut cache = CACHE.lock().unwrap_or_else(|p| p.into_inner());
    if refresh || signature.is_empty() || signature != cache.0 {
        *cache = (signature, probe());
    }
    cache.1.clone()
}
fn devices(refresh: bool) -> Vec<Value> {
    let mut list = raw_devices(refresh);
    for d in &mut list {
        d["tamanhoTexto"] = json!(items::size(d["tamanho"].as_u64().unwrap_or_default()));
        d["livreTexto"] = json!(d["livre"].as_u64().map(items::size).unwrap_or_default());
        if d["raiz"] == true {
            d["nome"] = json!(tr("locais.sistema"));
        }
    }
    list
}
fn device(path: &str, refresh: bool) -> Option<Value> {
    devices(refresh)
        .into_iter()
        .find(|d| d["dispositivo"] == path && d["raiz"] != true && d["caminho"] != "/")
}
pub(super) fn confirm(path: &str, eject: bool) -> Value {
    let Some(d) = device(path, false) else {
        return json!({});
    };
    json!({"nome":d["nome"],"dispositivo":path,"montagem":d["caminho"],"abasAfetadas":[],
       "operacoes":[],"removivel":d["removivel"],"ejetar":eject})
}
fn simulate(list: &mut Vec<Value>, path: &str, method: &str) -> Option<()> {
    let i = list.iter().position(|d| d["dispositivo"] == path)?;
    match method {
        "montar" => {
            list[i]["caminho"] = json!(string(&list[i]["pontoFalso"]));
            list[i]["montado"] = json!(true);
        }
        "desmontar" => {
            list[i]["caminho"] = json!("");
            list[i]["montado"] = json!(false);
        }
        "ejetar" => {
            list.remove(i);
        }
        _ => return None,
    }
    Some(())
}
pub(super) fn operate(method: &str, path: &str) -> Reply {
    let invalid = || tr("erro.dispositivo").to_owned();
    let d = device(path, true).ok_or_else(invalid)?;
    let eject = method == "ejetar";
    if eject && d["removivel"] != true {
        return Err(invalid());
    }
    let action = match method {
        "montar" => "mount",
        "desmontar" => "unmount",
        "ejetar" => "power-off",
        _ => return Err(invalid()),
    };
    let status = tr(&format!("locais.{}Ok", action.replace('-', "")));
    if let Some(fake) = &*FAKE {
        simulate(
            &mut fake.lock().unwrap_or_else(|p| p.into_inner()),
            path,
            method,
        )
        .ok_or_else(invalid)?;
        return Ok(json!(status));
    }
    if !exists("udisksctl") {
        return Err(tr("erro.semUdisks").into());
    }
    let run = |verb: &str| -> Result<String, String> {
        let out = Command::new("udisksctl")
            .args([verb, "-b", path])
            .output()
            .map_err(|e| e.to_string())?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
            return Err(if err.is_empty() { invalid() } else { err });
        }
        Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
    };
    if eject && d["montado"] == true {
        run("unmount")?;
    }
    let result = run(action);
    raw_devices(true);
    let message = result?;
    Ok(json!(if message.is_empty() { status } else { &message }))
}

fn normalize(path: &Path) -> PathBuf {
    let mut out = PathBuf::new();
    for part in path.components() {
        if part == Component::ParentDir {
            out.pop();
        } else {
            out.push(part);
        }
    }
    out
}
fn relative(path: &Path, base: &Path) -> PathBuf {
    let mut prefix = base;
    let mut result = PathBuf::new();
    while !path.starts_with(prefix) {
        let Some(parent) = prefix.parent() else {
            return path.to_owned();
        };
        result.push("..");
        prefix = parent;
    }
    result.push(path.strip_prefix(prefix).unwrap_or(path));
    if result.as_os_str().is_empty() {
        PathBuf::from(".")
    } else {
        result
    }
}
pub(super) fn complete(text: &str, cwd: &str) -> Vec<Value> {
    let lower = text.to_lowercase();
    if !text.is_empty() {
        for special in ["trash:", "recent:"] {
            if special.starts_with(&lower) && lower != special {
                return vec![json!({"nome":special,"caminho":special,"texto":special})];
            }
        }
    }
    let raw = if text.starts_with("file://") {
        let Some(path) = local_file(text) else {
            return vec![];
        };
        path
    } else {
        text.to_owned()
    };
    let base = if Path::new(cwd).is_absolute() {
        PathBuf::from(cwd)
    } else {
        home()
    };
    let tilde = raw == "~" || raw.starts_with("~/");
    let path = if tilde {
        home().join(raw.trim_start_matches('~').trim_start_matches('/'))
    } else {
        base.join(&raw)
    };
    let (folder, part) = if raw.ends_with('/') || matches!(raw.as_str(), "~" | "") {
        (normalize(&path), "")
    } else {
        // Path::file_name() discards a trailing ".". Preserve it so that
        // typing "." in the location bar completes hidden folders here.
        let part = raw.rsplit('/').next().unwrap_or_default();
        let prefix = &raw[..raw.len() - part.len()];
        let parent = if tilde {
            home().join(prefix.trim_start_matches('~').trim_start_matches('/'))
        } else {
            base.join(prefix)
        };
        (normalize(&parent), part)
    };
    if crate::browser::remote(&folder.to_string_lossy()) {
        return vec![];
    }
    let prefix = items::fold(part);
    let mut candidates: Vec<_> = fs::read_dir(&folder)
        .into_iter()
        .flatten()
        .take(5001)
        .flatten()
        .filter_map(|e| {
            let n = e.file_name().into_string().ok()?;
            if n.starts_with('.') && !part.starts_with('.') {
                return None;
            }
            (items::fold(&n).starts_with(&prefix) && e.path().is_dir()).then_some(n)
        })
        .collect();
    candidates.sort_by_cached_key(|n| items::natural(n));
    candidates
        .into_iter()
        .take(8)
        .map(|n| {
            let full = folder.join(&n);
            let shown = if tilde {
                items::brief(&full.to_string_lossy())
            } else if !Path::new(&raw).is_absolute() {
                relative(&full, &base).to_string_lossy().into_owned()
            } else {
                full.to_string_lossy().into_owned()
            };
            json!({"nome":n,"caminho":full,"texto":format!("{shown}/")})
        })
        .collect()
}

pub(super) fn prefix(text: &str, cwd: &str) -> String {
    let suggestions = complete(text, cwd);
    let Some(first) = suggestions.first() else {
        return text.into();
    };
    let mut common = string(&first["texto"]);
    for suggestion in &suggestions[1..] {
        let len = common
            .chars()
            .zip(string(&suggestion["texto"]).chars())
            .take_while(|(a, b)| a == b)
            .map(|(c, _)| c.len_utf8())
            .sum::<usize>();
        common = &common[..len];
    }
    if suggestions.len() == 1 || common.chars().count() > text.chars().count() {
        common.into()
    } else {
        text.into()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lsblk_ignores_non_filesystems_and_protects_root() {
        let disk = json!({"name":"example","model":"Test disk","type":"disk","rm":true,"children":[
            {"name":"a1","type":"part","fstype":"swap","mountpoints":["[SWAP]"]},
            {"name":"a2","type":"part","fstype":"vfat","mountpoints":["/boot/efi"]},
            {"name":"a3","type":"part","fstype":"btrfs","mountpoints":["/home","/"]},
            {"name":"a4","type":"part","fstype":"ext4","mountpoints":[null],"size":1024,"label":"Sample"},
            {"name":"a5","type":"loop","fstype":"ext4","mountpoints":[]}
        ]});
        let mut list = Vec::new();
        visit(&disk, &Value::Null, &mut list);
        assert_eq!(list.len(), 2);
        assert_eq!(list[0]["raiz"], true);
        assert_eq!(list[0]["caminho"], "/");
        assert_eq!(list[1]["dispositivo"], "/dev/a4");
        assert_eq!(list[1]["nome"], "Sample");
        assert_eq!(list[1]["modelo"], "Test disk");
        assert_eq!(list[1]["removivel"], true);
        assert_eq!(list[1]["montado"], false);
        assert_eq!(list[1]["livre"], -1);
    }
}
