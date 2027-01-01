//! The program that holds the recorder: `pawprint record keep`.

use super::join::{self, Plan};
use super::way::{self, Ears, Piece, Way};
use super::{Film, Order, Said, door, lock_file, millis, note};
use crate::take::{self, Found};
use crate::{Choices, keep as files};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, VecDeque};
use std::fs::File;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::os::unix::process::{CommandExt, ExitStatusExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::Ordering::Relaxed;
use std::sync::mpsc::{Receiver, Sender, channel};
use std::time::{Duration, Instant};

enum Event {
    Asked(String, UnixStream),
    /// A recorder is gone: of which part, its number, and whether something killed it.
    Ended(usize, u32, bool),
    /// The session ends, or someone wants us to.
    Told,
}

struct Keeper {
    film: Film,
    plan: Plan,
    pieces: Vec<Piece>,
    ears: Ears,
    way: Way,
    /// How many times it was begun: once, and again after each pause.
    part: usize,
    running: Vec<u32>,
    hear: Receiver<Event>,
    tell: Sender<Event>,
    /// What came while something else was waited for.
    later: VecDeque<Event>,
    _lock: File,
    /// Its plan. As long as this is locked nobody rescues it.
    _plan: File,
}

fn say(said: &Said) {
    let mut out = std::io::stdout();
    let _ = serde_json::to_writer(&mut out, said).map_err(std::io::Error::from).and_then(|()| writeln!(out)).and_then(|()| out.flush());
}

/// Reads what is wanted, makes the film, and stays until it is done.
pub fn keep() -> Result<(), String> {
    let mut words = String::new();
    std::io::stdin().read_to_string(&mut words).map_err(|e| e.to_string())?;
    let order: Order = serde_json::from_str(&words).map_err(|_| "Pawprint starts this by itself, to hold the recorder".to_owned())?;
    let mut k = match Keeper::begin(&order) {
        Ok(k) => k,
        Err(e) => {
            say(&Said::Error(e));
            return Ok(());
        }
    };
    say(&Said::Film(Box::new(k.film.clone())));
    let end = k.run();
    k.finish(end);
    rescue();
    Ok(())
}

fn hold() -> Result<File, String> {
    let dir = crate::runtime_dir();
    std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let lock = File::create(lock_file()).map_err(|e| e.to_string())?;
    // Whoever only looks whether there is a film has it for a moment too.
    for _ in 0..10 {
        if lock.try_lock().is_ok() {
            return Ok(lock);
        }
        std::thread::sleep(Duration::from_millis(30));
    }
    Err(super::BUSY.into())
}

/// The plan in a film's folder, for the one who works on it.
fn claim(work: &Path) -> Option<File> {
    File::open(work.join("plan.json")).ok().filter(|f| f.try_lock().is_ok())
}

/// SIGTERM and the like end the film instead of us. A thread waits for them; every other has them blocked.
fn mind_signals(tell: Sender<Event>) {
    // SAFETY: only fills in and uses a set of its own.
    let set = unsafe {
        let mut set: libc::sigset_t = std::mem::zeroed();
        libc::sigemptyset(&raw mut set);
        for s in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] {
            libc::sigaddset(&raw mut set, s);
        }
        libc::pthread_sigmask(libc::SIG_BLOCK, &raw const set, std::ptr::null_mut());
        set
    };
    std::thread::spawn(move || {
        let mut which = 0;
        // SAFETY: the set lives as long as this thread.
        while unsafe { libc::sigwait(&raw const set, &raw mut which) } == 0 && tell.send(Event::Told).is_ok() {}
    });
}

/// Which way worked the last time, for each kind. Asking chips that cannot do it takes a moment.
#[derive(Serialize, Deserialize)]
struct Known {
    way: Way,
    at: u64,
}

fn known_file() -> PathBuf {
    files::cache_dir().join("recorder.json")
}

fn known() -> BTreeMap<String, Known> {
    std::fs::read(known_file()).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default()
}

const WEEK: u64 = 7 * 24 * 3600 * 1000;

