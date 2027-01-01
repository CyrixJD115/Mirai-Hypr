//! Agents: who they are, how far each is trusted, what they do now, what is
//! planned for them and what they did.

use super::{Page, Pages};
use crate::Shared;
use crate::den::{self, Den};
use den_core::agents::{ACTS, Act, Mode, MODES, Say};
use den_core::board;
use den_core::runner::{self, Engine, How, Status};
use rt::{App, Handle};
use serde::Deserialize;
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::SystemTime;

#[derive(Default)]
struct Seen {
    /// Whose rules are shown; nothing is all of them.
    who: String,
    /// Those that did something here.
    known: Vec<String>,
    engines: Option<Vec<Status>>,
    stamp: Vec<Option<SystemTime>>,
}

#[derive(Default)]
struct Agents {
    seen: Mutex<Seen>,
    window: OnceLock<Handle>,
}

/// Something about trust. What becomes free without having been said is only
/// done when it is `sure`.
#[derive(Deserialize)]
struct Wish {
    #[serde(default)]
    who: String,
    /// Without one it is about the mode.
    act: Option<Act>,
    say: Option<Say>,
    mode: Option<Mode>,
    #[serde(default)]
    sure: bool,
}

#[derive(Deserialize)]
struct Task {
    task: String,
    #[serde(rename = "with")]
    engine: Engine,
    trust: Mode,
    /// Now, without one.
    #[serde(default)]
    when: String,
}

fn all_of(who: &str) -> Option<&str> {
    Some(who).filter(|w| !w.is_empty())
}

/// Rows with a key that stays while others come before them.
fn keyed(rows: Value) -> Vec<Value> {
    let mut all: Vec<Value> = if let Value::Array(a) = rows { a } else { vec![] };
    let mut seen = std::collections::HashMap::<String, u32>::new();
    // They are newest first; the oldest of two alike keeps its key.
    for r in all.iter_mut().rev() {
        let key = format!("{} {} {}", r["at"], r["agent"].as_str().or(r["by"].as_str()).or(r["of"].as_str()).unwrap_or_default(), r["what"].as_str().or(r["task"].as_str()).or(r["name"].as_str()).unwrap_or_default());
        let n = seen.entry(key.clone()).or_default();
        *n += 1;
        r["key"] = format!("{key} {n}").into();
    }
    all
}

/// QML keeps the name `id` for itself.
fn named(rows: Value, to: &str) -> Value {
    let one = |mut r: Value| {
        r[to] = r["id"].take();
        r.as_object_mut().map(|o| o.remove("id"));
        r
    };
    if let Value::Array(a) = rows { a.into_iter().map(one).collect() } else { json!([]) }
}

impl Agents {
    fn seen(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// The trust that is set, which is quick, and the engines as far as they are known.
    fn trust(&self, den: &Den, rt: &Handle) {
        let s = self.seen();
        let p = den.store.policy();
        let mut names: Vec<&str> = s.known.iter().map(String::as_str).chain(p.each.keys().map(String::as_str)).collect();
        names.sort_unstable();
        names.dedup();
        let who = all_of(&s.who).filter(|w| names.contains(w));
        let acts: Vec<Value> = ACTS.iter().map(|(act, title, help)| {
            let (chosen, bare) = p.chosen(who, *act);
            json!({ "act": act, "title": title, "help": help, "chosen": chosen, "bare": bare, "now": p.say(who.unwrap_or_default(), *act) })
        }).collect();
        rt.set("agents", json!({
            "who": who.unwrap_or_default(),
            "names": names.iter().map(|n| json!({ "name": n, "own": p.each.contains_key(*n) })).collect::<Vec<_>>(),
            "mode": who.map_or(Some(p.mode), |w| p.each.get(w).and_then(|o| o.mode)),
            // From careful to free.
            "modes": MODES.iter().rev().collect::<Vec<_>>(),
            "acts": acts,
            "engines": s.engines,
        }));
    }

    /// What goes on, if any of its files is another one than before.
    fn board(&self, den: &Den, rt: &Handle, again: bool) {
        let stamp = board::stamp();
        {
            let mut s = self.seen();
            if !again && s.stamp == stamp {
                return;
            }
            s.stamp = stamp;
        }
        let mut b = serde_json::to_value(board::look_in(&den.store)).unwrap_or_default();
        let did = keyed(b["did"].take());
        {
            let mut s = self.seen();
            s.known = did.iter().filter_map(|e| e["agent"].as_str()).map(str::to_owned).collect();
        }
        rt.list("agent-asks", "key", &named(b["asks"].take(), "key"));
        rt.list("agent-work", "key", &named(b["working"].take(), "key"));
        rt.list("agent-plans", "key", &named(b["plans"].take(), "key"));
        rt.list("agent-did", "key", &did[..did.len().min(25)]);
        rt.list("agent-runs", "key", &keyed(b["runs"].take()));
        rt.list("agent-changes", "key", &keyed(named(b["changes"].take(), "of")));
        rt.set("agentsHere", &b["agents"]);
    }

    fn wish(&self, den: &mut Den, w: &Wish) -> Result<Value, String> {
        let who = all_of(&w.who);
        let old = den.store.policy().clone();
        let mut new = old.clone();
        let (name, meant) = match w.act {
            Some(act) => (new.set_act(who, act, w.say), w.say == Some(Say::Allow)),
            None => (new.set_mode(who, w.mode), false),
        };
        let freed = if meant { vec![] } else { old.freed(&new) };
        if !w.sure && !freed.is_empty() {
            return Ok(json!({ "frees": freed.iter().map(|(n, acts)| json!([n, acts.iter().map(|a| a.title()).collect::<Vec<_>>()])).collect::<Vec<_>>() }));
        }
        den.store.set_policy(&name, &new)?;
        let whom = who.unwrap_or("agents");
        let said = w.act.map(|act| {
            let what = act.title();
            match new.say(who.unwrap_or_default(), act) {
                Say::Allow => format!("{what}: free now for {whom}."),
                Say::Ask => format!("{what}: {whom} must ask."),
                Say::Deny => format!("{what}: never for {whom}."),
            }
        });
        Ok(json!({ "said": said }))
    }

    fn give(den: &mut Den, t: Task) -> Result<String, String> {
        let how = How { engine: t.engine, trust: t.trust, ..How::default() };
        let task = t.task.trim();
        if task.is_empty() {
            return Err("say what it shall do".into());
        }
        runner::possible(&how)?;
        if t.when.trim().is_empty() {
            // A program of its own: it goes on when this window closes.
            den::call(&["agent", "run", "--tell", "--with", how.engine.id(), "--trust", runner::trust_word(how.trust), "--", task], false)?;
            return Ok(String::new());
        }
        let mut all = den.store.reactions().to_vec();
        let r = board::plan(&all, &t.when, task, how)?;
        let (id, name) = (r.id.clone(), format!("Plan {}", r.name));
        all.push(r);
        let next = board::plans(&all, &board::Diary::default(), den_core::when::now()).into_iter().find(|p| p.id == id).map(|p| p.next).unwrap_or_default();
        den.store.set_reactions(&name, &all)?;
        Ok(format!("Planned for {next}."))
    }

    /// Switch a plan, forget it or do it now.
    fn plan(den: &mut Den, id: &str, what: &str) -> Result<String, String> {
        let mut all = den.store.reactions().to_vec();
        let i = all.iter().position(|r| r.id == id && board::is_task(r)).ok_or("that plan is gone")?;
        let name = all[i].name.clone();
        match what {
            "now" => {
                if board::working().iter().any(|w| w.1.by == name) {
                    return Err("it is at work already".into());
                }
                den.store.flush();
                den::call(&["agent", "now", id], false)?;
                return Ok(String::new());
            }
            "forget" => {
                all.remove(i);
                den.store.set_reactions(&format!("Removing: {name}"), &all)?;
                return Ok("The plan is gone.".into());
            }
            _ => all[i].off = what == "off",
        }
        den.store.set_reactions(&format!("{name} {what}"), &all)?;
        Ok(String::new())
    }
}

impl Page for Agents {
    fn open(&self, den: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.board(den, rt, true);
    }

