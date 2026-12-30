use super::*;
use rustix::fs::OFlags;
use std::os::{fd::AsRawFd, unix::fs::OpenOptionsExt};
use walkdir::WalkDir;

pub(super) struct Worker {
    pub trash: Trash,
    pub status: Value,
    pub changes: Vec<Change>,
    pub created: Vec<PathBuf>,
    tx: Sender<Message>,
    reply: Receiver<(String, bool)>,
    cancel: Arc<AtomicBool>,
    all: Option<String>,
    start: Instant,
    last: Instant,
    total: u64,
    done: u64,
    bytes: u64,
    written: u64,
    failures: usize,
    error: String,
    /// What failed for want of permission.
    denied: Vec<PathBuf>,
    live: Option<Live>,
}
/// The item on screen that is being written or erased right now, so that the
/// window can show how much of it exists. Units are bytes or entries.
struct Live {
    path: PathBuf,
    erasing: bool,
    done: u64,
    total: u64,
}
pub(super) fn run(
    job: Job,
    trash: Trash,
    tx: Sender<Message>,
    reply: Receiver<(String, bool)>,
    cancel: Arc<AtomicBool>,
) {
    let mut worker = Worker {
        trash,
        status: job.status.clone(),
        changes: vec![],
        created: vec![],
        tx,
        reply,
        cancel,
        all: None,
        start: Instant::now(),
        last: Instant::now(),
        total: job.paths.len() as u64,
        done: 0,
        bytes: 0,
        written: 0,
        failures: 0,
        error: String::new(),
        denied: vec![],
        live: None,
    };
    worker.status["estado"] = json!("rodando");
    worker.publish(true);
    let result = worker.execute(&job);
    worker.finish(job, result);
}

