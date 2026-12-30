//! FYZEN EXPLORER's operation queue. Only the UI thread owns the queue/undo history.
//! At most one worker mutates the filesystem, with cancellable conflict waits.
use crate::{
    items::{brief, date, size as size_text},
    tr,
};
use rustix::fs::{CWD, RenameFlags, renameat_with};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, VecDeque},
    fs::{self, File, Metadata},
    io::{self, Read, Write},
    os::unix::fs::{MetadataExt, PermissionsExt, symlink},
    path::{Component, Path, PathBuf},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc::{self, Receiver, Sender},
    },
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};
mod archive;
mod batch;
mod metadata;
mod owner;
#[cfg(test)]
mod tests;
mod trash;
mod worker;
pub use archive::compactadores;
pub use metadata::groups;
pub use owner::describe;
use trash::Trash;
pub use trash::{trash_count, trash_dirs, trash_items};

fn strval(v: &Value) -> &str {
    v.as_str().unwrap_or_default()
}
fn paths(v: &Value) -> Vec<PathBuf> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .map(PathBuf::from)
        .filter(|p| valid_path(p))
        .collect()
}
fn valid_path(path: &Path) -> bool {
    path.is_absolute()
        && path.file_name().is_some()
        && !path.components().any(|c| c == Component::ParentDir)
}
fn name(path: &Path) -> &str {
    path.file_name()
        .and_then(|n| n.to_str())
        .unwrap_or_default()
}
fn valid_name(n: &str) -> bool {
    !matches!(n, "" | "." | "..") && !n.contains(['/', '\0'])
}
fn exists(p: &Path) -> bool {
    p.symlink_metadata().is_ok()
}
fn err(s: impl ToString) -> io::Error {
    io::Error::other(s.to_string())
}
fn rename_new(src: &Path, dst: &Path) -> io::Result<()> {
    renameat_with(CWD, src, CWD, dst, RenameFlags::NOREPLACE)?;
    Ok(())
}
/// create_dir_all, for folders that belong to whoever owns the ones around them.
fn make_dirs(path: &Path) -> io::Result<()> {
    if !crate::admin::elevated() || path.is_dir() {
        return fs::create_dir_all(path);
    }
    if let Some(parent) = path.parent() {
        make_dirs(parent)?
    }
    fs::create_dir(path)?;
    crate::admin::adopt(path);
    Ok(())
}
fn now() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |t| t.as_millis() as u64)
}
fn random_id() -> io::Result<String> {
    let mut bytes = [0; 16];
    File::open("/dev/urandom")?.read_exact(&mut bytes)?;
    Ok(format!("{:032x}", u128::from_ne_bytes(bytes)))
}
fn free(path: &Path) -> PathBuf {
    if !exists(path) {
        return path.into();
    }
    // A recursive Linux copy may encounter names that Qt cannot represent.
    // Never collapse distinct byte names to a replacement character.
    if let Some(raw) = path.file_name().filter(|n| n.to_str().is_none()) {
        let mut n = 2u64;
        loop {
            let mut candidate = raw.to_owned();
            candidate.push(format!(" ({n})"));
            let p = path.with_file_name(candidate);
            if !exists(&p) {
                return p;
            }
            n += 1;
        }
    }
    let (base, ext) = batch::parts(name(path));
    let (base, mut n) = base
        .strip_suffix(')')
        .and_then(|s| s.rsplit_once(" ("))
        .and_then(|(b, n)| Some((b, n.parse::<u64>().ok()?.checked_add(1)?)))
        .unwrap_or((base, 2));
    loop {
        let p = path.with_file_name(format!("{base} ({n}){ext}"));
        if !exists(&p) {
            return p;
        }
        n = n.wrapping_add(1);
    }
}

/// Bind confirmations and undo to the object the user actually saw.
#[derive(Debug, Clone, PartialEq, Eq)]
struct Stamp {
    dev: u64,
    ino: u64,
    len: u64,
    modified: (i64, i64),
}
impl Stamp {
    fn new(m: &Metadata) -> Self {
        Self {
            dev: m.dev(),
            ino: m.ino(),
            len: m.len(),
            modified: (m.mtime(), m.mtime_nsec()),
        }
    }
    fn same(&self, m: &Metadata) -> bool {
        self.dev == m.dev() && self.ino == m.ino()
    }
}

