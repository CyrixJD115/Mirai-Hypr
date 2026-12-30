//! Give files to the person at the window. Each folder is read and changed
//! through its open descriptor, so that a folder swapped for a link meanwhile
//! can never lead root to a file somewhere else.
use super::*;
use nix::unistd::{Gid, Uid, User, fchownat};
use rustix::fs::{CWD, Mode, OFlags, ResolveFlags, open, openat2};
use std::os::{
    fd::AsRawFd,
    unix::fs::{OpenOptionsExt, chown},
};
use worker::Worker;

/// Changing the owner of these, or of anything in them, breaks the system.
/// sudo, for one, refuses to work with files that are not root's.
const SYSTEM: &[&str] = &[
    "/bin", "/boot", "/dev", "/efi", "/etc", "/lib", "/lib64", "/nix", "/proc", "/root", "/run",
    "/sbin", "/sys", "/usr", "/var",
];
/// These only hold what may be given away.
const SHARED: &[&str] = &["/", "/home", "/media", "/mnt", "/opt", "/run/media", "/srv"];
const DEPTH: usize = 400;

/// The folder that holds a path, with every link on the way resolved once.
fn folder_of(path: &Path) -> Option<PathBuf> {
    path.parent()?.canonicalize().ok()
}
fn homes() -> Vec<(u32, PathBuf)> {
    fs::read_to_string("/etc/passwd")
        .unwrap_or_default()
        .lines()
        .filter_map(|line| {
            let fields: Vec<_> = line.split(':').collect();
            Some((fields.get(2)?.parse().ok()?, PathBuf::from(fields.get(5)?)))
        })
        .filter(|(uid, home)| (1000..60000).contains(uid) && home.components().count() > 2)
        .collect()
}
/// Whether a path has to keep its owner: the system's, or another account's.
pub(super) fn protected(path: &Path) -> bool {
    let real = folder_of(path)
        .and_then(|p| Some(p.join(path.file_name()?)))
        .unwrap_or_else(|| path.into());
    if SHARED.iter().any(|p| real == Path::new(p)) {
        return true;
    }
    // Removable drives are mounted at /run/media/USER/NAME.
    if real.starts_with("/run/media") {
        return real.components().count() < 5;
    }
    let me = crate::admin::user().0;
    SYSTEM.iter().any(|p| real.starts_with(p))
        || homes()
            .iter()
            .any(|(uid, home)| *uid != me && (real.starts_with(home) || home.starts_with(&real)))
}

fn open_path(path: &Path) -> io::Result<File> {
    let flags = OFlags::PATH | OFlags::NOFOLLOW | OFlags::CLOEXEC;
    Ok(File::from(open(path, flags, Mode::empty())?))
}
/// Hold on to the folder of a path that may be given away. The path is good for
/// as long as the folder is open, even if a link takes its place.
fn pin(path: &Path) -> io::Result<(File, PathBuf)> {
    let (Some(folder), Some(name)) = (folder_of(path), path.file_name()) else {
        return Err(io::ErrorKind::NotFound.into());
    };
    if protected(&folder.join(name)) {
        return Err(err(tr("erro.sistema")));
    }
    let folder = File::from(openat2(
        CWD,
        &folder,
        OFlags::PATH | OFlags::DIRECTORY | OFlags::CLOEXEC,
        Mode::empty(),
        ResolveFlags::NO_SYMLINKS,
    )?);
    let real = proc_path(&folder).join(name);
    Ok((folder, real))
}
fn proc_path(file: &File) -> PathBuf {
    PathBuf::from(format!("/proc/self/fd/{}", file.as_raw_fd()))
}
fn open_dir(path: &Path) -> io::Result<File> {
    File::options()
        .read(true)
        .custom_flags((OFlags::NOFOLLOW | OFlags::DIRECTORY).bits() as i32)
        .open(path)
}
/// Change what is open, whatever its path means by now. The mode comes second,
/// since a new owner clears the bits that lend out the old one's rights.
fn set(file: &File, m: &Metadata, uid: u32, gid: u32, mode: Option<u32>) -> io::Result<()> {
    if (m.uid(), m.gid()) != (uid, gid) {
        if m.is_symlink() {
            fchownat(
                file,
                "",
                Some(Uid::from_raw(uid)),
                Some(Gid::from_raw(gid)),
                nix::fcntl::AtFlags::AT_EMPTY_PATH | nix::fcntl::AtFlags::AT_SYMLINK_NOFOLLOW,
            )?
        } else {
            chown(proc_path(file), Some(uid), Some(gid))?
        }
    }
    match mode.filter(|_| !m.is_symlink()) {
        Some(mode) => fs::set_permissions(proc_path(file), fs::Permissions::from_mode(mode)),
        None => Ok(()),
    }
}
pub(super) fn restore(path: &Path, stamp: &Stamp, uid: u32, gid: u32, mode: u32) -> io::Result<()> {
    let file = open_path(path)?;
    let m = file.metadata()?;
    if !stamp.same(&m) {
        return Err(err(tr("erro.desfazerModificado")));
    }
    set(&file, &m, uid, gid, Some(mode))
}

