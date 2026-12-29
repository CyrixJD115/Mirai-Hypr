//! Directory badges and the first eight subfolders displayed on a stack.
use crate::{cancelled, items, partial};
use serde_json::{Value, json};
use std::{
    collections::HashMap,
    fs,
    os::unix::fs::{DirEntryExt, MetadataExt},
    path::Path,
    sync::{LazyLock, Mutex},
    time::{Duration, Instant},
};

const LIMIT: usize = 999;
const MAX_SCAN: usize = 50_000;
const STACK_DEPTH: usize = 8;
const NETWORK: &[&str] = &[
    "nfs",
    "nfs4",
    "cifs",
    "smb3",
    "smbfs",
    "sshfs",
    "davfs",
    "fuse.davfs2",
    "fuse.rclone",
    "9p",
    "afs",
    "ceph",
    "glusterfs",
    "fuse.glusterfs",
    "fuse.gvfsd-fuse",
    "ncpfs",
    "fuse.s3fs",
    "fuse.curlftpfs",
    "fuse.smbnetfs",
    "fuse.onedriver",
    "fuse.gcsfuse",
    "lustre",
    "beegfs",
    "fuse.juicefs",
];

#[derive(Default)]
struct Mounts {
    checked: Option<Instant>,
    entries: Vec<(String, bool)>,
}

impl Mounts {
    fn parse(text: &str) -> Self {
        let mut entries: Vec<_> = text
            .lines()
            .filter_map(|s| {
                let mut parts = s.split_whitespace();
                let path = parts
                    .nth(1)?
                    .replace("\\040", " ")
                    .replace("\\011", "\t")
                    .replace("\\134", "\\");
                let fs = parts.next()?;
                Some((path, NETWORK.contains(&fs) || fs.starts_with("fuse.sshfs")))
            })
            .collect();
        entries.sort_by_key(|(p, _)| std::cmp::Reverse(p.len()));
        Self {
            checked: Some(Instant::now()),
            entries,
        }
    }

    fn remote(&self, path: &str) -> bool {
        self.entries
            .iter()
            .find(|(mount, _)| Path::new(path).starts_with(mount))
            .is_some_and(|(_, remote)| *remote)
    }
}

pub fn remote(path: &str) -> bool {
    static MOUNTS: LazyLock<Mutex<Mounts>> = LazyLock::new(Mutex::default);
    let mut mounts = MOUNTS.lock().unwrap_or_else(|e| e.into_inner());
    if mounts
        .checked
        .is_none_or(|t| t.elapsed() >= Duration::from_secs(2))
    {
        *mounts = Mounts::parse(&fs::read_to_string("/proc/mounts").unwrap_or_default());
    }
    mounts.remote(path)
}

pub fn count(path: &str, hidden: bool) -> usize {
    if remote(path) {
        return 0;
    }
    fs::read_dir(path)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| hidden || !e.file_name().as_encoded_bytes().starts_with(b"."))
        .take(LIMIT + 1)
        .count()
}

pub fn count_all(paths: &[Value], hidden: bool) -> Value {
    let mut batch = Vec::new();
    for p in paths.iter().filter_map(Value::as_str) {
        if cancelled() {
            break;
        }
        if remote(p) {
            continue;
        }
        let n = count(p, hidden);
        batch.push(json!([p,{"filhos":n.min(LIMIT), "filhosLimite":n>LIMIT}]));
        if batch.len() >= 64 {
            partial(Value::Array(std::mem::take(&mut batch)));
        }
    }
    Value::Array(batch)
}

