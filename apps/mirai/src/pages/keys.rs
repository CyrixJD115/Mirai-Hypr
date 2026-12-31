//! Shortcuts: all of them by group, new keys for one, and new ones.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::keys::{self, Draft, Layout, Pressed};
use den_core::settings::desk::{Act, Bind, conflicts, default_binds, normal};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, PoisonError};

#[derive(Default)]
struct Keys {
    /// Hyprland is silent, because we listen.
    listening: AtomicBool,
    /// What is looked for.
    words: Mutex<String>,
}

/// A shortcut has no name of its own, but what it is called and does hardly
/// changes. With these its row stays the same one while keys come and go.
fn ids(binds: &[Bind]) -> Vec<String> {
    let mut seen: HashMap<String, usize> = HashMap::new();
    binds.iter().map(|b| {
        let id = format!("{} {}", b.name, serde_json::to_string(&b.act).unwrap_or_default());
        let n = seen.entry(id.clone()).and_modify(|n| *n += 1).or_insert(1);
        if *n == 1 { id } else { format!("{id} {n}") }
    }).collect()
}

fn at(binds: &[Bind], id: &str) -> Result<usize, String> {
    ids(binds).iter().position(|i| i == id).ok_or_else(|| "This shortcut is gone.".into())
}

/// What a command does cannot be guessed from its name. The others say it.
fn does(act: &Act) -> &str {
    if let Act::Run { command } = act { command } else { "" }
}

impl Keys {
    fn hush(&self, on: bool) -> Result<(), String> {
        if self.listening.swap(on, Ordering::Relaxed) || on { keys::hush(on) } else { Ok(()) }
    }
}

impl Page for Keys {
    fn open(&self, _: &mut Den, rt: &Handle) {
        self.words.lock().unwrap_or_else(PoisonError::into_inner).clear();
        let mut ready: Vec<Value> = vec![];
        for b in keys::ready() {
            let one = json!({ "name": b.name, "act": b.act });
            match ready.iter_mut().find(|g| g["name"] == b.group) {
                Some(g) => g["all"].as_array_mut().expect("made below").push(one),
                None => ready.push(json!({ "name": b.group, "all": [one] })),
            }
        }
        rt.set("ready", ready);
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let binds = den.store.binds();
        let words = self.words.lock().unwrap_or_else(PoisonError::into_inner).clone();
        let clash = conflicts(binds);
        let twice = |i: usize| clash.iter().any(|(a, b)| *a == i || *b == i);
        let mut groups: Vec<(&str, Vec<Value>)> = vec![];
        for (i, (b, id)) in binds.iter().zip(ids(binds)).enumerate().filter(|(_, (b, _))| keys::fits(b, &words)) {
            let row = json!({ "key": id, "name": b.name, "does": does(&b.act), "caps": keys::caps(&b.keys), "twice": twice(i), "mouse": b.keys.contains("mouse") });
            match groups.iter_mut().find(|(g, _)| *g == b.group) {
                Some((_, all)) => all.push(row),
                None => groups.push((&b.group, vec![row])),
            }
        }
        // Before the groups: each looks for its rows at once.
        for (name, all) in &groups {
            rt.list(&format!("keys {name}"), "key", all);
        }
        rt.list("shortcuts", "key", &groups.iter().map(|(name, all)| json!({ "key": name, "n": all.len() })).collect::<Vec<_>>());
        rt.set("binds", json!({ "all": binds.len(), "found": groups.iter().map(|g| g.1.len()).sum::<usize>(), "twice": clash.iter().map(|(a, b)| json!([binds[*a].name, binds[*b].name, keys::caps(&binds[*a].keys).join(" ")])).collect::<Vec<_>>(), "words": words }));
    }

    fn left(&self, _: &mut Den, _: &Handle) {
        self.finish();
    }