impl Worker {
    pub fn check(&self) -> io::Result<()> {
        if self.cancel.load(Ordering::Acquire) {
            Err(err("Cancelled"))
        } else {
            Ok(())
        }
    }
    pub fn failed(&mut self, p: &Path, e: io::Error) {
        if self.failures == 0 {
            self.error = format!("{}: {e}", name(p))
        }
        if e.kind() == io::ErrorKind::PermissionDenied {
            self.denied.push(p.into())
        }
        self.failures += 1;
    }
    pub fn current(&mut self, p: &Path) {
        self.status["atual"] = json!(p.file_name().unwrap_or_default().to_string_lossy())
    }
    pub fn publish(&mut self, force: bool) {
        if !force && self.last.elapsed() < Duration::from_millis(90) {
            return;
        }
        self.last = Instant::now();
        self.progress();
        let _ = self.tx.send(Message::Update(self.status.clone()));
    }
    fn progress(&mut self) {
        self.status["feitos"] = json!(self.done);
        self.status["total"] = json!(self.total);
        self.status["vivo"] = match &self.live {
            Some(l) => json!({"caminho":l.path.to_string_lossy(),"apagar":l.erasing,
                "parte":(l.done as f64 / l.total.max(1) as f64).min(1.)}),
            None => Value::Null,
        };
        if self.bytes > 0 {
            let elapsed = self.start.elapsed().as_secs_f64();
            self.status["bytesTexto"] = json!(format!(
                "{} / {}",
                size_text(self.written),
                size_text(self.bytes)
            ));
            if elapsed > 0.3 {
                self.status["velocidade"] = json!(format!(
                    "{}/s",
                    size_text((self.written as f64 / elapsed) as u64)
                ))
            }
        }
    }
    pub fn advance(&mut self, n: u64, bytes: u64) {
        self.done += n;
        self.written += bytes;
        let mut part = 0.;
        if let Some(l) = &mut self.live {
            if l.erasing {
                part = l.done as f64 / l.total.max(1) as f64
            } else {
                l.done += if self.bytes > 0 { bytes } else { n }
            }
        }
        let progress = if self.bytes > 0 {
            self.written as f64 / self.bytes as f64
        } else {
            (self.done as f64 + part) / self.total.max(1) as f64
        };
        self.status["progresso"] = json!(progress.min(1.0));
        self.publish(false);
    }
    pub fn total(&mut self, n: usize) {
        self.total = n as u64
    }
    pub fn record(&mut self, dst: &Path, from: Option<&Path>) -> io::Result<()> {
        let stamp = Stamp::new(&dst.symlink_metadata()?);
        self.created.push(dst.to_owned());
        self.changes.push(match from {
            Some(src) => Change::Moved {
                from: src.into(),
                to: dst.into(),
                stamp,
            },
            None => Change::Created(dst.into(), stamp),
        });
        Ok(())
    }
    /// How to do the refused part of a job over, as a call with its arguments.
    fn again(&self, job: &Job, result: &io::Result<()>) -> Value {
        let refused = matches!(result, Err(e) if e.kind() == io::ErrorKind::PermissionDenied);
        if self.check().is_err() || job.kind == "desfazer" || !refused && self.denied.is_empty() {
            return Value::Null;
        }
        let mut args = job.args.clone();
        let method = match job.kind.as_str() {
            "permissoes" => "alterarPermissoesLote",
            "posse" => "assumirPosse",
            // A new confirmation comes with the administrator's own ticket.
            "apagar" | "esvaziar" => "apagar",
            other => other,
        };
        let each = [
            "copiar",
            "mover",
            "duplicar",
            "link",
            "lixeira",
            "restaurar",
            "apagar",
        ];
        if method == "apagar" {
            args = json!([job.paths])
        }
        if each.contains(&method) && !refused {
            args[0] = json!(self.denied)
        }
        json!({"metodo":method,"args":args})
    }
    fn finish(mut self, job: Job, result: io::Result<()>) {
        self.live = None;
        self.progress();
        let mut msg = strval(&self.status["rotulo"]).to_owned();
        self.status["negado"] = self.again(&job, &result);
        let state = if self.check().is_err() {
            "cancelada"
        } else if let Err(e) = result {
            msg = e.to_string();
            "erro"
        } else if self.failures > 0 {
            msg = self.error;
            if self.failures > 1 {
                msg.push(' ');
                msg.push_str(&tr("op.maisErros").replace("{n}", &(self.failures - 1).to_string()))
            }
            "erro"
        } else {
            self.status["progresso"] = json!(1.);
            if let Some(entry) = job.undo {
                msg = entry.describe("")
            }
            "ok"
        };
        let undo = if self.changes.is_empty() || job.kind == "desfazer" {
            None
        } else {
            let kind = match job.kind.as_str() {
                "mover" | "renomearLote" => "movidos",
                "lixeira" => "lixeira",
                "restaurar" => "restaurados",
                "permissoes" => "permissoes",
                "posse" => "posse",
                _ => "criados",
            };
            Some(Undo {
                kind,
                when: 0,
                label: strval(&self.status["rotulo"]).into(),
                changes: self.changes,
            })
        };
        self.status["estado"] = json!(state);
        self.status["conflito"] = json!({});
        self.status["desfazivel"] = json!(undo.is_some());
        self.status["criados"] = json!(self.created);
        self.status["velocidade"] = json!("");
        if state == "erro" {
            self.status["erro"] = json!(msg)
        }
        let event = json!([
            "operacaoTerminou",
            self.status["id"],
            state,
            msg,
            self.created
        ]);
        let _ = self.tx.send(Message::Done(self.status, undo, event));
    }
    fn execute(&mut self, j: &Job) -> io::Result<()> {
        let arg = strval(&j.args[1]);
        match j.kind.as_str() {
            "copiar" | "mover" | "duplicar" => self.transfer(j),
            "apagar" | "esvaziar" => self.delete(&j.delete),
            "permissoes" => metadata::modes(self, &j.paths, arg, j.args[2] == true),
            "posse" => owner::take(self, &j.paths, j.args[1] == true, j.args[2] == true),
            "renomearLote" => batch::apply(self, &j.paths, &j.args[1]),
            "desfazer" => self.undo(j.undo.as_ref().ok_or_else(|| err("Empty undo history"))?),
            "compactar" | "extrair" => archive::run(self, j),
            _ => {
                for p in &j.paths {
                    self.check()?;
                    self.current(p);
                    let result = match j.kind.as_str() {
                        "lixeira" => self.trash.send(p).and_then(|dst| {
                            self.changes.push(Change::Trashed(
                                dst.clone(),
                                Stamp::new(&dst.symlink_metadata()?),
                            ));
                            Ok(())
                        }),
                        "restaurar" => self
                            .trash
                            .restore(p)
                            .and_then(|dst| self.record(&dst, None)),
                        "link" if Path::new(arg).is_absolute() => {
                            let dst = free(&Path::new(arg).join(name(p)));
                            symlink(p, &dst).and_then(|_| {
                                crate::admin::adopt(&dst);
                                self.record(&dst, None)
                            })
                        }
                        _ => Err(err("Invalid operation")),
                    };
                    if let Err(e) = result {
                        self.failed(p, e)
                    }
                    self.advance(1, 0)
                }
                Ok(())
            }
        }
    }
    fn delete(&mut self, list: &[(PathBuf, Stamp)]) -> io::Result<()> {
        let bins = self.trash.bins();
        for (p, s) in list {
            self.check()?;
            self.current(p);
            let result = p.symlink_metadata().and_then(|m| {
                if Stamp::new(&m) != *s {
                    return Err(err(tr("erro.desfazerModificado")));
                }
                if m.is_dir() {
                    self.erase(p, s)?
                } else {
                    fs::remove_file(p)?
                }
                if let Some(bin) = bins.iter().find(|b| b.contains(p)) {
                    let _ = fs::remove_file(bin.ticket(p));
                }
                Ok(())
            });
            if let Err(e) = result {
                self.failed(p, e)
            }
            self.live = None;
            self.advance(1, 0);
        }
        Ok(())
    }
    /// Remove a folder entry by entry, reporting how much of it is gone.
    fn erase(&mut self, p: &Path, stamp: &Stamp) -> io::Result<()> {
        let mut entries = 0;
        for entry in WalkDir::new(p).follow_root_links(false) {
            self.check()?;
            entries += u64::from(entry.is_ok());
        }
        self.live = Some(Live {
            path: p.into(),
            erasing: true,
            done: 0,
            total: entries,
        });
        let dir = open_dir(p)?;
        if !stamp.same(&dir.metadata()?) {
            return Err(err(tr("erro.desfazerModificado")));
        }
        self.erase_entries(&dir, 0)?;
        fs::remove_dir(p)
    }
    /// Reach every entry through the open folder, never through its path, so
    /// that a folder swapped for a link meanwhile cannot lead elsewhere.
    fn erase_entries(&mut self, dir: &File, depth: usize) -> io::Result<()> {
        let here = PathBuf::from(format!("/proc/self/fd/{}", dir.as_raw_fd()));
        for entry in fs::read_dir(&here)?.collect::<io::Result<Vec<_>>>()? {
            let path = here.join(entry.file_name());
            if !entry.file_type()?.is_dir() {
                fs::remove_file(&path)?
            } else if depth < 64 {
                self.erase_entries(&open_dir(&path)?, depth + 1)?;
                fs::remove_dir(&path)?
            } else {
                fs::remove_dir_all(&path)?
            }
            if let Some(l) = &mut self.live {
                l.done += 1
            }
            self.advance(0, 0);
        }
        Ok(())
    }
    fn undo(&mut self, undo: &Undo) -> io::Result<()> {
        self.total(undo.changes.len());
        if undo.kind == "movidos" {
            let mut plan = Vec::new();
            for change in &undo.changes {
                if let Change::Moved { from, to, stamp } = change {
                    if to.symlink_metadata().is_ok_and(|m| stamp.same(&m)) {
                        if let Some(parent) = from.parent() {
                            make_dirs(parent)?
                        }
                        plan.push((to.clone(), from.clone()));
                    } else {
                        self.failed(to, err(tr("erro.desfazerSumiu")))
                    }
                }
            }
            return batch::commit(self, plan, false);
        }
        for change in undo.changes.iter().rev() {
            self.check()?;
            let (p, s) = match change {
                Change::Created(p, s)
                | Change::Trashed(p, s)
                | Change::Mode(p, s, _)
                | Change::Owner(p, s, ..)
                | Change::Attr(p, s, ..) => (p, s),
                Change::Moved { .. } => continue,
            };
            self.current(p);
            let result = p.symlink_metadata().and_then(|m| {
                if !s.same(&m) {
                    return Err(err(tr("erro.desfazerModificado")));
                }
                match change {
                    Change::Created(..) if *s != Stamp::new(&m) => {
                        Err(err(tr("erro.desfazerModificado")))
                    }
                    Change::Created(..) => self.trash.send(p).map(drop),
                    Change::Trashed(..) => self.trash.restore(p).map(drop),
                    Change::Mode(_, stamp, mode) => metadata::set_mode(p, *mode, stamp),
                    Change::Owner(_, stamp, uid, gid, mode) => {
                        owner::restore(p, stamp, *uid, *gid, *mode)
                    }
                    Change::Attr(_, _, k, old) => metadata::attr(p, k, old.as_deref()),
                    Change::Moved { .. } => Ok(()),
                }
            });
            if let Err(e) = result {
                self.failed(p, e)
            }
            self.advance(1, 0);
        }
        Ok(())
    }