fn preview(path: &str, hidden: bool) -> std::io::Result<Value> {
    if remote(path) {
        return Ok(
            json!({"subpastas":[],"subpastasTotal":-1,"arquivosTotal":-1,"subpastasEstado":"remoto"}),
        );
    }
    let meta = fs::metadata(path)?;
    let key = (path.to_string(), hidden);
    let version = (meta.dev(), meta.ino(), meta.mtime(), meta.mtime_nsec());
    type Cache = HashMap<(String, bool), ((u64, u64, i64, i64), Value)>;
    static CACHE: LazyLock<Mutex<Cache>> = LazyLock::new(Mutex::default);
    if let Ok(cache) = CACHE.lock()
        && let Some((v, result)) = cache.get(&key)
        && *v == version
    {
        return Ok(result.clone());
    }
    let mut dirs = Vec::new();
    let mut files = 0;
    let mut state = "ok";
    for (pos, entry) in fs::read_dir(path)?.enumerate() {
        if cancelled() {
            return Err(std::io::ErrorKind::Interrupted.into());
        }
        if pos == MAX_SCAN {
            state = "limite";
            break;
        }
        let entry = entry?;
        let Ok(name) = entry.file_name().into_string() else {
            continue;
        };
        if !hidden && name.starts_with('.') {
            continue;
        }
        let kind = entry.file_type()?;
        if kind.is_dir() || (kind.is_symlink() && entry.path().is_dir()) {
            dirs.push((name, entry.ino()));
        } else {
            files += 1
        }
    }
    dirs.sort_by_cached_key(|(name, _)| items::natural(name));
    let start = Instant::now();
    let mut samples = Vec::new();
    for (name, ino) in dirs.iter().take(STACK_DEPTH) {
        let sub = Path::new(path).join(name);
        let Some(child) = sub.to_str() else { continue };
        let n = if start.elapsed() < Duration::from_millis(800) && !remote(child) {
            count(child, hidden).min(LIMIT) as i32
        } else {
            -1
        };
        samples.push(
            json!({"nome":name,"caminho":child,"itens":n,"codigo":items::code(*ino,meta.dev())}),
        );
    }
    let result = json!({"subpastas":samples,"subpastasTotal":dirs.len(),"arquivosTotal":files,"subpastasEstado":state});
    if let Ok(mut cache) = CACHE.lock() {
        if cache.len() >= 4000 {
            cache.clear()
        }
        cache.insert(key, (version, result.clone()));
    }
    Ok(result)
}

pub fn preview_all(paths: &[Value], hidden: bool) -> Value {
    let mut batch = Vec::new();
    for path in paths.iter().filter_map(Value::as_str) {
        if cancelled() {
            break;
        }
        let result=preview(path,hidden).unwrap_or_else(|_|json!({"subpastas":[],"subpastasTotal":0,"arquivosTotal":0,"subpastasEstado":"erro"}));
        batch.push(json!([path, result]));
        if batch.len() >= 8 {
            partial(Value::Array(std::mem::take(&mut batch)))
        }
    }
    Value::Array(batch)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nested_mount_priority() {
        let m = Mounts::parse("a / ext4\nb /net\\040share nfs4\nc /net\\040share/local ext4\n");
        assert!(m.remote("/net share/photos"));
        assert!(!m.remote("/net share/local"));
        assert!(!m.remote("/net share2/other"));
    }

    #[test]
    fn stack_counts_and_cache_invalidation() -> std::io::Result<()> {
        let temp = tempfile::tempdir()?;
        let path = temp.path().to_str().unwrap();
        for i in 1..=11 {
            fs::create_dir(temp.path().join(format!("folder{i}")))?
        }
        fs::write(temp.path().join(".hidden"), "")?;
        let r = preview(path, false)?;
        assert_eq!(r["subpastasTotal"], 11);
        assert_eq!(r["arquivosTotal"], 0);
        assert_eq!(r["subpastas"].as_array().unwrap().len(), 8);
        assert_eq!(r["subpastas"][1]["nome"], "folder2");
        assert_eq!(preview(path, true)?["arquivosTotal"], 1);
        for i in 0..1001 {
            fs::write(temp.path().join(i.to_string()), "")?
        }
        assert_eq!(count(path, false), 1000);
        assert_eq!(preview(path, false)?["arquivosTotal"], 1001);
        Ok(())
    }
}