impl Keeper {
    fn begin(order: &Order) -> Result<Self, String> {
        let lock = hold()?;
        let (tell, hear) = channel();
        mind_signals(tell.clone());
        let look = take::desk_for(&order.what)?;
        let (place, title) = match take::find(&order.what, &look)? {
            Found::Place(place, title) => (place, title),
            // As it lies there: a film shows the screen, also when the window is moved away.
            Found::Window(t) => (t.place, t.app),
        };
        let pieces = way::pieces(&look, place)?;
        let ears = if way::moving(order.video) { Ears::default() } else { way::ears(order.sound)? };
        let rate = look.screens.iter().find(|s| s.name == pieces[0].screen).map_or(60.0, |s| s.rate);
        let fps = if order.fps > 0 { order.fps } else { (rate.round() as u32).clamp(1, 240) };
        let mut file = Choices::read().films.join(files::name_for(&title, Some(pieces[0].pixels()))?);
        file.as_mut_os_string().push(format!(".{}", order.video.ending()));
        // Now, and not after an hour of it.
        let folder = file.parent().unwrap_or(Path::new("/"));
        let probe = folder.join(format!(".pawprint-{}", std::process::id()));
        std::fs::create_dir_all(folder).and_then(|()| File::create(&probe)).and_then(|_| std::fs::remove_file(&probe)).map_err(|e| format!("films cannot be kept in {}: {e}", folder.display()))?;
        let now = millis();
        let work = files::cache_dir().join(format!("film-{now}-{}", std::process::id()));
        std::fs::create_dir_all(&work).map_err(|e| format!("{}: {e}", work.display()))?;
        let plan = Plan::new(file.clone(), order.video, fps, &pieces, ears.second.is_some());
        std::fs::write(work.join("plan.json"), serde_json::to_vec(&plan).unwrap_or_default()).map_err(|e| e.to_string())?;
        let mine = claim(&work).ok_or("the film's folder cannot be used")?;
        let film = Film { file, since: now, what: order.what.clone(), paused: false, held: 0, at: 0, sound: order.sound, finishing: false, done: 0.0, keeper: std::process::id(), work };
        let mut k = Self { film, plan, pieces, ears, way: Way::Processor, part: 0, running: vec![], hear, tell, later: VecDeque::new(), _lock: lock, _plan: mine };
        k.first().inspect_err(|_| { let _ = std::fs::remove_dir_all(&k.film.work); })?;
        k.listen()?;
        k.write();
        Ok(k)
    }

    /// The first part, by the best way that works.
    fn first(&mut self) -> Result<(), String> {
        let video = if self.pieces.len() > 1 && self.plan.video == crate::choice::Video::Webm { crate::choice::Video::Mp4 } else { self.plan.video };
        let name = video.ending();
        let mut ways = way::ways(&self.pieces, video);
        // Small areas never go to a chip, which says nothing about larger ones.
        let choice = ways.len() > 1;
        let mut all = known();
        let last = all.get(name).filter(|k| millis().saturating_sub(k.at) < WEEK).map(|k| k.way.clone());
        // Only one that would be tried anyway: the chip may be gone.
        let sure = last.filter(|l| ways.contains(l));
        if let Some(l) = &sure {
            ways.retain(|w| w != l);
            ways.insert(0, l.clone());
        }
        let mut why = String::new();
        for way in ways {
            self.way = way;
            // A chip that cannot do it says so with the first pictures.
            let trial = if sure.as_ref() == Some(&self.way) { 150 } else if self.way == Way::Processor { 300 } else { 900 };
            match self.roll(Duration::from_millis(trial)) {
                Ok(()) => {
                    if choice && sure.as_ref() != Some(&self.way) {
                        all.insert(name.into(), Known { way: self.way.clone(), at: millis() });
                        let _ = den_core::desktop::write(&known_file(), &serde_json::to_vec(&all).unwrap_or_default());
                    }
                    return Ok(());
                }
                Err(e) if e.contains("not installed") => return Err(e),
                Err(e) => why = e,
            }
        }
        Err(why)
    }

    fn log(&self, part: usize, piece: usize) -> PathBuf {
        self.film.work.join(format!("{part}-{piece}.log"))
    }

    /// What the recorder said last, for people.
    fn why(&self, part: usize, killed: bool) -> String {
        if killed {
            return "the recorder crashed, or something ended it".into();
        }
        let said = (0..self.pieces.len()).filter_map(|i| std::fs::read_to_string(self.log(part, i)).ok());
        let bad = |l: &&str| ["error", "fail", "invalid", "no ", "cannot", "could", "not "].iter().any(|w| l.to_lowercase().contains(w)) && !l.contains("on the fly");
        said.filter_map(|all| all.lines().map(str::trim).filter(|l| !l.is_empty()).rfind(bad).map(str::to_owned)).next().map_or_else(|| "the recorder ended by itself".into(), |l| format!("the recorder ended: {}", l.chars().take(160).collect::<String>()))
    }

