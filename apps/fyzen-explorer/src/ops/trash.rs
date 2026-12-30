//! Freedesktop Trash. Never fall back to unlink when a drive has no usable bin.
//! Each name is reserved by creating its .trashinfo with O_EXCL before the rename.
use super::*;
use crate::admin;
use chrono::Local;
use percent_encoding::{AsciiSet, CONTROLS, percent_decode_str, utf8_percent_encode};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};

const ENCODE: &AsciiSet = &CONTROLS
    .add(b' ')
    .add(b'%')
    .add(b'#')
    .add(b'?')
    .add(b'"')
    .add(b'\\');

#[derive(Clone)]
pub(super) struct Trash {
    pub home: PathBuf,
    pub local_only: bool,
}
impl Default for Trash {
    fn default() -> Self {
        let home = dirs::data_dir().unwrap_or_default().join("Trash");
        let local_only = std::env::var("FYZEN_TRASH").as_deref() == Ok("home");
        Self { home, local_only }
    }
}
pub(super) struct Bin {
    base: PathBuf,
    root: Option<PathBuf>,
}
fn private(dir: &Path) -> bool {
    dir.symlink_metadata()
        .is_ok_and(|m| m.is_dir() && m.uid() == admin::user().0)
}
fn mounts() -> Vec<PathBuf> {
    fs::read_to_string("/proc/mounts")
        .unwrap_or_default()
        .lines()
        .filter_map(|l| {
            let mut fields = l.split_whitespace();
            let dev = fields.next()?;
            let path = fields.next()?;
            let temporary = dev == "tmpfs" && matches!(path, "/tmp" | "/dev/shm");
            if !temporary && (!dev.starts_with("/dev/") || dev.starts_with("/dev/loop")) {
                return None;
            }
            Some(PathBuf::from(
                path.replace("\\040", " ").replace("\\134", "\\"),
            ))
        })
        .collect()
}
fn candidates(root: &Path) -> Vec<PathBuf> {
    let id = admin::user().0;
    let mut paths = vec![];
    let shared = root.join(".Trash");
    if shared
        .symlink_metadata()
        .is_ok_and(|m| m.is_dir() && m.mode() & 0o1000 != 0)
    {
        paths.push(shared.join(id.to_string()));
    }
    paths.push(root.join(format!(".Trash-{id}")));
    paths
}
impl Trash {
    fn home_bin(&self) -> Bin {
        Bin {
            base: self.home.clone(),
            root: None,
        }
    }
    pub fn bins(&self) -> Vec<Bin> {
        let mut bins = vec![self.home_bin()];
        if !self.local_only {
            for root in mounts() {
                for base in candidates(&root) {
                    if base != self.home && private(&base) {
                        bins.push(Bin {
                            base,
                            root: Some(root.clone()),
                        })
                    }
                }
            }
        }
        bins.retain(|b| private(&b.base) && private(&b.base.join("files")));
        bins
    }
    pub fn paths(&self) -> Vec<PathBuf> {
        self.bins().into_iter().flat_map(|b| b.entries()).collect()
    }
    pub fn send(&self, path: &Path) -> io::Result<PathBuf> {
        let path = path
            .parent()
            .ok_or_else(|| err("Invalid path"))?
            .canonicalize()?
            .join(path.file_name().ok_or_else(|| err("Invalid path"))?);
        if !valid_path(&path) || self.home.starts_with(&path) || path.starts_with(&self.home) {
            return Err(err("Invalid trash location"));
        }
        let dev = path.symlink_metadata()?.dev();
        let mut denied = false;
        let home = self.home_bin();
        if home.ensure().is_ok() && home.base.metadata()?.dev() == dev {
            return home.send(&path);
        }
        if !self.local_only
            && let Some(root) = mounts()
                .into_iter()
                .filter(|m| path.starts_with(m))
                .max_by_key(|m| m.components().count())
        {
            for base in candidates(&root) {
                if path.starts_with(&base) || base.starts_with(&path) {
                    continue;
                }
                let bin = Bin {
                    base,
                    root: Some(root.clone()),
                };
                match bin.ensure() {
                    Ok(()) if bin.base.metadata()?.dev() == dev => return bin.send(&path),
                    Err(e) => denied |= e.kind() == io::ErrorKind::PermissionDenied,
                    Ok(()) => {}
                }
            }
        }
        let kind = match denied {
            true => io::ErrorKind::PermissionDenied,
            false => io::ErrorKind::Other,
        };
        Err(io::Error::new(kind, "No writable trash on this filesystem"))
    }
    pub fn restore(&self, path: &Path) -> io::Result<PathBuf> {
        let bin = self
            .bins()
            .into_iter()
            .find(|b| b.contains(path))
            .ok_or_else(|| err(tr("erro.semInfoLixeira")))?;
        let (origin, _) = bin.info(path);
        let Some(parent) = origin.parent().filter(|_| valid_path(&origin)) else {
            return Err(err(tr("erro.semInfoLixeira")));
        };
        make_dirs(parent)?;
        let dst = free(&origin);
        rename_new(path, &dst)?;
        let _ = fs::remove_file(bin.ticket(path));
        Ok(dst)
    }
}
impl Bin {
    fn ensure(&self) -> io::Result<()> {
        if !self.base.is_absolute() {
            return Err(err("Invalid trash directory"));
        }
        if let Some(parent) = self.base.parent().filter(|_| admin::elevated()) {
            make_dirs(parent)?
        }
        for p in [
            &self.base,
            &self.base.join("info"),
            &self.base.join("files"),
        ] {
            let missing = !exists(p);
            fs::DirBuilder::new()
                .recursive(true)
                .mode(0o700)
                .create(p)?;
            // An administrator still uses the trash of the person who asks.
            if missing && admin::elevated() {
                let (uid, gid) = admin::user();
                std::os::unix::fs::lchown(p, Some(uid), Some(gid))?
            }
            if !private(p) {
                return Err(err("Trash must be an owned directory"));
            }
        }
        Ok(())
    }
    pub fn contains(&self, p: &Path) -> bool {
        p.parent() == Some(&self.base.join("files"))
    }
    fn entries(&self) -> Vec<PathBuf> {
        fs::read_dir(self.base.join("files"))
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.to_str().is_some())
            .collect()
    }
    pub fn ticket(&self, p: &Path) -> PathBuf {
        self.base
            .join("info")
            .join(format!("{}.trashinfo", name(p)))
    }
    fn info(&self, p: &Path) -> (PathBuf, String) {
        let mut origin = PathBuf::new();
        let mut deleted = String::new();
        if private(&self.base.join("info"))
            && let Ok(text) = fs::read_to_string(self.ticket(p))
        {
            for line in text.lines() {
                if let Some(encoded) = line.strip_prefix("Path=")
                    && let Ok(s) = percent_decode_str(encoded).decode_utf8()
                {
                    origin = PathBuf::from(s.as_ref());
                    if origin.is_relative()
                        && let Some(root) = &self.root
                    {
                        origin = root.join(origin)
                    }
                }
                if let Some(date) = line.strip_prefix("DeletionDate=") {
                    deleted = date.replace('T', " ").chars().take(16).collect();
                }
            }
        }
        (origin, deleted)
    }
    fn send(&self, path: &Path) -> io::Result<PathBuf> {
        let relative = self
            .root
            .as_ref()
            .and_then(|r| path.strip_prefix(r).ok())
            .unwrap_or(path);
        let text = format!(
            "[Trash Info]\nPath={}\nDeletionDate={}\n",
            utf8_percent_encode(
                relative
                    .to_str()
                    .ok_or_else(|| err("Non-UTF8 trash path"))?,
                ENCODE
            ),
            Local::now().format("%Y-%m-%dT%H:%M:%S")
        );
        let files = self.base.join("files");
        let mut dst = files.join(name(path));
        loop {
            if exists(&dst) || name(&dst).len() > 240 {
                dst = files.join(random_id()?)
            }
            let info = self.ticket(&dst);
            let mut f = match File::options()
                .write(true)
                .create_new(true)
                .mode(0o600)
                .open(&info)
            {
                Ok(f) => f,
                Err(e) if e.kind() == io::ErrorKind::AlreadyExists => {
                    dst = files.join(random_id()?);
                    continue;
                }
                Err(e) => return Err(e),
            };
            if admin::elevated() {
                let (uid, gid) = admin::user();
                std::os::unix::fs::fchown(&f, Some(uid), Some(gid))?
            }
            if let Err(e) = f
                .write_all(text.as_bytes())
                .and_then(|_| f.sync_data())
                .and_then(|_| rename_new(path, &dst))
            {
                let _ = fs::remove_file(info);
                return Err(e);
            }
            return Ok(dst);
        }
    }
}
pub fn trash_items() -> Vec<Value> {
    let mut list = vec![];
    for bin in Trash::default().bins() {
        for p in bin.entries() {
            let Some(s) = p.to_str() else { continue };
            let Ok(mut item) = crate::items::read(s) else {
                continue;
            };
            let (origin, date) = bin.info(&p);
            if let Some(dir) = origin.parent().and_then(|dir| dir.to_str()) {
                item["nome"] = json!(name(&origin));
                item["origem"] = json!(origin);
                item["pastaPai"] = json!(dir);
                item["local"] = json!(brief(dir));
            }
            item["apagadoEm"] = json!(date);
            item["oculto"] = json!(false);
            list.push(item)
        }
    }
    list
}
pub fn trash_count() -> usize {
    Trash::default().paths().len()
}
pub fn trash_dirs() -> Vec<PathBuf> {
    Trash::default()
        .bins()
        .into_iter()
        .map(|b| b.base.join("files"))
        .collect()
}
