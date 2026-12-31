//! Agents at work, what they wait for, and what is planned: one place that
//! `den`, the watcher and the shell all read. Small files, one for each thing;
//! those of a program that is gone do not count.

use crate::agents::{Act, Entry};
use crate::events::{Reaction, Step};
use crate::runner::{ENGINES, How, Run};
use crate::settings::Store;
use crate::when::{self, When};
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU32, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

fn dir() -> PathBuf {
    crate::state_dir().join("agents-now")
}

/// When a process began, so that a number used again is not taken for it.
fn born(pid: u32) -> Option<String> {
    let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    stat.rsplit_once(')')?.1.split_whitespace().nth(19).map(str::to_owned)
}

#[derive(Serialize, Deserialize)]
struct Held<T> {
    pid: u32,
    born: String,
    #[serde(flatten)]
    it: T,
}

/// A thing that is there as long as this is kept.
pub struct Card<T: Serialize> {
    pub id: String,
    kind: &'static str,
    it: T,
}

impl<T: Serialize> Card<T> {
    fn new(kind: &'static str, it: T) -> Self {
        static NEXT: AtomicU32 = AtomicU32::new(0);
        // The time, too: an answer to an earlier program's question is not one to ours.
        let since = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis());
        let c = Self { id: format!("{}-{}-{since}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed)), kind, it };
        c.write();
        c
    }

    fn write(&self) {
        let pid = std::process::id();
        let held = Held { pid, born: born(pid).unwrap_or_default(), it: &self.it };
        if let Ok(text) = serde_json::to_vec(&held) {
            let _ = crate::desktop::write(&dir().join(format!("{}.{}", self.id, self.kind)), &text);
        }
    }

    pub fn change(&mut self, with: impl FnOnce(&mut T)) {
        with(&mut self.it);
        self.write();
    }

    fn word_file(&self) -> PathBuf {
        dir().join(format!("{}.word", self.id))
    }

    /// What the user said to it from elsewhere, once.
    pub fn word(&self) -> Option<String> {
        let w = std::fs::read_to_string(self.word_file()).ok()?;
        let _ = std::fs::remove_file(self.word_file());
        Some(w.trim().to_owned())
    }

    /// Where a stop is written, for a thread that has only the path.
    pub fn stop_file(&self) -> PathBuf {
        self.word_file()
    }
}

impl<T: Serialize> Drop for Card<T> {
    fn drop(&mut self) {
        let _ = std::fs::remove_file(dir().join(format!("{}.{}", self.id, self.kind)));
        let _ = std::fs::remove_file(self.word_file());
    }
}

fn all<T: DeserializeOwned>(kind: &str) -> Vec<(String, T)> {
    let mut out: Vec<(String, T)> = std::fs::read_dir(dir()).into_iter().flatten().flatten().filter_map(|e| {
        let path = e.path();
        if path.extension()? != kind {
            return None;
        }
        let held: Held<T> = serde_json::from_slice(&std::fs::read(&path).ok()?).ok()?;
        if born(held.pid).is_none_or(|b| b != held.born) {
            let _ = std::fs::remove_file(path);
            return None;
        }
        Some((path.file_stem()?.to_str()?.to_owned(), held.it))
    }).collect();
    out.sort_by(|a, b| a.0.cmp(&b.0));
    out
}

fn tell(kind: &str, id: &str, word: &str) -> Result<(), String> {
    // Only what is there: the id becomes a file's name.
    if !all::<serde_json::Value>(kind).iter().any(|(i, _)| i == id) {
        return Err("that is over already".into());
    }
    crate::desktop::write(&dir().join(format!("{id}.word")), word.as_bytes()).map_err(|e| e.to_string())
}

// ---- at work ----

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Work {
    pub at: u64,
    pub by: String,
    #[serde(flatten)]
    pub how: How,
    pub task: String,
    /// The latest tool it used.
    pub step: String,
    pub steps: u32,
}

pub fn begin(by: &str, how: &How, task: &str) -> Card<Work> {
    Card::new("work", Work { at: crate::runner::now(), by: by.into(), how: how.clone(), task: task.chars().take(300).collect(), step: String::new(), steps: 0 })
}

pub fn working() -> Vec<(String, Work)> {
    all("work")
}

pub fn stop(id: &str) -> Result<(), String> {
    tell("work", id, "stop")
}

// ---- asking ----

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Asked {
    pub at: u64,
    pub agent: String,
    pub act: Act,
    pub what: String,
}

pub fn question(agent: &str, act: Act, what: &str) -> Card<Asked> {
    Card::new("ask", Asked { at: crate::runner::now(), agent: agent.into(), act, what: what.into() })
}

pub fn answer(id: &str, word: &str) -> Result<(), String> {
    if !["yes", "always", "no"].contains(&word) {
        return Err("answer yes, always or no".into());
    }
    tell("ask", id, word)
}

// ---- plans ----

/// Minutes that a task may start late, such as after the computer slept.
pub const LATE: i64 = 12 * 60;

/// Up to when each time has been looked at, in minutes on the wall.
#[derive(Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Diary {
    seen: BTreeMap<String, i64>,
    /// Times that went by unused, such as with the computer off.
    missed: BTreeMap<String, i64>,
}