    /// Lets the recorders run, and waits until there is something of each. `trial` is how long
    /// they have to last before they are believed.
    fn roll(&mut self, trial: Duration) -> Result<(), String> {
        let (part, video) = (self.part, self.plan.video);
        let several = self.pieces.len() > 1;
        let of = if several && video == crate::choice::Video::Webm { crate::choice::Video::Mp4 } else { video };
        self.running.clear();
        for (i, piece) in self.pieces.clone().iter().enumerate() {
            let file = join::piece_file(&self.film.work, part, i);
            let _ = std::fs::remove_file(&file);
            let sound = self.ears.first.as_deref().filter(|_| i == 0);
            let mut c = Command::new("wf-recorder");
            c.args(way::arguments(piece, &file, &self.way, of, self.plan.fps, sound));
            self.spawn(c, "wf-recorder", &self.log(part, i))?;
        }
        if let Some(from) = &self.ears.second {
            let mut c = Command::new("ffmpeg");
            c.args(["-nostdin", "-v", "error", "-y", "-f", "pulse", "-i", from, "-c:a", "libopus", "-b:a", "128k", "-f", "matroska"]).arg(join::second_file(&self.film.work, part));
            self.spawn(c, "ffmpeg", &self.film.work.join(format!("{part}-second.log")))?;
        }
        let there = |k: &Self| (0..k.pieces.len()).all(|i| join::piece_file(&k.film.work, part, i).exists());
        let (end, mut since) = (Instant::now() + Duration::from_secs(6), None);
        loop {
            if since.is_none() && there(self) {
                since = Some((Instant::now(), millis()));
            }
            if let Some((_, at)) = since.filter(|(s, _)| s.elapsed() >= trial) {
                if part == 0 { self.film.since = at }
                return Ok(());
            }
            if Instant::now() > end {
                self.halt();
                return Err("the recorder does not begin".into());
            }
            match self.hear.recv_timeout(Duration::from_millis(15)) {
                Ok(Event::Ended(p, id, killed)) if p == part && self.running.contains(&id) => {
                    self.running.retain(|r| *r != id);
                    self.halt();
                    return Err(self.why(part, killed));
                }
                Ok(Event::Ended(..)) | Err(_) => {}
                Ok(other) => self.later.push_back(other),
            }
        }
    }

