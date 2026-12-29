//! Two programs may change settings at the same time. Each saves whole files,
//! so before it does, what the other one saved meanwhile is taken in.

use super::{Change, History};
use crate::events::Reaction;
use serde_json::{Map, Value};

/// `theirs`, with what changed from `base` to `mine` on top.
pub fn objects(base: &Map<String, Value>, mine: &Map<String, Value>, theirs: &mut Map<String, Value>) {
    for key in base.keys().filter(|k| !mine.contains_key(*k)) {
        theirs.remove(key);
    }
    for (key, new) in mine {
        let old = base.get(key);
        if old == Some(new) {
            continue;
        }
        match (old, new, theirs.get_mut(key)) {
            (Some(Value::Object(b)), Value::Object(m), Some(Value::Object(t))) => objects(b, m, t),
            // New on both sides.
            (None, Value::Object(m), Some(Value::Object(t))) => objects(&Map::new(), m, t),
            _ => { theirs.insert(key.clone(), new.clone()); }
        }
    }
}

pub fn values(base: &Value, mine: &Value, theirs: Value) -> Value {
    match (base, mine, theirs) {
        (Value::Object(b), Value::Object(m), Value::Object(mut t)) => { objects(b, m, &mut t); t.into() }
        (_, _, theirs) if base == mine => theirs,
        _ => mine.clone(),
    }
}

pub fn reactions(base: &[Reaction], mine: &[Reaction], mut theirs: Vec<Reaction>) -> Vec<Reaction> {
    let of = |all: &[Reaction], id: &str| all.iter().find(|r| r.id == id).cloned();
    theirs.retain(|r| of(base, &r.id).is_none() || of(mine, &r.id).is_some());
    for r in mine {
        let was = of(base, &r.id);
        if was.as_ref() == Some(r) {
            continue;
        }
        match theirs.iter_mut().find(|t| t.id == r.id) {
            Some(t) if was.is_some() => *t = r.clone(),
            // Both made a new one at the same time.
            Some(_) => { let id = Reaction::fresh_id(&theirs); theirs.push(Reaction { id, ..r.clone() }); }
            None => theirs.push(r.clone()),
        }
    }
    theirs
}

fn same(a: &Change, b: &Change) -> bool {
    a.at == b.at && a.id == b.id && a.name == b.name
}

pub fn history(base: &History, mine: &History, mut theirs: History) -> History {
    let has = |all: &[Change], c: &Change| all.iter().rposition(|x| same(x, c));
    // Undone ones are at the end; those missing at the front only got too old.
    let shared = base.done.iter().rposition(|c| has(&mine.done, c).is_some()).map_or(0, |i| i + 1);
    let gone = if mine.done.is_empty() { &base.done[..] } else { &base.done[shared..] };
    theirs.done.retain(|c| has(gone, c).is_none());
    for c in &mine.done {
        match (has(&base.done, c), has(&theirs.done, c)) {
            (None, _) => theirs.done.push(c.clone()),
            (Some(_), Some(i)) => theirs.done[i] = c.clone(),
            (Some(_), None) => {}
        }
    }
    let extra = theirs.done.len().saturating_sub(super::KEPT);
    theirs.done.drain(..extra);
    if mine.undone != base.undone {
        theirs.undone.clone_from(&mine.undone);
    }
    theirs
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn both_changes_stay() {
        let base = json!({ "bar": { "size": 1, "at": "top" }, "gone": 1, "list": [1] });
        let mine = json!({ "bar": { "size": 2, "at": "top" }, "list": [1], "new": true });
        let theirs = json!({ "bar": { "size": 1, "at": "left" }, "gone": 1, "list": [1, 2] });
        assert_eq!(values(&base, &mine, theirs), json!({ "bar": { "size": 2, "at": "left" }, "list": [1, 2], "new": true }));
    }

    #[test]
    fn histories_grow_together() {
        let c = |n: &str| Change { id: n.into(), name: n.into(), before: Value::Null, after: json!(1), at: 1 };
        let h = |n: &str| History { done: n.split_whitespace().map(c).collect(), undone: vec![] };
        let names = |h: &History| h.done.iter().map(|c| c.name.as_str()).collect::<Vec<_>>().join(" ");
        assert_eq!(names(&history(&h("a b"), &h("a b mine"), h("a b theirs"))), "a b theirs mine");
        assert_eq!(names(&history(&h("a b"), &h("a"), h("a b theirs"))), "a theirs");
        assert_eq!(names(&history(&h("a b"), &h("b mine"), h("b theirs"))), "b theirs mine");
        assert_eq!(names(&history(&h("a"), &h(""), h("a theirs"))), "theirs");
        let mut longer = h("a b"); longer.done[1].after = json!(2);
        assert_eq!(history(&h("a b"), &longer, h("a b theirs")).done[1].after, json!(2));
    }

    #[test]
    fn reactions_of_both() {
        let r = |id: &str, name: &str| Reaction { id: id.into(), name: name.into(), ..Default::default() };
        let got = reactions(&[r("r1", "a"), r("r2", "b")], &[r("r1", "a"), r("r3", "mine")], vec![r("r1", "changed"), r("r2", "b"), r("r3", "theirs")]);
        assert_eq!(got, [r("r1", "changed"), r("r3", "theirs"), r("r2", "mine")]);
    }
}