    fn show(&self, den: &Den, rt: &Handle) {
        self.board(den, rt, false);
        self.trust(den, rt);
    }

    fn follow(&self, _den: &Den) -> Vec<PathBuf> {
        board::files().into()
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Agents::default());
    let p = page.clone();
    app = s.on(app, "agents.pick", move |_, who: String| {
        p.seen().who = who;
        Ok(())
    });
    let p = page.clone();
    app = s.on(app, "agents.trust", move |den, w: Wish| p.wish(den, &w));
    app = s.on(app, "agents.give", |den, t: Task| Agents::give(den, t));
    app = s.on(app, "agents.plan", |den, (id, what): (String, String)| Agents::plan(den, &id, &what));
    app = s.on(app, "agents.answer", |_, (id, word): (String, String)| board::answer(&id, &word));
    app = s.on(app, "agents.stop", |_, id: String| board::stop(&id));
    // A program that is gone does not say so.
    let p = page.clone();
    app = s.slow(app, "agents.look", move |s, _, _: Value| {
        if let Some(rt) = p.window.get() {
            p.board(&s.lock(), rt, true);
        }
        Ok(())
    });
    let p = page.clone();
    app = s.slow(app, "agents.engines", move |s, _, _: Value| {
        let all = runner::statuses();
        p.seen().engines = Some(all);
        if let Some(rt) = p.window.get() {
            p.trust(&s.lock(), rt);
        }
        Ok(())
    });
    let p = page.clone();
    app = s.slow(app, "agents.connect", move |s, _, (id, on): (String, bool)| {
        let engine = Engine::named(&id)?;
        den::call(&["agent", if on { "connect" } else { "disconnect" }, engine.id()], true)?;
        let now = runner::status(engine);
        if let Some(e) = p.seen().engines.iter_mut().flatten().find(|e| e.id == now.id) {
            *e = now;
        }
        if let Some(rt) = p.window.get() {
            p.trust(&s.lock(), rt);
        }
        Ok(format!("Done. {} {} the desktop's tools from its next start.", engine.title(), if on { "has" } else { "is without" }))
    });
    all.push(("Agents", page));
    app
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rows_keep_their_keys() {
        let e = |at: u64, what: &str| json!({ "at": at, "agent": "a", "what": what });
        let old = keyed(json!([e(2, "x"), e(1, "x"), e(1, "x")]));
        let new = keyed(json!([e(2, "x"), e(2, "x"), e(1, "x"), e(1, "x")]));
        let keys = |v: &[Value]| v.iter().map(|r| r["key"].clone()).collect::<Vec<_>>();
        assert_eq!(keys(&old), keys(&new)[1..]);
        assert_eq!(keys(&new).iter().map(Value::to_string).collect::<std::collections::BTreeSet<_>>().len(), 4);
    }
}