    fn spawn(&mut self, mut c: Command, name: &str, log: &Path) -> Result<(), String> {
        let log = File::create(log).map_err(|e| format!("{}: {e}", log.display()))?;
        c.stdin(Stdio::null()).stdout(Stdio::null()).stderr(log);
        // SAFETY: only calls that are allowed between fork and exec. It is to be stopped as
        // usual when we are killed, and to hear signals that are blocked here.
        unsafe {
            c.pre_exec(|| {
                let mut none: libc::sigset_t = std::mem::zeroed();
                libc::sigemptyset(&raw mut none);
                libc::sigprocmask(libc::SIG_SETMASK, &raw const none, std::ptr::null_mut());
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGINT);
                Ok(())
            });
        }
        let mut child = c.spawn().map_err(|e| {
            self.halt();
            let what = crate::missing(name, &e);
            if name == "wf-recorder" && what.contains("not installed") { format!("{what}. It makes the films. In a terminal: sudo pacman -S wf-recorder") } else { what }
        })?;
        let (id, part, tell) = (child.id(), self.part, self.tell.clone());
        self.running.push(id);
        std::thread::spawn(move || {
            let killed = child.wait().is_ok_and(|s| s.signal().is_some());
            let _ = tell.send(Event::Ended(part, id, killed));
        });
        Ok(())
    }

    /// Ends the recorders of this part, so that their files are whole.
    fn halt(&mut self) {
        let mut end = Instant::now() + Duration::from_secs(8);
        let send = |all: &[u32], signal| for id in all {
            // SAFETY: a child of ours that was not waited for yet, or just now.
            unsafe { libc::kill(*id as i32, signal) };
        };
        send(&self.running, libc::SIGINT);
        let mut hard = false;
        while !self.running.is_empty() {
            match self.hear.recv_timeout(end.saturating_duration_since(Instant::now())) {
                Ok(Event::Ended(_, id, _)) => self.running.retain(|r| *r != id),
                Ok(other) => self.later.push_back(other),
                Err(_) if hard => break,
                Err(_) => {
                    send(&self.running, libc::SIGKILL);
                    (hard, end) = (true, Instant::now() + Duration::from_secs(2));
                }
            }
        }
        self.running.clear();
    }

    fn listen(&self) -> Result<(), String> {
        let _ = std::fs::remove_file(door());
        let l = UnixListener::bind(door()).map_err(|e| format!("{}: {e}", door().display()))?;
        let tell = self.tell.clone();
        std::thread::spawn(move || {
            for s in l.incoming().map_while(Result::ok) {
                let _ = s.set_read_timeout(Some(Duration::from_secs(1)));
                let mut line = String::new();
                if BufReader::new(&s).read_line(&mut line).is_ok() && tell.send(Event::Asked(line.trim().into(), s)).is_err() {
                    return;
                }
            }
        });
        Ok(())
    }

    fn write(&self) {
        let _ = den_core::desktop::write(&note(), &serde_json::to_vec(&self.film).unwrap_or_default());
    }

    fn next(&mut self) -> Event {
        self.later.pop_front().or_else(|| self.hear.recv().ok()).unwrap_or(Event::Told)
    }

    /// Until it is to end. Who asked for that waits for the file; and why it ended, if nobody did.
    fn run(&mut self) -> (Vec<(UnixStream, bool)>, Option<String>) {
        loop {
            match self.next() {
                Event::Asked(what, s) => {
                    let said = match what.as_str() {
                        "stop" => return (vec![(s, false)], None),
                        "stop quietly" => return (vec![(s, true)], None),
                        "pause" if !self.film.paused => {
                            self.film.at = millis();
                            self.film.paused = true;
                            self.write();
                            self.halt();
                            self.part += 1;
                            Ok(())
                        }
                        "go on" if self.film.paused => self.roll(Duration::from_millis(150)).map(|()| {
                            self.film.held += millis() - self.film.at;
                            self.film.paused = false;
                            self.write();
                        }),
                        _ => Ok(()),
                    };
                    answer(s, &said.map_or_else(Said::Error, |()| Said::Film(Box::new(self.film.clone()))));
                }
                Event::Ended(part, id, killed) if part == self.part && self.running.contains(&id) => {
                    self.running.retain(|r| *r != id);
                    return (vec![], Some(self.why(part, killed)));
                }
                Event::Ended(..) => {}
                Event::Told => return (vec![], None),
            }
        }
    }

    fn finish(mut self, (mut asked, broke): (Vec<(UnixStream, bool)>, Option<String>)) {
        if !self.film.paused {
            self.film.at = millis();
        }
        self.film.finishing = true;
        self.write();
        self.halt();
        let mut said = Instant::now();
        let (work, plan, sound) = (self.film.work.clone(), self.plan.clone(), self.ears.first.is_some());
        let (began, slow) = (Instant::now(), way::moving(plan.video));
        join::ENOUGH.store(false, Relaxed);
        let made = join::make(&work, &plan, sound, &mut |done| {
            while let Ok(e) = self.hear.try_recv() {
                // A long GIF takes minutes. Who asks again, or ends the session, has the film as it was recorded.
                if slow && began.elapsed() > Duration::from_secs(2) && !matches!(e, Event::Ended(..)) {
                    join::ENOUGH.store(true, Relaxed);
                }
                self.later.push_back(e);
            }
            if said.elapsed() > Duration::from_millis(150) {
                said = Instant::now();
                self.film.done = done;
                self.write();
            }
        });
        let (made, whole) = saved(made, &work, &plan);
        if whole {
            let _ = std::fs::remove_dir_all(&work);
        }
        let _ = std::fs::remove_file(door());
        let _ = std::fs::remove_file(note());
        while let Some(e) = self.later.pop_front().or_else(|| self.hear.try_recv().ok()) {
            if let Event::Asked(what, s) = e {
                asked.push((s, what == "stop quietly"));
            }
        }
        let quiet = asked.iter().any(|a| a.1);
        for (s, _) in asked {
            answer(s, &match &made { Ok(file) => Said::File(file.clone()), Err(e) => Said::Error(e.clone()) });
        }
        // From here on the next one may begin.
        let lasts = self.film.lasts();
        drop(self);
        // Programs that somebody opens from the message are to hear when they shall end.
        hear_signals();
        match (made, broke) {
            (Ok(file), broke) if broke.is_some() || !quiet => announce(&file, lasts, broke.as_deref()),
            (Err(e), broke) if broke.is_some() || !quiet => crate::tell("There is no film", &broke.unwrap_or(e), None),
            _ => {}
        }
    }
}