    fn conflict(&mut self, src: &Path, dst: &Path) -> io::Result<String> {
        if let Some(a) = &self.all {
            return Ok(a.clone());
        }
        let info = |p: &Path| {
            let m = p.symlink_metadata()?;
            let size = if m.is_dir() {
                String::new()
            } else {
                size_text(m.len())
            };
            Ok::<_, io::Error>((m.is_dir(), size, date(m.mtime())))
        };
        let (a, sa, da) = info(src)?;
        let (b, sb, db) = info(dst)?;
        self.status["conflito"] = json!({"origem":brief(&src.to_string_lossy()),"destino":brief(&dst.to_string_lossy()),
            "origemCompleta":src.to_string_lossy(),"destinoCompleto":dst.to_string_lossy(),
            "nome":dst.file_name().unwrap_or_default().to_string_lossy(),"ehPasta":a,"destinoEhPasta":b,
            "tamanhoOrigem":sa,"tamanhoDestino":sb,"dataOrigem":da,"dataDestino":db});
        self.status["estado"] = json!("conflito");
        self.publish(true);
        loop {
            self.check()?;
            match self.reply.recv_timeout(Duration::from_millis(60)) {
                Ok((a, all)) => {
                    if all {
                        self.all = Some(a.clone())
                    }
                    self.status["conflito"] = json!({});
                    self.status["estado"] = json!("rodando");
                    self.publish(true);
                    return Ok(a);
                }
                Err(mpsc::RecvTimeoutError::Timeout) => {}
                Err(_) => return Err(err("Window closed")),
            }
        }
    }
    fn count_tree(&self, p: &Path) -> io::Result<(u64, u64)> {
        let mut total = (0, 0);
        for entry in WalkDir::new(p).follow_root_links(false) {
            self.check()?;
            let m = entry?.metadata()?;
            total.0 += 1;
            if !m.is_dir() {
                total.1 += m.len()
            }
        }
        Ok(total)
    }
    fn transfer(&mut self, j: &Job) -> io::Result<()> {
        self.status["estado"] = json!("contando");
        self.status["progresso"] = json!(-1);
        self.publish(true);
        let mut list = Vec::new();
        self.total = 0;
        for src in &j.paths {
            self.check()?;
            let dest = if j.kind == "duplicar" {
                src.parent().unwrap_or(Path::new("/"))
            } else {
                Path::new(strval(&j.args[1]))
            };
            if !dest.is_absolute() || !dest.is_dir() {
                return Err(err(tr("erro.naoExiste")));
            }
            let dst = dest.canonicalize()?.join(name(src));
            let src = src
                .parent()
                .ok_or_else(|| err("Invalid source"))?
                .canonicalize()?
                .join(name(src));
            if src.to_str().is_none() || dst.to_str().is_none() {
                return Err(err("The selected folder has a non-UTF-8 path"));
            }
            if dst.starts_with(&src) && dst != src {
                self.failed(&src, err(tr("erro.dentroDeSi")));
                continue;
            }
            match self.count_tree(&src) {
                Ok((n, b)) => {
                    self.total += n;
                    self.bytes += b;
                    list.push((src, dst, n, b))
                }
                Err(e) => self.failed(&src, e),
            }
        }
        self.status["estado"] = json!("rodando");
        self.status["progresso"] = json!(0);
        self.start = Instant::now();
        self.publish(true);
        for (src, mut dst, n, b) in list {
            self.check()?;
            let moving = j.kind == "mover";
            if src == dst {
                if moving {
                    self.advance(n, b);
                    continue;
                }
                dst = free(&dst)
            }
            if let Err(e) = self.transfer_one(&src, dst, moving, n, b) {
                self.failed(&src, e)
            }
            self.live = None;
        }
        Ok(())
    }
    fn transfer_one(
        &mut self,
        src: &Path,
        mut dst: PathBuf,
        moving: bool,
        n: u64,
        b: u64,
    ) -> io::Result<()> {
        self.current(src);
        if src.starts_with(&dst) {
            return Err(err(tr("erro.dentroDeSi")));
        }
        let mut approved = None;
        if let Ok(existing) = dst.symlink_metadata() {
            match self.conflict(src, &dst)?.as_str() {
                "renomear" => dst = free(&dst),
                "substituir" => approved = Some(Stamp::new(&existing)),
                _ => {
                    self.advance(n, b);
                    return Ok(());
                }
            }
        }
        self.check()?;
        self.live = Some(Live {
            path: dst.clone(),
            erasing: false,
            done: 0,
            total: if self.bytes > 0 { b } else { n },
        });
        if moving && approved.is_none() {
            match rename_new(src, &dst) {
                Ok(()) => {
                    self.advance(n, b);
                    return self.record(&dst, Some(src));
                }
                Err(e) if e.kind() == io::ErrorKind::CrossesDevices => {}
                Err(e) => return Err(e),
            }
        }
        if moving {
            self.copy_for_move(src, &dst, approved.as_ref())?;
        } else {
            self.copy(src, &dst, approved.as_ref(), &mut None)?;
        }
        if approved.is_some() {
            self.created.push(dst)
        } else {
            self.record(&dst, moving.then_some(src))?
        }
        Ok(())
    }