fn key(r: &Reaction) -> String {
    format!("{} {} {}", r.id, r.about, r.name)
}

pub fn is_task(r: &Reaction) -> bool {
    r.steps.iter().any(|s| matches!(s, Step::Agent { .. }))
}

impl Diary {
    fn file() -> PathBuf {
        crate::state_dir().join("plans.json")
    }

    pub fn open() -> Self {
        std::fs::read(Self::file()).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default()
    }

    /// Which of these are to start now. Only one of several watchers gets each.
    pub fn claim<'a>(all: &'a [Reaction], now: i64, free: impl Fn(&Reaction) -> bool) -> Vec<&'a Reaction> {
        let file = Self::file();
        let _ = file.parent().map(std::fs::create_dir_all);
        let lock = std::fs::File::create(file.with_extension("lock"));
        let _held = lock.as_ref().map(std::fs::File::lock);
        let mut diary = Self::open();
        let due = all.iter().filter(|r| r.on == "time" && diary.due(r, now, || free(r))).collect();
        diary.tidy(now);
        // Before anything starts: what fails is not tried again and again.
        diary.save();
        due
    }

    fn save(&self) {
        if let Ok(t) = serde_json::to_vec(self) {
            let _ = crate::desktop::write(&Self::file(), &t);
        }
    }

    /// Whether its time has come since the last look. `free` is asked when it
    /// has, whether a task could start now; otherwise it stays due.
    fn due(&mut self, r: &Reaction, now: i64, free: impl Fn() -> bool) -> bool {
        let Ok(when) = When::read(&r.about) else { return false };
        let key = key(r);
        let task = is_task(r);
        let late = if task { LATE } else { 2 };
        let seen = *self.seen.entry(key.clone()).or_insert_with(|| match when {
            // One that was planned while nobody looked.
            When::Once(at) if now - at <= late => (now - 1).min(at - 1),
            _ => now - 1,
        });
        if r.off {
            self.seen.insert(key, now);
            return false;
        }
        // The clock was put back a good deal: do not wait until it is there again.
        if seen > now + 90 {
            self.seen.insert(key, now);
            return false;
        }
        let Some(at) = when.last(now).filter(|at| *at > seen) else { return false };
        if now - at > late {
            self.seen.insert(key.clone(), now);
            self.missed.insert(key, at);
            return false;
        }
        if task && !free() {
            return false;
        }
        self.missed.remove(&key);
        self.seen.insert(key, now);
        true
    }

    fn tidy(&mut self, now: i64) {
        self.seen.retain(|_, t| now - *t < 60 * 24 * 60);
        self.missed.retain(|_, t| now - *t < 60 * 24 * 60);
    }
}

#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Plan {
    pub id: String,
    pub name: String,
    pub when: String,
    /// For people; empty when it will not come again.
    pub next: String,
    pub missed: String,
    pub off: bool,
    pub task: String,
    #[serde(flatten)]
    pub how: How,
}

pub fn plans(all: &[Reaction], diary: &Diary, now: i64) -> Vec<Plan> {
    let mut out: Vec<(i64, Plan)> = all.iter().filter(|r| r.on == "time").filter_map(|r| {
        let (task, how) = r.steps.iter().find_map(|s| if let Step::Agent { task, how } = s { Some((task.clone(), how.clone())) } else { None })?;
        let next = When::read(&r.about).ok().and_then(|w| w.next(now));
        let say = |t: Option<i64>| t.map_or_else(String::new, |t| when::said(t, now));
        Some((next.unwrap_or(i64::MAX), Plan { id: r.id.clone(), name: r.name.clone(), when: r.about.clone(), next: say(next), missed: say(diary.missed.get(&key(r)).copied()), off: r.off, task, how }))
    }).collect();
    out.sort_by_key(|p| (p.1.off, p.0));
    out.into_iter().map(|p| p.1).collect()
}

/// A reaction that gives a task at a time.
pub fn plan(all: &[Reaction], when: &str, task: &str, how: How) -> Result<Reaction, String> {
    let task = task.trim();
    if task.is_empty() {
        return Err("say what it shall do".into());
    }
    let first = task.lines().next().unwrap_or_default();
    let name = if first.chars().count() > 40 { first.chars().take(39).collect::<String>() + "…" } else { first.to_owned() };
    let r = Reaction { id: Reaction::fresh_id(all), name, on: "time".into(), about: when.split_whitespace().collect::<Vec<_>>().join(" "), steps: vec![Step::Agent { task: task.into(), how }], off: false };
    r.check()?;
    r.still_to_come()?;
    Ok(r)
}

// ---- all of it ----

#[derive(Serialize)]
struct With<T> {
    id: String,
    #[serde(flatten)]
    it: T,
}

#[derive(Serialize)]
struct Question {
    id: String,
    #[serde(flatten)]
    it: Asked,
    wants: &'static str,
}

#[derive(Serialize)]
struct Undoable {
    id: String,
    name: String,
    at: u64,
}

#[derive(Serialize)]
struct Who {
    id: &'static str,
    title: &'static str,
}