/// The film, or what was recorded as it is; and whether nothing is left in `work` that is nowhere else.
fn saved(made: Result<PathBuf, String>, work: &Path, plan: &Plan) -> (Result<PathBuf, String>, bool) {
    let Err(e) = made else { return (made, true) };
    let raw = join::spill(work, plan);
    let whole = !join::left(work);
    let e = if whole { e } else { format!("{e}. What was recorded is kept in {}, and the next film or Den's page for screenshots tries again", work.display()) };
    (raw.first().cloned().ok_or(e), whole)
}

/// Undoes what [`mind_signals`] did to this thread, which everything it starts would have as well.
fn hear_signals() {
    // SAFETY: only fills in and uses a set of its own.
    unsafe {
        let mut none: libc::sigset_t = std::mem::zeroed();
        libc::sigemptyset(&raw mut none);
        libc::pthread_sigmask(libc::SIG_SETMASK, &raw const none, std::ptr::null_mut());
    }
}

fn answer(mut s: UnixStream, said: &Said) {
    let _ = serde_json::to_writer(&mut s, said).map_err(std::io::Error::from).and_then(|()| writeln!(s));
}

/// Says that there is a film, with a picture of it and what can be done with it.
fn announce(file: &Path, lasts: Duration, broke: Option<&str>) {
    let s = lasts.as_secs();
    let size = file.metadata().map_or(0, |m| m.len()) as f64 / 1e6;
    let name = file.file_name().unwrap_or_default().to_string_lossy();
    let words = format!("{name}\n{}:{:02} \u{B7} {size:.1} MB", s / 60, s % 60);
    let (title, words) = match broke {
        Some(why) => ("The film ended by itself", format!("{why}\nWhat there was until then is kept: {words}")),
        None => ("Film saved", words),
    };
    let mut c = Command::new("notify-send");
    c.args(["-a", "Pawprint", "--action=play=Play", "--action=show=Folder", "--action=copy=Copy"]);
    if let Ok(thumb) = files::thumb(file) {
        c.arg("-h").arg(format!("string:image-path:{}", thumb.display()));
    }
    c.arg("--").arg(title).arg(words.replace('&', "&amp;").replace('<', "&lt;"));
    let Ok(mut child) = c.stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn() else { return };
    // It answers when the message goes. One that nobody ever closes is not waited for.
    let end = Instant::now() + Duration::from_secs(60);
    while matches!(child.try_wait(), Ok(None)) {
        if Instant::now() > end {
            let _ = child.kill();
        }
        std::thread::sleep(Duration::from_millis(200));
    }
    let mut chosen = String::new();
    let _ = child.stdout.take().map(|mut o| o.read_to_string(&mut chosen));
    let _ = match chosen.trim() {
        "play" => files::open(file),
        "show" => files::show(file),
        "copy" => files::copy_file(file),
        _ => Ok(()),
    };
}

/// Films whose keeper was killed: what there is of them becomes a file after all.
pub fn rescue() -> Vec<PathBuf> {
    let mut out = vec![];
    for e in std::fs::read_dir(files::cache_dir()).into_iter().flatten().flatten().filter(|e| e.file_name().to_string_lossy().starts_with("film-")) {
        let work = e.path();
        // Its keeper lives, or someone else does this already.
        let Some(_mine) = claim(&work) else { continue };
        let plan = std::fs::read(work.join("plan.json")).ok().and_then(|t| serde_json::from_slice::<Plan>(&t).ok());
        // Without a plan nobody knows what it was to be, but not that it was nothing.
        let whole = plan.map_or_else(|| !join::left(&work), |plan| {
            let (made, whole) = saved(join::make(&work, &plan, true, &mut |_| {}), &work, &plan);
            out.extend(made.ok());
            whole
        });
        if whole {
            let _ = std::fs::remove_dir_all(&work);
        }
    }
    if let Some(file) = out.first() {
        crate::tell("A film that was cut short", &format!("What there was of it is kept: {}", file.file_name().unwrap_or_default().to_string_lossy()), files::thumb(file).ok().as_deref());
    }
    out
}