enum Change {
    Created(PathBuf, Stamp),
    Moved {
        from: PathBuf,
        to: PathBuf,
        stamp: Stamp,
    },
    Trashed(PathBuf, Stamp),
    Mode(PathBuf, Stamp, u32),
    /// Owner, group and permissions as they were.
    Owner(PathBuf, Stamp, u32, u32, u32),
    Attr(PathBuf, Stamp, &'static str, Option<Vec<u8>>),
}
struct Undo {
    kind: &'static str,
    label: String,
    changes: Vec<Change>,
    /// Set when it is remembered. Tells which of two queues was used last.
    when: u64,
}
impl Undo {
    fn describe(&self, prefix: &str) -> String {
        let n = self.changes.len();
        let suffix = if n == 1 { "um" } else { "varios" };
        tr(&format!("desfazer.{prefix}{}.{suffix}", self.kind))
            .replace("{rotulo}", &self.label)
            .replace("{n}", &n.to_string())
    }
}
struct Ticket {
    kind: &'static str,
    created: Instant,
    targets: Vec<(PathBuf, Stamp)>,
}
struct Job {
    kind: String,

    paths: Vec<PathBuf>,
    args: Value,
    status: Value,
    undo: Option<Undo>,
    delete: Vec<(PathBuf, Stamp)>,
}
enum Message {
    Update(Value),
    Done(Value, Option<Undo>, Value),
}
struct Active {
    cancel: Arc<AtomicBool>,
    reply: Sender<(String, bool)>,
    rx: Receiver<Message>,
    handle: JoinHandle<()>,
    status: Value,
}
#[derive(Default)]
pub struct Ops {
    trash: Trash,
    next: u64,
    pending: VecDeque<Job>,
    active: Option<Active>,
    history: VecDeque<Value>,
    undo: VecDeque<Undo>,
    tickets: HashMap<String, Ticket>,
    events: Vec<Value>,