    fn find(&self, den: &Den, words: &str) -> Vec<Value> {
        let binds = den.store.binds();
        let hit = |b: &Bind| b.name.to_lowercase().contains(words) || !b.keys.is_empty() && normal(&b.keys) == normal(words);
        binds.iter().zip(ids(binds)).filter(|(b, _)| hit(b)).map(|(b, id)| json!({ "name": b.name, "place": format!("Shortcuts › {}", b.group), "value": keys::caps(&b.keys).join(" "), "row": id })).collect()
    }

    fn finish(&self) {
        if self.listening.load(Ordering::Relaxed) && let Err(e) = self.hush(false) {
            eprintln!("mirai-den: {e}");
        }
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Keys::default());
    all.push(("Shortcuts", page.clone()));
    let p = page.clone();
    app = s.on(app, "keys.filter", move |_, words: String| {
        *p.words.lock().unwrap_or_else(PoisonError::into_inner) = words;
        Ok(())
    });
    // Answers whether Hyprland is silent. Without it the keys still reach us.
    let p = page.clone();
    app = s.on(app, "keys.listen", move |_, on: bool| Ok(p.hush(on).is_ok()));
    // Answers what was pressed and whose it is, or nothing when it has no name.
    let p = page.clone();
    app = s.on(app, "keys.press", move |den, (pressed, wants): (Pressed, String)| {
        let Some(spelled) = pressed.spelled(&Layout::of(&den.store)) else { return Ok(Value::Null) };
        let _ = p.hush(false);
        let binds = den.store.binds();
        let owner = keys::owner(binds, at(binds, &wants).ok(), &spelled).map(|i| binds[i].name.as_str());
        Ok(json!({ "keys": spelled, "caps": keys::caps(&spelled), "owner": owner.unwrap_or_default() }))
    });
    app = s.on(app, "keys.give", |den, (id, pressed): (String, String)| {
        if pressed.is_empty() {
            return Err("Record the keys first.".into());
        }
        let mut all = den.store.binds().to_vec();
        let i = at(&all, &id)?;
        keys::assign(&mut all, i, &pressed);
        let name = all[i].name.clone();
        den.store.set_binds(&name, &all)?;
        Ok(name)
    });
    app = s.on(app, "keys.remove", |den, id: String| {
        let mut all = den.store.binds().to_vec();
        let name = all.remove(at(&all, &id)?).name;
        den.store.set_binds(&name, &all)?;
        Ok(name)
    });
    // What is still missing, and what it would be called.
    app = s.on(app, "keys.look", |_, d: Draft| {
        let missing = d.bind().err().unwrap_or_default();
        let name = Draft { name: String::new(), keys: "x".into(), ..d }.bind().map(|b| b.name).unwrap_or_default();
        Ok(json!({ "missing": missing, "name": name }))
    });
    app = s.on(app, "keys.add", |den, d: Draft| {
        let b = d.bind()?;
        // Its first shortcut would else be the desktop's only one.
        den.store.adopt_binds();
        let mut all = den.store.binds().to_vec();
        let (name, pressed) = (b.name.clone(), b.keys.clone());
        all.push(b);
        let last = all.len() - 1;
        keys::assign(&mut all, last, &pressed);
        den.store.set_binds(&name, &all)?;
        Ok(ids(&all).pop())
    });
    // For a desktop that has none.
    s.on(app, "keys.usual", |den, _: Value| den.store.set_binds("The usual shortcuts", &default_binds()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_row_stays_itself() {
        let mut all = default_binds();
        let before = ids(&all);
        assert!((0..before.len()).all(|i| !before[..i].contains(&before[i])), "each has one of its own");
        all[2].keys = "SUPER + F9".into();
        all.remove(0);
        assert_eq!(ids(&all), before[1..]);
        all.push(all[0].clone());
        assert_eq!(at(&all, &ids(&all)[all.len() - 1]), Ok(all.len() - 1));
        assert!(at(&all, &before[0]).is_err());
    }
}
