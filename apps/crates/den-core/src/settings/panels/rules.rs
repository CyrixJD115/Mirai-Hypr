//! What changes by itself: a panel or part that is set otherwise while something
//! holds, and whole arrangements for a place or a task. The shell looks whether it
//! holds. What can be asked is said in the catalog, as `facts`.

use super::{Catalog, Layout, Panel};
use crate::settings::widgets::Opt;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};

/// Something that can be asked: its options are what to compare with.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Fact {
    #[serde(flatten)]
    pub about: Opt,
    /// The ways to compare, with how people say them.
    pub ops: Vec<(String, String)>,
}

/// `{ "what": "battery", "how": "below", "value": 20 }`
#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Cond {
    pub what: String,
    pub how: String,
    pub value: Value,
}

/// While all of `when` hold, the options in `set` have these values.
#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Rule {
    pub when: Vec<Cond>,
    pub set: Map<String, Value>,
}

/// Another arrangement of all panels.
#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Profile {
    pub name: String,
    pub symbol: String,
    /// It comes by itself while all of these hold. None: only when it is asked for.
    pub when: Vec<Cond>,
    pub main: String,
    pub panels: Vec<Panel>,
}

/// The one every desktop has. It is not in the list, and can't be removed.
pub const FIRST: &str = "Everyday";
/// Only in rules: a panel or part that is away.
pub const HIDDEN: &str = "hidden";
const MOST: usize = 24;

impl Cond {
    fn check(&self, c: &Catalog) -> Result<Self, String> {
        let f = c.facts.iter().find(|f| f.about.key == self.what).ok_or_else(|| {
            let all: Vec<&str> = c.facts.iter().map(|f| f.about.key.as_str()).collect();
            format!("nothing is known of '{}'; there are: {}", self.what, all.join(", "))
        })?;
        let ops: Vec<&str> = f.ops.iter().map(|o| o.0.as_str()).collect();
        if !ops.contains(&self.how.as_str()) {
            return Err(format!("{}: '{}' is not one of: {}", f.about.title, self.how, ops.join(", ")));
        }
        let value = f.about.check(&self.value).map_err(|e| format!("{}: {e}", f.about.title))?;
        if self.what == "time" && !value.as_str().is_some_and(|t| crate::when::clock_of(t).is_some()) {
            return Err(format!("{}: write it as 18:30", f.about.title));
        }
        Ok(Self { what: self.what.clone(), how: self.how.clone(), value: super::plain(value) })
    }

    pub fn list(v: &Value, c: &Catalog) -> Result<Vec<Self>, String> {
        let all: Vec<Self> = serde_json::from_value(v.clone()).map_err(|e| format!("conditions are a list of {{what, how, value}}: {e}"))?;
        if all.len() > MOST { return Err(format!("{MOST} conditions are the most")); }
        all.iter().map(|w| w.check(c)).collect()
    }
}

impl Rule {
    /// The rules of a panel or a part, checked against what that one has.
    pub fn list(v: &Value, c: &Catalog, all: &Layout, id: &str) -> Result<Vec<Self>, String> {
        let rules: Vec<Self> = if v.is_null() { vec![] } else { serde_json::from_value(v.clone()).map_err(|e| format!("rules are a list of {{when, set}}: {e}"))? };
        if rules.len() > MOST { return Err(format!("{MOST} rules are the most")); }
        rules.into_iter().enumerate().map(|(i, r)| {
            let say = |e: String| format!("rule {}: {e}", i + 1);
            let when = Cond::list(&json!(r.when), c).map_err(say)?;
            let set = r.set.into_iter().map(|(k, v)| {
                if k == HIDDEN { return v.as_bool().map(|b| (k, json!(b))).ok_or_else(|| "hidden is true or false".to_owned()); }
                let o = c.option(all, id, &k).ok_or_else(|| format!("'{k}' can't be set here"))?;
                let v = o.check(&v).map_err(|e| format!("{}: {e}", o.title))?;
                Ok((k, super::plain(v)))
            }).collect::<Result<_, String>>().map_err(say)?;
            Ok(Self { when, set })
        }).collect()
    }
}

impl Layout {
    /// Changes places with the one of that name, so that all else works on it.
    /// Doing it again puts both back.
    pub fn swap(&mut self, name: &str) -> Result<(), String> {
        if name.is_empty() || name == FIRST { return Ok(()); }
        let i = self.profile(name)?;
        let p = &mut self.profiles[i];
        std::mem::swap(&mut self.panels, &mut p.panels);
        std::mem::swap(&mut self.main, &mut p.main);
        Ok(())
    }

    /// What the desktop shows now, with the others beside it.
    pub fn in_use(&self) -> Self {
        let mut all = self.clone();
        let _ = all.swap(&active(self));
        all
    }

    pub fn profile(&self, name: &str) -> Result<usize, String> {
        self.profiles.iter().position(|p| p.name == name).ok_or_else(|| {
            let all: Vec<&str> = std::iter::once(FIRST).chain(self.profiles.iter().map(|p| p.name.as_str())).collect();
            format!("there is no profile '{name}'; there are: {}", all.join(", "))
        })
    }

    /// Like the one in use, to be changed from there.
    pub fn add_profile(&mut self, name: &str) -> Result<(), String> {
        let name = self.free_name(name, None)?;
        self.profiles.push(Profile { name, main: self.main.clone(), panels: self.panels.clone(), ..Profile::default() });
        Ok(())
    }