    /// A merged tree or cross-device move cannot use a single rename. Keep
    /// both names and inode snapshots for every object until the whole tree
    /// is copied. A skip, changed file or cancellation retains all sources.
    pub fn copy_for_move(
        &mut self,
        src: &Path,
        dst: &Path,
        approved: Option<&Stamp>,
    ) -> io::Result<()> {
        let mut copied = Some(Vec::new());
        if !self.copy(src, dst, approved, &mut copied)? {
            return Err(err(tr("erro.origemMantida")));
        }
        let entries = copied.unwrap_or_default();
        for entry in &entries {
            self.check()?;
            entry.validate(true)?;
        }
        self.check()?;
        // Commit is deliberately non-interruptible. Never remove a whole
        // directory recursively here: a new child must survive even if it
        // arrived after the preflight above.
        for entry in entries {
            entry.validate(false)?;
            if entry.directory {
                fs::remove_dir(entry.src)?
            } else {
                fs::remove_file(entry.src)?
            }
        }
        Ok(())
    }
    /// Never follow a symlink into a merge destination. Publish complete regular
    /// files by rename only, retaining the source until all descendants succeed.
    fn copy(
        &mut self,
        src: &Path,
        dst: &Path,
        approved: Option<&Stamp>,
        copied: &mut Option<Vec<Copied>>,
    ) -> io::Result<bool> {
        self.check()?;
        self.current(src);
        let meta = src.symlink_metadata()?;
        let target = check_target(dst, approved)?;
        let directory = target.as_ref().is_some_and(Metadata::is_dir);
        let mut all = true;
        if meta.is_dir() {
            if !directory {
                if target.is_some() {
                    self.trash.send(dst)?;
                }
                fs::create_dir(dst)?;
                own(dst, copied.is_some().then_some(&meta));
            }
            self.advance(1, 0);
            let parent_id = Stamp::new(&dst.symlink_metadata()?);
            let mut entries = fs::read_dir(src)?.collect::<io::Result<Vec<_>>>()?;
            entries.sort_by_key(|e| e.file_name());
            for child in entries {
                self.check()?;
                let path = child.path();
                let mut dest = dst.join(child.file_name());
                let mut approved = None;
                if let Ok(m) = dest.symlink_metadata() {
                    if m.is_dir() && child.file_type()?.is_dir() {
                        approved = Some(Stamp::new(&m));
                    } else {
                        match self.conflict(&path, &dest)?.as_str() {
                            "renomear" => dest = free(&dest),
                            "substituir" => approved = Some(Stamp::new(&m)),
                            _ => {
                                all = false;
                                continue;
                            }
                        }
                    }
                }
                if !parent_id.same(&dst.symlink_metadata()?) {
                    return Err(err("Destination folder changed"));
                }
                all &= self.copy(&path, &dest, approved.as_ref(), copied)?;
            }
            if !directory {
                let dir = File::options()
                    .read(true)
                    .custom_flags((OFlags::NOFOLLOW | OFlags::DIRECTORY).bits() as i32)
                    .open(dst)?;
                if !parent_id.same(&dir.metadata()?) {
                    return Err(err("Destination folder changed"));
                }
                preserve(&dir, &meta, src)?;
            }
        } else if meta.is_symlink() {
            let value = fs::read_link(src)?;
            if target.is_some() {
                check_target(dst, approved)?;
                self.trash.send(dst)?;
            }
            symlink(value, dst)?;
            own(dst, copied.is_some().then_some(&meta));
            self.advance(1, meta.len());
        } else if meta.is_file() {
            let mut input = File::options()
                .read(true)
                .custom_flags((OFlags::NOFOLLOW | OFlags::NONBLOCK).bits() as i32)
                .open(src)?;
            if !Stamp::new(&meta).same(&input.metadata()?) {
                return Err(err("Source changed"));
            }
            let mut tmp =
                tempfile::NamedTempFile::new_in(dst.parent().ok_or_else(|| err("No parent"))?)?;
            let mut buf = vec![0; 1024 * 1024];
            loop {
                self.check()?;
                let n = input.read(&mut buf)?;
                if n == 0 {
                    break;
                }
                tmp.write_all(&buf[..n])?;
                self.advance(0, n as u64);
            }
            if Stamp::new(&meta) != Stamp::new(&input.metadata()?) {
                return Err(err("Source changed"));
            }
            // The owner first: a new one clears the bits that preserve sets.
            own(tmp.path(), copied.is_some().then_some(&meta));
            preserve(tmp.as_file(), &meta, src)?;
            tmp.as_file().sync_all()?;
            self.check()?;
            check_target(dst, approved)?;
            if directory {
                self.trash.send(dst)?;
            }
            if let Some(stamp) = approved.filter(|_| !directory) {
                replace(tmp, dst, stamp)?;
            } else {
                tmp.persist_noclobber(dst)?;
            }
            self.advance(1, 0);
        } else {
            return Err(err("Special file cannot be copied"));
        }
        if let Some(entries) = copied {
            entries.push(Copied {
                src: src.into(),
                dst: dst.into(),
                source: Stamp::new(&meta),
                target: Stamp::new(&dst.symlink_metadata()?),
                directory: meta.is_dir(),
            });
        }
        Ok(all)
    }
}