struct Rule {
    uid: u32,
    gid: u32,
    dev: u64,
    recursive: bool,
    /// Also let the new owner read, write and enter.
    open: bool,
    /// Not part of an operation of its own: no progress and no undo.
    quiet: bool,
}
impl Rule {
    /// `real` leads through open folders, `shown` is what the user calls it.
    fn apply(&self, w: &mut Worker, real: &Path, shown: &Path, depth: usize) -> io::Result<()> {
        w.check()?;
        if !self.quiet {
            w.current(shown)
        }
        let file = open_path(real)?;
        let m = file.metadata()?;
        // Another drive may be mounted inside. It was not asked for.
        if m.dev() != self.dev {
            return Ok(());
        }
        if m.is_dir() && self.recursive {
            if depth == DEPTH {
                return Err(err("Too many folders inside each other"));
            }
            let dir = open_dir(real)?;
            if !Stamp::new(&m).same(&dir.metadata()?) {
                return Err(err("Folder changed"));
            }
            let here = proc_path(&dir);
            for entry in fs::read_dir(&here)?.collect::<io::Result<Vec<_>>>()? {
                let name = entry.file_name();
                let inside = shown.join(&name);
                if let Err(e) = self.apply(w, &here.join(&name), &inside, depth + 1) {
                    w.check()?;
                    if self.quiet {
                        return Err(e);
                    }
                    if e.kind() != io::ErrorKind::NotFound {
                        w.failed(&inside, e)
                    }
                }
            }
        }
        let old = m.mode() & 0o7777;
        let runs = m.is_dir() || old & 0o111 != 0;
        // Never hand on a program that runs with its owner's rights.
        let kept = if m.is_dir() { old } else { old & 0o1777 };
        let mode = match self.open {
            true => kept | 0o600 | if runs { 0o100 } else { 0 },
            false => kept,
        };
        if (m.uid(), m.gid()) != (self.uid, self.gid) || (mode != old && !m.is_symlink()) {
            set(&file, &m, self.uid, self.gid, Some(mode))?;
            if !self.quiet {
                let stamp = Stamp::new(&m);
                w.changes
                    .push(Change::Owner(shown.into(), stamp, m.uid(), m.gid(), old))
            }
        }
        if !self.quiet {
            w.advance(1, 0)
        }
        Ok(())
    }
}

pub(super) fn take(
    w: &mut Worker,
    paths: &[PathBuf],
    recursive: bool,
    open: bool,
) -> io::Result<()> {
    let (uid, gid) = crate::admin::user();
    let mut total = 0;
    for p in paths {
        for entry in walkdir::WalkDir::new(p)
            .follow_root_links(false)
            .same_file_system(true)
            .max_depth(if recursive { DEPTH } else { 0 })
        {
            w.check()?;
            total += usize::from(entry.is_ok());
        }
    }
    w.total(total);
    for p in paths {
        w.check()?;
        let result = pin(p).and_then(|(folder, real)| {
            let rule = Rule {
                uid,
                gid,
                dev: real.symlink_metadata()?.dev(),
                recursive,
                open,
                quiet: false,
            };
            let result = rule.apply(w, &real, p, 0);
            drop(folder);
            result
        });
        if let Err(e) = result {
            w.check()?;
            w.failed(p, e)
        }
    }
    Ok(())
}
/// Hand a tree that root has just made to the owner of the folder it is for.
pub(super) fn hand_over(w: &mut Worker, tree: &Path, parent: &Path) -> io::Result<()> {
    if !crate::admin::elevated() {
        return Ok(());
    }
    let to = parent.metadata()?;
    let rule = Rule {
        uid: to.uid(),
        gid: to.gid(),
        dev: tree.symlink_metadata()?.dev(),
        recursive: true,
        open: false,
        quiet: true,
    };
    rule.apply(w, tree, tree, 0)
}

/// Whose files these are, for the question before the change. Large trees are
/// counted for a moment only, and what cannot be read is not counted.
pub fn describe(paths: &[PathBuf]) -> Value {
    let (me, _) = crate::admin::user();
    let user = |uid: u32| {
        User::from_uid(Uid::from_raw(uid))
            .ok()
            .flatten()
            .map_or_else(|| uid.to_string(), |u| u.name)
    };
    let start = Instant::now();
    let mut owners: HashMap<u32, u64> = HashMap::new();
    let mut complete = true;
    'all: for p in paths {
        for entry in walkdir::WalkDir::new(p)
            .follow_root_links(false)
            .same_file_system(true)
        {
            if crate::cancelled() || start.elapsed() > Duration::from_secs(4) {
                complete = false;
                break 'all;
            }
            match entry.and_then(|e| e.metadata()) {
                Ok(m) => *owners.entry(m.uid()).or_default() += 1,
                Err(_) => complete = false,
            }
        }
    }
    let total: u64 = owners.values().sum();
    let others = total - owners.get(&me).copied().unwrap_or(0);
    let mut owners: Vec<_> = owners.into_iter().filter(|(uid, _)| *uid != me).collect();
    owners.sort_by_key(|(uid, n)| (std::cmp::Reverse(*n), *uid));
    let owners: Vec<_> = owners.iter().take(3).map(|(uid, _)| user(*uid)).collect();
    let system = paths.iter().find(|p| protected(p)).map(|p| name(p));
    json!({
        "usuario":user(me),"total":total,"outros":others,"donos":owners,"completo":complete,
        "nomes":paths.iter().take(4).map(|p| name(p)).collect::<Vec<_>>(),
        "temPasta":paths.iter().any(|p| p.symlink_metadata().is_ok_and(|m| m.is_dir())),
        "protegido":system.unwrap_or_default()
    })
}
