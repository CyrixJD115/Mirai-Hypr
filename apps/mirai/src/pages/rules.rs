//! App rules: what single programs do, and which windows a rule is for.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::rules::{self, Edit, SIZES};
use den_core::settings::desk::{EFFECTS, Rule};
use rt::{App, Handle};
use serde::Deserialize;
use serde_json::{Value, json};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

#[derive(Default)]
struct Rules {
    seen: Mutex<Seen>,
    window: OnceLock<Handle>,
}

#[derive(Default)]
struct Seen {
    /// Class and title of what is open; nothing before anyone looked.
    windows: Option<Vec<(String, String)>>,
    /// A rule has no name of its own. These stay with them, so that a card on the
    /// page stays the same one while its rule changes and others go.
    known: Vec<(u64, Rule)>,
    last: u64,
}

impl Seen {
    fn name(&mut self, now: &[Rule]) {
        if self.known.iter().map(|k| &k.1).eq(now) {
            return;
        }
        let mut before = std::mem::take(&mut self.known);
        let mut ids: Vec<Option<u64>> = vec![None; now.len()];
        // First those that did not change, then for the rest the nearest of the same program.
        let same: [fn(&Rule, &Rule) -> bool; 2] = [|a, b| a == b, |a, b| a.app == b.app];
        for like in same {
            for (id, rule) in ids.iter_mut().zip(now).filter(|(id, _)| id.is_none()) {
                *id = before.iter().position(|(_, old)| like(old, rule)).map(|i| before.remove(i).0);
            }
        }
        self.known = ids.into_iter().zip(now).map(|(id, r)| {
            let id = id.unwrap_or_else(|| {
                self.last += 1;
                self.last
            });
            (id, r.clone())
        }).collect();
    }
}

impl Rules {
    fn seen(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

impl Page for Rules {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        rt.set("effects", EFFECTS[..10].iter().map(|(k, n)| json!([k, n])).collect::<Value>());
        rt.set("sizes", SIZES.iter().map(|(n, s)| json!([s, n])).collect::<Value>());
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let all = den.store.rules();
        let mut s = self.seen();
        s.name(all);
        let open = s.windows.as_deref().unwrap_or_default();
        // The newest first.
        let cards: Vec<Value> = s.known.iter().rev().map(|(id, r)| json!({
            "key": id, "app": r.app, "title": r.title, "e": r.effects, "says": rules::says(r), "met": if s.windows.is_some() { json!(rules::met(r, open)) } else { Value::Null },
        })).collect();
        rt.list("rules", "key", &cards);
        rt.set("apps", json!({ "seen": s.windows.is_some(), "open": open.len(), "free": rules::without(open, all), "all": all.len() }));
    }

    fn find(&self, den: &Den, words: &str) -> Vec<Value> {
        den.store.rules().iter().filter(|r| r.app.to_lowercase().contains(words)).map(|r| json!({ "name": r.app, "place": "App rules", "value": "", "row": r.app })).collect()
    }
}

/// What the page asks for. It calls a rule by the name it has there.
#[derive(Deserialize)]
#[serde(tag = "do", rename_all = "lowercase")]
enum Op {
    Add { app: String },
    Remove { key: u64 },
    Effect { key: u64, name: String, value: Value },
    Title { key: u64, title: String },
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Rules::default());
    all.push(("App rules", page.clone()));
    let p = page.clone();
    // Answers which card it was about.
    app = s.on(app, "rules.edit", move |den, op: Op| {
        let mut seen = p.seen();
        seen.name(den.store.rules());
        let at = |key: u64| seen.known.iter().position(|(id, _)| *id == key).ok_or("This rule is gone.");
        let (m, key) = match op {
            Op::Add { app } => (Edit::Add { app }, None),
            Op::Remove { key } => (Edit::Remove { at: at(key)? }, Some(key)),
            Op::Effect { key, name, value } => (Edit::Effect { at: at(key)?, name, value }, Some(key)),
            Op::Title { key, title } => (Edit::Title { at: at(key)?, title }, Some(key)),
        };
        let (name, all) = rules::edit(den.store.rules(), &m).ok_or("Type the class of a program.")?;
        den.store.set_rules(&name, &all)?;
        seen.name(&all);
        Ok(key.or(seen.known.last().map(|k| k.0)))
    });
    // What is open now. Asked when the page is opened, and when somebody comes back to it.
    s.slow(app, "rules.windows", move |s, task, _: Value| {
        let now = rules::windows();
        if task.is_cancelled() {
            return Ok(());
        }
        let den = s.lock();
        page.seen().windows = Some(now);
        if let Some(rt) = page.window.get() {
            page.show(&den, rt);
        }
        Ok(())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_card_stays_with_its_rule() {
        let r = |app: &str, title: &str| Rule { app: app.into(), title: title.into(), ..Rule::default() };
        let mut s = Seen::default();
        let ids = |s: &mut Seen, all: &[Rule]| { s.name(all); s.known.iter().map(|k| k.0).collect::<Vec<_>>() };
        assert_eq!(ids(&mut s, &[r("a", ""), r("b", ""), r("a", "x")]), [1, 2, 3]);
        assert_eq!(ids(&mut s, &[r("a", ""), r("b", ""), r("a", "xy")]), [1, 2, 3], "one changed");
        assert_eq!(ids(&mut s, &[r("b", ""), r("a", "xy")]), [2, 3], "the first one went");
        assert_eq!(ids(&mut s, &[r("b", ""), r("a", "xy"), r("a", "")]), [2, 3, 4]);
    }
}
