//! What single programs do: changing the rules, and which windows they are for.

use crate::hypr;
use crate::settings::desk::{EFFECTS, Rule};
use serde::Deserialize;
use serde_json::{Value, json};

/// Sizes to choose from.
pub const SIZES: [(&str, [i64; 2]); 3] = [("Small", [640, 480]), ("Medium", [1000, 700]), ("Large", [1400, 900])];

/// One change. `at` is the place in the list.
#[derive(Clone, Debug, Deserialize)]
#[serde(tag = "do", rename_all = "lowercase")]
pub enum Edit {
    Add { app: String },
    Remove { at: usize },
    /// Set an effect, or take it away with `null` or `false`.
    Effect { at: usize, name: String, value: Value },
    Title { at: usize, title: String },
}

/// The rules after an edit, and a name for undoing.
pub fn edit(rules: &[Rule], m: &Edit) -> Option<(String, Vec<Rule>)> {
    let mut all = rules.to_vec();
    let app = match m {
        Edit::Add { app } if !app.trim().is_empty() => {
            all.push(Rule { app: app.trim().into(), effects: [("float".to_owned(), json!(true))].into(), ..Default::default() });
            app.trim().to_owned()
        }
        Edit::Remove { at } if *at < all.len() => all.remove(*at).app,
        Edit::Effect { at, name, value } if EFFECTS.iter().any(|(e, _)| e == name) => {
            let r = all.get_mut(*at)?;
            if matches!(value, Value::Null | Value::Bool(false)) { r.effects.remove(name); } else { r.effects.insert(name.clone(), value.clone()); }
            r.app.clone()
        }
        Edit::Title { at, title } => {
            let r = all.get_mut(*at)?;
            r.title.clone_from(title);
            r.app.clone()
        }
        _ => return None,
    };
    Some((format!("Rule for {app}"), all))
}

/// Class and title of every window that is open.
pub fn windows() -> Vec<(String, String)> {
    let Ok(Value::Array(all)) = hypr::json("clients") else { return vec![] };
    let mut out: Vec<(String, String)> = all.iter().filter_map(|c| Some((c["class"].as_str()?.to_owned(), c["title"].as_str()?.to_owned()))).filter(|(c, _)| !c.is_empty()).collect();
    out.sort();
    out
}

/// Programs that are open and have no rule yet, each once.
pub fn without<'a>(windows: &'a [(String, String)], rules: &[Rule]) -> Vec<&'a str> {
    let mut all: Vec<&str> = windows.iter().map(|(c, _)| c.as_str()).filter(|c| !rules.iter().any(|r| r.app == *c)).collect();
    all.sort_unstable();
    all.dedup();
    all
}

/// How many of these windows a rule is for, as Hyprland compares them.
pub fn met(r: &Rule, windows: &[(String, String)]) -> usize {
    windows.iter().filter(|(c, t)| (r.app.is_empty() || *c == r.app) && t.contains(&r.title)).count()
}

/// What a rule does, in a few words.
pub fn says(r: &Rule) -> Vec<String> {
    let mut out: Vec<String> = EFFECTS[..10].iter().filter(|(e, _)| r.effects.get(*e) == Some(&json!(true))).map(|(_, n)| (*n).to_owned()).collect();
    let has = |k: &str| r.effects.get(k).filter(|v| !v.is_null());
    if let Some(w) = has("workspace").and_then(Value::as_str) {
        out.push(if w == "special" { "Opens on the scratchpad".into() } else { format!("Opens on {w}") });
    }
    if let Some(s) = has("size").and_then(Value::as_array).filter(|s| s.len() == 2) {
        out.push(SIZES.iter().find(|(_, of)| s[0] == of[0] && s[1] == of[1]).map_or_else(|| format!("{} × {}", s[0], s[1]), |(n, _)| (*n).to_owned()));
    }
    if let Some(o) = has("opacity") {
        out.push(format!("Opacity {}", o.as_str().map_or_else(|| o.to_string(), str::to_owned)));
    }
    if let Some(c) = has("rounding") {
        out.push(format!("Corners {c} px"));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn editing_rules() {
        let effect = |at, name: &str, value| Edit::Effect { at, name: name.into(), value };
        let (name, one) = edit(&[], &Edit::Add { app: " kitty ".into() }).unwrap();
        assert_eq!((name.as_str(), one[0].app.as_str()), ("Rule for kitty", "kitty"));
        let (_, two) = edit(&one, &effect(0, "opacity", json!("0.90"))).unwrap();
        let (_, two) = edit(&two, &effect(0, "float", json!(false))).unwrap();
        assert_eq!(two[0].effects.keys().collect::<Vec<_>>(), ["opacity"]);
        let (_, two) = edit(&two, &Edit::Title { at: 0, title: "btop".into() }).unwrap();
        assert_eq!(two[0].title, "btop");
        assert!(edit(&two, &effect(7, "float", json!(true))).is_none() && edit(&[], &Edit::Add { app: "  ".into() }).is_none());
        assert!(edit(&two, &effect(0, "exec", json!("rm"))).is_none(), "only what is known");
        assert!(edit(&two, &Edit::Remove { at: 1 }).is_none() && edit(&two, &Edit::Remove { at: 0 }).unwrap().1.is_empty());
    }

    #[test]
    fn whom_a_rule_is_for() {
        let open = [("kitty", "btop"), ("kitty", "~"), ("firefox", "News")].map(|(c, t)| (c.to_owned(), t.to_owned()));
        let r = |app: &str, title: &str| Rule { app: app.into(), title: title.into(), ..Rule::default() };
        assert_eq!((met(&r("kitty", ""), &open), met(&r("kitty", "top"), &open), met(&r("Kitty", ""), &open)), (2, 1, 0));
        assert_eq!(without(&open, &[r("firefox", "")]), ["kitty"]);
    }

    #[test]
    fn in_a_few_words() {
        let mut r = Rule { app: "x".into(), effects: [("float".into(), json!(true)), ("pin".into(), json!(false)), ("size".into(), json!([1000, 700])), ("opacity".into(), json!("0.90")), ("workspace".into(), json!("special"))].into(), ..Rule::default() };
        assert_eq!(says(&r), ["Float", "Opens on the scratchpad", "Medium", "Opacity 0.90"]);
        r.effects = [("size".into(), json!([800, 600])), ("rounding".into(), json!(0)), ("workspace".into(), json!("4"))].into();
        assert_eq!(says(&r), ["Opens on 4", "800 × 600", "Corners 0 px"]);
        assert!(says(&Rule::default()).is_empty());
    }
}