    dirty: bool,
}
impl Drop for Ops {
    fn drop(&mut self) {
        if let Some(a) = self.active.take() {
            a.cancel.store(true, Ordering::Release);
            let _ = a.handle.join();
        }
    }
}
const JOBS: &[&str] = &[
    "copiar",
    "mover",
    "duplicar",
    "link",
    "lixeira",
    "restaurar",
    "compactar",
    "extrair",
    "renomearLote",
    "desfazer",
    "alterarPermissoesLote",
    "assumirPosse",
];
/// Whether Ops::call answers a method.
pub fn known(method: &str) -> bool {
    const OTHERS: &[&str] = &[
        "novaPasta",
        "novoArquivo",
        "novoLink",
        "novoDeModelo",
        "renomear",
        "prepararApagar",
        "prepararEsvaziar",
        "apagarPermanentemente",
        "esvaziarLixeira",
        "confirmar",
        "cancelar",
        "resolverConflito",
        "limparConcluidas",
        "previaRenomearLote",
        "archiveContents",
        "definirTags",
        "adicionarTag",
        "removerTag",
        "definirComentario",
        "definirAvaliacao",
        "alterarGrupo",
        "alterarPermissoes",
    ];
    JOBS.contains(&method) || OTHERS.contains(&method)
}
impl Ops {
    pub fn number_from(&mut self, first: u64) {
        self.next = first
    }
    /// Let the window offer to repeat something with administrator rights.
    /// The helper that has them has nothing left to offer.
    fn denied(&mut self, method: &str, args: &Value) {
        if !crate::admin::elevated() {
            self.events.push(json!(["negado", method, args]))
        }
    }
    fn start_next(&mut self) {
        if self.active.is_some() {
            return;
        }
        let Some(job) = self.pending.pop_front() else {
            return;
        };
        let (tx, rx) = mpsc::channel();
        let (reply, answers) = mpsc::channel();
        let cancel = Arc::new(AtomicBool::new(false));
        let flag = cancel.clone();
        let trash = self.trash.clone();
        let status = job.status.clone();
        let handle = thread::spawn(move || worker::run(job, trash, tx, answers, flag));
        self.active = Some(Active {
            cancel,
            reply,
            rx,
            handle,
            status,
        });
        self.dirty = true;
    }
    fn remember(&mut self, mut entry: Undo) {
        entry.when = now();
        self.undo.push_back(entry);
        if self.undo.len() > 30 {
            self.undo.pop_front();
        }
        self.dirty = true;
    }
    fn undo_info(&self) -> Value {
        let Some(u) = self.undo.back() else {
            return json!({"pode":false,"rotulo":"","texto":"","efeito":""});
        };
        json!({"pode":true,"quando":u.when,"rotulo":u.label,"texto":tr("op.desfazer").replace("{rotulo}",&u.label),
            "efeito":u.describe("efeito.")})
    }
    pub fn poll(&mut self) -> Vec<Value> {
        if let Some(a) = &mut self.active {
            loop {
                let message = match a.rx.try_recv() {
                    Ok(message) => message,
                    Err(mpsc::TryRecvError::Empty) => break,
                    Err(mpsc::TryRecvError::Disconnected) => {
                        let mut status = a.status.clone();
                        status["estado"] = json!("erro");
                        status["conflito"] = json!({});
                        status["erro"] = json!("File operation worker stopped unexpectedly");
                        let event =
                            json!(["operacaoTerminou", status["id"], "erro", status["erro"], []]);
                        Message::Done(status, None, event)
                    }
                };
                self.dirty = true;
                match message {
                    Message::Update(v) => a.status = v,
                    Message::Done(mut status, undo, event) => {
                        let denied = status["negado"].take();
                        self.history.push_back(status);
                        self.events.push(event);
                        if let Some(method) = denied["metodo"].as_str() {
                            self.denied(method, &denied["args"])
                        }
                        self.events.push(json!(["refresh"]));
                        if let Some(entry) = undo {
                            self.remember(entry)
                        }
                        if let Some(a) = self.active.take() {
                            let _ = a.handle.join();
                        }
                        break;
                    }
                }
            }
        }
        self.start_next();
        // A second conflict can arrive while the first modal is still closing.
        // Re-present outstanding requests on the next UI tick.
        self.dirty |= self
            .active
            .as_ref()
            .is_some_and(|a| a.status["estado"] == "conflito");
        if self.dirty {
            self.dirty = false;
            while self.history.len() > 20 {
                self.history.pop_front();
            }
            let rows: Vec<_> = self
                .history
                .iter()
                .chain(self.active.iter().map(|a| &a.status))
                .chain(self.pending.iter().map(|j| &j.status))
                .collect();
            self.events.insert(
                0,
                json!(["operations", rows, self.active.is_some(), self.undo_info()]),
            );
        }
        std::mem::take(&mut self.events)
    }
    pub fn call(&mut self, method: &str, args: &Value) -> Option<Result<Value, String>> {
        let result = match method {
            "novaPasta" | "novoArquivo" | "novoLink" | "novoDeModelo" => self.create(method, args),
            "renomear" => Ok(json!(match self.rename(args) {
                Ok(()) => String::new(),
                Err(e) => {
                    if e.kind() == io::ErrorKind::PermissionDenied {
                        self.denied(method, args)
                    }
                    e.to_string()
                }
            })),
            "prepararApagar" | "prepararEsvaziar" => self.prepare(method, &args[0]),
            "apagarPermanentemente" | "esvaziarLixeira" | "confirmar" => {
                let token = strval(&args[0]);
                let valid = self.tickets.remove(token).filter(|t| {
                    t.created.elapsed() < Duration::from_secs(60)
                        && (method == "confirmar"
                            || (method == "apagarPermanentemente") == (t.kind == "apagar"))
                });
                let id = match valid {
                    Some(ticket) => self.enqueue(ticket.kind, args, Some(ticket)),
                    None => {
                        self.events
                            .push(json!(["notificar", "aviso", tr("erro.ficha")]));
                        -1
                    }
                };
                Ok(if method == "confirmar" {
                    json!(id > 0)
                } else {
                    json!(id)
                })
            }
            "cancelar" | "resolverConflito" | "limparConcluidas" => {
                self.control(method, args);
                Ok(Value::Null)
            }
            "previaRenomearLote" => Ok(batch::preview(&paths(&args[0]), &args[1])),
            "archiveContents" => archive::contents(Path::new(strval(&args[0]))),
            "definirTags" | "adicionarTag" | "removerTag" | "definirComentario"
            | "definirAvaliacao" => Ok(self.change_tags(method, args)),
            "alterarGrupo" => {
                let (result, denied) = metadata::group(args);
                self.events.push(json!(["refresh"]));
                if denied {
                    self.denied(method, args)
                }
                Ok(result)
            }
            "alterarPermissoes" => Ok(self.mode(args)),
            _ if JOBS.contains(&method) => Ok(json!(self.enqueue(method, args, None))),
            _ => return None,
        };
        if method.starts_with("nov")
            && let Err(e) = &result
            && e.kind() == io::ErrorKind::PermissionDenied
        {
            self.denied(method, args)
        }

        Some(result.map_err(|e| e.to_string()))
    }
    fn control(&mut self, method: &str, args: &Value) {
        self.dirty = true;
        if method == "limparConcluidas" {
            self.history.clear();
            return;
        }
        if let Some(a) = self.active.as_mut().filter(|a| a.status["id"] == args[0]) {
            if method == "cancelar" {
                a.cancel.store(true, Ordering::Release);
            } else if a.status["estado"] == "conflito" {
                let _ = a.reply.send((strval(&args[1]).to_owned(), args[2] == true));
            }
            a.status["conflito"] = json!({});
            a.status["estado"] = json!("rodando");
        } else if method == "cancelar"
            && let Some(i) = self.pending.iter().position(|j| j.status["id"] == args[0])
            && let Some(mut j) = self.pending.remove(i)
        {
            j.status["estado"] = json!("cancelada");
            self.events.push(json!([
                "operacaoTerminou",
                args[0],
                "cancelada",
                j.status["rotulo"],
                []
            ]));
            self.history.push_back(j.status);
            if let Some(undo) = j.undo {
                self.remember(undo)
            }
        }
    }
    fn enqueue(&mut self, method: &str, args: &Value, ticket: Option<Ticket>) -> i64 {
        let mut kind = method;
        let mut list = paths(&args[0]);
        let mut undo = None;
        let mut delete = Vec::new();
        match kind {
            "apagar" | "esvaziar" => {
                let Some(t) = ticket else { return -1 };
                delete = t.targets;
                list = delete.iter().map(|(p, _)| p.clone()).collect();
            }
            "desfazer" => {
                undo = self.undo.pop_back();
                if undo.is_none() {
                    return -1;
                }
            }
            "lixeira" | "restaurar" => {
                let bins = self.trash.bins();
                list.retain(|p| bins.iter().any(|b| b.contains(p)) == (kind == "restaurar"));
            }
            "duplicar" => list.retain(|p| exists(p)),
            "alterarPermissoesLote" => {
                if metadata::apply_mode(0, strval(&args[1]), false).is_none() {
                    return -1;
                }
                kind = "permissoes";
            }
            "assumirPosse" => kind = "posse",
            "compactar" => {
                if archive::format(strval(&args[2])).is_none()
                    || compactadores()["zip"] != true
                    || args[0].as_array().is_none_or(|s| s.len() != list.len())
                {
                    return -1;
                }
            }
            "extrair" => {
                let path = Path::new(strval(&args[0]));
                if !valid_path(path) || archive::extension(name(path)).is_none() {
                    return -1;
                }
                list.push(path.into());
            }
            _ => {}
        }
        if list.is_empty() && undo.is_none() {
            return -1;
        }
        let label = if let Some(u) = &undo {
            tr("op.desfazer").replace("{rotulo}", &u.label)
        } else {
            let base = if list.len() == 1 {
                name(&list[0]).to_owned()
            } else {
                tr("op.nItens").replace("{n}", &list.len().to_string())
            };
            let dst = Path::new(strval(&args[1]));
            tr(&format!("op.{kind}"))
                .replace("{nome}", &base)
                .replace("{destino}", name(dst))
        };
        self.next += 1;
        let status = json!({"id":self.next,"tipo":kind,"rotulo":label,"quando":now(),"estado":"fila","progresso":0.0,
            "feitos":0,"total":list.len(),"bytesTexto":"","velocidade":"","atual":"","erro":"",
            "conflito":{},"desfazivel":false,"criados":[]});
        self.pending.push_back(Job {
            kind: kind.into(),

            paths: list,
            args: args.clone(),
            status,
            undo,
            delete,
        });
        self.dirty = true;
        self.start_next();
        self.next as i64
    }
    fn prepare(&mut self, method: &str, selection: &Value) -> io::Result<Value> {
        self.tickets
            .retain(|_, v| v.created.elapsed() < Duration::from_secs(60));
        let empty = method == "prepararEsvaziar";
        let list = if empty {
            self.trash.paths()
        } else {
            paths(selection)
        };
        let mut bytes = 0;
        let targets: Vec<_> = list
            .into_iter()
            .filter_map(|p| {
                let m = p.symlink_metadata().ok()?;
                if !m.is_dir() {
                    bytes += m.len()
                }
                Some((p, Stamp::new(&m)))
            })
            .collect();
        if targets.is_empty() {
            return Ok(json!({}));
        }
        let token = random_id()?;
        let names: Vec<_> = targets.iter().take(8).map(|(p, _)| name(p)).collect();
        let size = if empty {
            String::new()
        } else {
            size_text(bytes)
        };
        let result =
            json!({"ficha":token,"quantidade":targets.len(),"nomes":names,"tamanhoTexto":size});
        self.tickets.insert(
            token,
            Ticket {
                kind: if empty { "esvaziar" } else { "apagar" },
                created: Instant::now(),
                targets,
            },
        );
        Ok(result)
    }
    fn rename(&mut self, args: &Value) -> io::Result<()> {
        let p = Path::new(strval(&args[0]));
        let n = strval(&args[1]).trim();
        if !valid_path(p) || !valid_name(n) {
            return Err(err(tr("erro.nomeInvalido")));
        }
        let dst = p.with_file_name(n);
        if dst == p {
            return Ok(());
        }
        let stamp = Stamp::new(&p.symlink_metadata()?);
        rename_new(p, &dst).map_err(|e| {
            if e.kind() == io::ErrorKind::AlreadyExists {
                err(tr("erro.jaExiste").replace("{nome}", n))
            } else {
                e
            }
        })?;
        self.remember(Undo {
            kind: "movidos",
            when: 0,
            label: tr("op.renomear").replace("{nome}", name(p)),
            changes: vec![Change::Moved {
                from: p.into(),
                to: dst.clone(),
                stamp,
            }],
        });
        self.events.push(json!(["focus", dst]));
        Ok(())
    }
    fn create(&mut self, method: &str, args: &Value) -> io::Result<Value> {
        let extra = usize::from(matches!(method, "novoLink" | "novoDeModelo"));
        let source = Path::new(strval(&args[0]));
        let parent = Path::new(strval(&args[extra]));
        if !parent.is_absolute() || (extra == 1 && source.as_os_str().is_empty()) {
            return Ok(json!(""));
        }
        let mut n = strval(&args[extra + 1]).trim().to_owned();
        if method == "novoDeModelo" {
            let model = crate::desktop::templates()
                .into_iter()
                .find(|m| m["id"] == args[0])
                .ok_or_else(|| err(tr("erro.modelo")))?;
            if n.is_empty() {
                n = strval(&model["nome"]).to_owned();
            }
        }
        if n.is_empty() {
            n = match method {
                "novaPasta" => tr("op.novaPastaNome"),
                "novoArquivo" => tr("op.novoArquivoNome"),
                _ => name(source),
            }
            .into()
        }
        if method == "novoDeModelo"
            && let Some(ext) = source.extension().and_then(|s| s.to_str())
        {
            let ext = format!(".{ext}");
            if !n.ends_with(&ext) {
                n.push_str(&ext)
            }
        }
        if !valid_name(&n) {
            return Err(err(tr("erro.nomeInvalido")));
        }
        let dst = free(&parent.join(n));
        match method {
            "novaPasta" => fs::create_dir(&dst)?,
            "novoLink" => symlink(source, &dst)?,
            "novoDeModelo" => {
                if !source.is_file() {
                    return Err(err(tr("erro.modelo")));
                }
                let mut tmp = tempfile::NamedTempFile::new_in(parent)?;
                io::copy(&mut File::open(source)?, &mut tmp)?;
                tmp.persist_noclobber(&dst)?;
            }
            _ => {
                File::create_new(&dst)?;
            }
        }
        crate::admin::adopt(&dst);
        self.remember(Undo {
            kind: "criados",
            when: 0,
            label: tr("op.criar").replace("{nome}", name(&dst)),
            changes: vec![Change::Created(
                dst.clone(),
                Stamp::new(&dst.symlink_metadata()?),
            )],
        });
        self.events.push(json!(["itemCriado", dst]));
        self.events.push(json!(["focus", dst]));
        Ok(json!(dst))
    }
}