#[derive(Serialize)]
pub struct Board {
    asks: Vec<Question>,
    working: Vec<With<Work>>,
    plans: Vec<Plan>,
    /// Newest first.
    runs: Vec<Run>,
    did: Vec<Entry>,
    changes: Vec<Undoable>,
    agents: Vec<Who>,
}

/// What it is made from.
pub fn files() -> [PathBuf; 6] {
    let state = crate::state_dir();
    [dir(), state.join("plans.json"), state.join("agent-runs.jsonl"), state.join("den-history.json"), crate::agents::log_file(), crate::config_dir().join("furarchy/reactions.json")]
}

/// Changes when something on the board may have; cheap enough to ask often.
pub fn stamp() -> Vec<Option<SystemTime>> {
    files().iter().map(|f| f.metadata().and_then(|m| m.modified()).ok()).collect()
}

pub fn look() -> Board {
    look_in(&Store::open())
}

pub fn look_in(store: &Store) -> Board {
    let did: Vec<Entry> = crate::agents::seen(60).into_iter().rev().collect();
    let runs: Vec<Run> = crate::runner::runs(20).into_iter().rev().collect();
    let who: std::collections::BTreeSet<&str> = did.iter().map(|e| e.agent.as_str()).chain(runs.iter().map(|r| r.by.as_str())).collect();
    let past = store.past();
    let changes = past.iter().enumerate().rev().filter(|(i, c)| {
        // Only the latest change of a thing can be taken back by itself.
        c.name.split_once(": ").is_some_and(|(w, _)| who.contains(w)) && !past[i + 1..].iter().any(|l| l.touches(c))
    }).take(12).map(|(_, c)| Undoable { id: c.id.clone(), name: c.name.clone(), at: c.at }).collect();
    Board {
        asks: all::<Asked>("ask").into_iter().map(|(id, it)| Question { id, wants: it.act.title(), it }).collect(),
        working: working().into_iter().map(|(id, it)| With { id, it }).collect(),
        plans: plans(store.reactions(), &Diary::open(), when::now()),
        agents: ENGINES.iter().filter(|e| crate::runner::installed(e.0)).map(|e| Who { id: e.1, title: e.2 }).collect(),
        runs, did, changes,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn task(when: &str) -> Reaction {
        Reaction { id: "r1".into(), name: "x".into(), on: "time".into(), about: when.into(), steps: vec![Step::Agent { task: "x".into(), how: How::default() }], off: false }
    }

    const NOON: i64 = 20_815 * 24 * 60 + 12 * 60;

    #[test]
    fn a_plan_comes_once_each_time() {
        let (mut d, r) = (Diary::default(), task("12:05"));
        let hits: Vec<i64> = (0..3 * 24 * 60).filter(|m| d.due(&r, NOON + m, || true)).collect();
        assert_eq!(hits, [5, 5 + 1440, 5 + 2880]);
        // A minute that nobody looked at.
        let mut d = Diary::default();
        assert!(!d.due(&r, NOON, || true) && d.due(&r, NOON + 9, || true) && !d.due(&r, NOON + 10, || true));
    }

    #[test]
    fn late_is_better_than_never_but_not_much_later() {
        let r = task("12:05");
        let mut d = Diary::default();
        assert!(!d.due(&r, NOON, || true) && d.due(&r, NOON + 300, || true), "it slept for five hours");
        let mut d = Diary::default();
        assert!(!d.due(&r, NOON, || true) && !d.due(&r, NOON + 20 * 60, || true) && d.missed.len() == 1);
        // A message that comes hours late helps nobody.
        let note = Reaction { steps: vec![Step::Notify { words: "x".into() }], ..task("12:05") };
        let mut d = Diary::default();
        assert!(!d.due(&note, NOON, || true) && !d.due(&note, NOON + 300, || true));
    }

    #[test]
    fn waits_for_a_free_place_and_starts_only_once() {
        let r = task("12:05");
        let mut d = Diary::default();
        assert!(!d.due(&r, NOON, || true) && !d.due(&r, NOON + 5, || false) && d.due(&r, NOON + 6, || true) && !d.due(&r, NOON + 7, || true));
        // Switched on again later, it does not make up for what was.
        let off = Reaction { off: true, ..r.clone() };
        let mut d = Diary::default();
        assert!(!d.due(&r, NOON, || true) && !d.due(&off, NOON + 6, || true) && !d.due(&r, NOON + 7, || true));
        // Summer time ends: the same hour comes twice.
        let mut d = Diary::default();
        assert!(!d.due(&r, NOON, || true) && d.due(&r, NOON + 5, || true) && !d.due(&r, NOON - 40, || true) && !d.due(&r, NOON + 5, || true));
    }

    #[test]
    fn a_day_is_a_single_time() {
        // 20815 days after 1970 is 2026-12-28.
        let r = task("2026-12-28 12:00");
        let mut d = Diary::default();
        assert!(d.due(&r, NOON + 10, || true), "planned while nobody looked");
        assert!(!d.due(&r, NOON + 11, || true));
        assert!(!Diary::default().due(&r, NOON + 3 * 1440, || true), "long gone");
    }
}