    fn free_name(&self, name: &str, but: Option<usize>) -> Result<String, String> {
        let name = name.trim();
        if name.is_empty() || name.chars().any(char::is_control) || name.chars().count() > 40 { return Err("a profile needs a name of up to 40 letters".into()); }
        let taken = name.eq_ignore_ascii_case(FIRST) || self.profiles.iter().enumerate().any(|(i, p)| Some(i) != but && p.name.eq_ignore_ascii_case(name));
        if taken { return Err(format!("there is a profile '{name}' already")); }
        Ok(name.into())
    }

    /// `name`, `symbol`, or `when`: a list of conditions.
    pub fn change_profile(&mut self, c: &Catalog, name: &str, key: &str, v: &Value) -> Result<(), String> {
        let i = self.profile(name)?;
        let words = || v.as_str().map(str::trim).ok_or_else(|| format!("{key} is a text"));
        match key {
            "name" => self.profiles[i].name = self.free_name(words()?, Some(i))?,
            "symbol" => self.profiles[i].symbol = words()?.into(),
            "when" => self.profiles[i].when = Cond::list(v, c)?,
            _ => return Err(format!("'{key}' can't be set here; there are: name, symbol, when")),
        }
        Ok(())
    }

    pub fn remove_profile(&mut self, name: &str) -> Result<(), String> {
        let i = self.profile(name)?;
        self.profiles.remove(i);
        Ok(())
    }
}

/// Which one the shell shows. Not in the layout: going from one to another is
/// no change to any of them, and nothing to be undone.
pub fn active(all: &Layout) -> String {
    let name = std::fs::read_to_string(crate::state_dir().join("panel-profile")).unwrap_or_default();
    all.profile(name.lines().next().unwrap_or_default()).map_or_else(|_| FIRST.into(), |i| all.profiles[i].name.clone())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rules_are_checked_against_what_they_change() {
        let c = Catalog::read().unwrap();
        let mut l = Layout::default();
        let bar = l.add("Bar");
        let clock = l.insert(&c, &bar, "clock", None).unwrap();
        let low = json!([{ "when": [{ "what": "battery", "how": "below", "value": 20 }, { "what": "charging", "how": "is", "value": false }], "set": { "thick": 30.0, "hidden": true } }]);
        assert_eq!(l.change(&c, &bar, "rules", &low).unwrap(), "Bar: Rules");
        assert_eq!(l.panels[0].rules[0].set["thick"], json!(30));
        l.change(&c, &clock, "rules", &json!([{ "when": [{ "what": "time", "how": "after", "value": "18:30" }], "set": { "seconds": true } }])).unwrap();
        let bad = [
            json!([{ "when": [{ "what": "moon", "how": "is", "value": true }], "set": {} }]),
            json!([{ "when": [{ "what": "battery", "how": "near", "value": 5 }], "set": {} }]),
            json!([{ "when": [{ "what": "battery", "how": "below", "value": "x" }], "set": {} }]),
            json!([{ "when": [{ "what": "time", "how": "after", "value": "25:00" }], "set": {} }]),
            json!([{ "when": [], "set": { "seconds": "yes" } }]),
            json!([{ "when": [], "set": { "thick": 40 } }]),
            json!({}),
        ];
        for b in bad { assert!(l.change(&c, &clock, "rules", &b).is_err(), "{b}"); }
        // A copy has them too, and nothing is lost on the way through the file.
        l.copy(&bar).unwrap();
        assert_eq!(l.panels[1].parts[0].rules, l.panels[0].parts[0].rules);
        assert_eq!(Layout::from_json(&serde_json::to_vec(&l).unwrap()).unwrap(), l);
        l.change(&c, &bar, "rules", &Value::Null).unwrap();
        assert!(l.panels[0].rules.is_empty());
        for f in &c.facts { assert!(!f.ops.is_empty() && f.about.check(&f.about.default).is_ok(), "{}", f.about.key); }
    }

    #[test]
    fn profiles_change_places() {
        let c = Catalog::read().unwrap();
        let mut l = Layout::default();
        let bar = l.add("Bar");
        l.add_profile("Work").unwrap();
        assert!(l.add_profile("work").is_err() && l.add_profile(FIRST).is_err() && l.add_profile(" ").is_err());
        l.swap("Work").unwrap();
        l.change(&c, &bar, "thick", &json!(60)).unwrap();
        l.add("Dock");
        l.swap("Work").unwrap();
        assert_eq!((l.panels.len(), l.profiles[0].panels.len(), l.panels[0].set.len()), (1, 2, 0));
        l.change_profile(&c, "Work", "when", &json!([{ "what": "screens", "how": "above", "value": 1 }])).unwrap();
        l.change_profile(&c, "Work", "name", &json!("Office")).unwrap();
        assert!(l.change_profile(&c, "Work", "symbol", &json!("work")).is_err());
        assert_eq!(Layout::from_json(&serde_json::to_vec(&l).unwrap()).unwrap(), l);
        let twin = l.profiles[0].panels[0].clone();
        l.profiles[0].panels.push(twin);
        assert!(l.validate().is_err());
        l.remove_profile("Office").unwrap();
        assert!(l.swap("Office").is_err() && l.swap(FIRST).is_ok());
    }
}
