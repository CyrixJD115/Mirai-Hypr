//! Reactions: what the desktop does by itself, each as a sentence.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::agents::{MODES, Mode};
use den_core::events::{KINDS, Reaction, SAID, Step, said};
use den_core::runner::{self, ENGINES};
use den_core::when::{self, When};
use den_core::{packs, runner::Engine};
use rt::{App, Handle};
use serde::Deserialize;
use serde_json::{Value, json};
use std::sync::Arc;

struct Reactions;

/// The sentence at the top, filled in.
#[derive(Deserialize)]
struct Draft {
    /// One that is there already and is changed.
    #[serde(default)]
    id: String,
    on: String,
    #[serde(default)]
    about: String,
    step: Step,
}

/// When it comes next, for one that waits for a time.
fn next(r: &Reaction) -> String {
    if r.on != "time" {
        return String::new();
    }
    let now = when::now();
    When::read(&r.about).ok().and_then(|w| w.next(now)).map_or_else(|| "over".into(), |t| when::said(t, now))
}

fn save(all: &mut Vec<Reaction>, d: Draft) -> Result<(String, &'static str), String> {
    if let Step::Agent { how, .. } = &d.step {
        runner::possible(how)?;
    }
    if d.id.is_empty() {
        let r = Reaction::new(Reaction::fresh_id(all), &d.on, &d.about, d.step)?;
        let name = format!("Reaction: {}", r.name);
        all.push(r);
        return Ok((name, "It is on from now."));
    }
    let r = all.iter_mut().find(|r| r.id == d.id).ok_or("that reaction is gone")?;
    let mut new = Reaction::new(d.id, &d.on, &d.about, d.step)?;
    // A name somebody gave it stays.
    let own = KINDS.iter().find(|k| k.0 == r.on).is_none_or(|k| r.name != format!("{} {}", k.1, r.about).trim());
    if own {
        new.name.clone_from(&r.name);
    }
    new.off = r.off;
    *r = new;
    Ok((format!("Reaction: {}", r.name), "Changed."))
}

impl Reactions {
    fn row(r: &Reaction, title: impl Fn(&str) -> String) -> Value {
        let does: Vec<String> = r.steps.iter().map(|s| if let Step::Theme { name } = s { format!("put on {}", title(name)) } else { s.words() }).collect();
        let usual = KINDS.iter().any(|k| k.0 == r.on && r.name == format!("{} {}", k.1, r.about).trim());
        let edit = match &r.steps[..] {
            [s] if !matches!(s, Step::Set { .. }) => serde_json::to_value(s).unwrap_or_default(),
            _ => Value::Null,
        };
        json!({ "key": r.id, "name": if usual { "" } else { &r.name }, "on": r.on, "about": r.about, "when": said(&r.on, &r.about), "does": does.join(", then "), "off": r.off, "next": next(r), "edit": edit })
    }
}

impl Page for Reactions {
    fn open(&self, _den: &mut Den, rt: &Handle) {
        let kinds: Vec<Value> = SAID.iter().zip(&KINDS).map(|((id, what, link, any, words), k)| json!({ "id": id, "name": k.1, "says": what, "link": link, "any": any, "words": words, "hint": k.2, "needs": matches!(*id, "time" | "battery") })).collect();
        let engines: Vec<_> = ENGINES.iter().filter(|e| runner::installed(e.0)).map(|e| (e.1, e.2)).collect();
        // Nobody may be there to answer: from careful to free.
        let trusts = MODES.iter().rev().map(|(m, _, help)| (m, match m { Mode::Ask => "with looking", Mode::Safe => "with safe things", Mode::Trust => "with everything" }, help));
        rt.set("sentence", json!({
            "kinds": kinds,
            "themes": packs::list().iter().filter(|p| !p.auto).map(|p| (&p.name, &p.title)).collect::<Vec<_>>(),
            "engines": if engines.is_empty() { vec![(Engine::Claude.id(), Engine::Claude.title())] } else { engines },
            "trusts": trusts.collect::<Vec<_>>(),
        }));
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let themes = packs::list();
        let title = |name: &str| themes.iter().find(|p| p.name == name).map_or_else(|| name.to_owned(), |p| p.title.clone());
        // The newest first.
        rt.list("reactions", "key", &den.store.reactions().iter().rev().map(|r| Self::row(r, title)).collect::<Vec<_>>());
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    // What is understood of a time, while it is typed.
    app = s.slow(app, "reactions.hear", |_, _, (on, about): (String, String)| {
        let r = Reaction { on, about, steps: vec![Step::Notify { words: "x".into() }], ..Reaction::default() };
        // Half a word is no mistake yet, so this is an answer too.
        Ok(match r.check().and_then(|()| r.still_to_come()) {
            Ok(()) => json!({ "next": next(&r) }),
            Err(e) => json!({ "wrong": e }),
        })
    });
    app = s.on(app, "reactions.save", |den, d: Draft| {
        let mut all = den.store.reactions().to_vec();
        let (name, words) = save(&mut all, d)?;
        den.store.set_reactions(&name, &all).map(|()| words)
    });
    app = s.on(app, "reactions.off", |den, (id, off): (String, bool)| {
        let mut all = den.store.reactions().to_vec();
        let r = all.iter_mut().find(|r| r.id == id).ok_or("that reaction is gone")?;
        r.off = off;
        let name = format!("Reaction: {}", r.name);
        den.store.set_reactions(&name, &all)
    });
    app = s.on(app, "reactions.remove", |den, id: String| {
        let mut all = den.store.reactions().to_vec();
        let i = all.iter().position(|r| r.id == id).ok_or("that reaction is gone")?;
        let name = format!("Removing: {}", all.remove(i).name);
        den.store.set_reactions(&name, &all).map(|()| true)
    });
    all.push(("Reactions", Arc::new(Reactions)));
    app
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn adds_and_changes() {
        let draft = |id: &str, about: &str, words: &str| Draft { id: id.into(), on: "window-open".into(), about: about.into(), step: Step::Notify { words: words.into() } };
        let mut all = vec![];
        save(&mut all, draft("", "kitty", "hi")).unwrap();
        save(&mut all, draft("", "", "ho")).unwrap();
        all[1].name = "Mine".into();
        all[1].off = true;
        save(&mut all, draft("r1", "dolphin", "hi")).unwrap();
        save(&mut all, draft("r2", "dolphin", "hu")).unwrap();
        assert_eq!((all[0].name.as_str(), all[1].name.as_str(), all[1].off, all.len()), ("A window opens dolphin", "Mine", true, 2));
        assert!(save(&mut all, draft("r9", "", "x")).is_err() && save(&mut all, draft("", "", " ")).is_err());
        let row = Reactions::row(&all[1], str::to_owned);
        assert_eq!((&row["when"], &row["does"], &row["edit"]["do"], &row["name"]), (&json!("a window opens from dolphin"), &json!("say \u{201C}hu\u{201D}"), &json!("notify"), &json!("Mine")));
    }
}