struct Copied {
    src: PathBuf,
    dst: PathBuf,
    source: Stamp,
    target: Stamp,
    directory: bool,
}
impl Copied {
    fn validate(&self, preflight: bool) -> io::Result<()> {
        let m = self.src.symlink_metadata()?;
        if !self.source.same(&m)
            || ((!self.directory || preflight) && Stamp::new(&m) != self.source)
        {
            return Err(err(format!("Source changed: {}", self.src.display())));
        }
        check_target(&self.dst, Some(&self.target))?;
        Ok(())
    }
}
fn check_target(dst: &Path, approved: Option<&Stamp>) -> io::Result<Option<Metadata>> {
    match dst.symlink_metadata() {
        Ok(m) if approved.is_some_and(|s| s == &Stamp::new(&m)) => Ok(Some(m)),
        Err(e) if approved.is_none() && e.kind() == io::ErrorKind::NotFound => Ok(None),
        _ => Err(err(format!("Destination changed: {}", dst.display()))),
    }
}
fn replace(tmp: tempfile::NamedTempFile, dst: &Path, approved: &Stamp) -> io::Result<()> {
    // Exchange keeps the displaced inode recoverable until its identity
    // has been checked. A plain rename would destroy a concurrent edit.
    let exchange = || renameat_with(CWD, tmp.path(), CWD, dst, RenameFlags::EXCHANGE);
    exchange()?;
    if let Err(e) = check_target(tmp.path(), Some(approved)) {
        if exchange().is_err() {
            let saved = tmp.into_temp_path().keep()?;
            return Err(err(format!(
                "{e}. Previous item retained at {}",
                saved.display()
            )));
        }
        return Err(e);
    }
    tmp.close()
}
/// What root moves to another drive keeps its owner, as a rename would. What it
/// copies belongs to the owner of the folder it lands in.
fn own(dst: &Path, moved: Option<&Metadata>) {
    match moved.filter(|_| crate::admin::elevated()) {
        Some(m) => {
            let _ = std::os::unix::fs::lchown(dst, Some(m.uid()), Some(m.gid()));
        }
        None => crate::admin::adopt(dst),
    }
}
fn preserve(dst: &File, m: &Metadata, src: &Path) -> io::Result<()> {
    use xattr::FileExt;
    dst.set_permissions(fs::Permissions::from_mode(m.mode() & 0o777))?;
    dst.set_times(
        fs::FileTimes::new()
            .set_modified(m.modified()?)
            .set_accessed(m.accessed()?),
    )?;
    if let Ok(keys) = xattr::list(src) {
        for key in keys {
            if key.as_encoded_bytes().starts_with(b"user.")
                && let Ok(Some(v)) = xattr::get(src, &key)
            {
                let _ = dst.set_xattr(&key, &v);
            }
        }
    }
    Ok(())
}
fn open_dir(p: &Path) -> io::Result<File> {
    File::options()
        .read(true)
        .custom_flags((OFlags::NOFOLLOW | OFlags::DIRECTORY).bits() as i32)
        .open(p)
}
