//! What Den knows of Pawprint: what it does as long as nobody chose otherwise, and
//! the shortcuts that lead to it. The catalogue has the choices, `paw-core` reads them.

use crate::settings::desk::{Act, Bind, normal};
use serde::Serialize;
use serde_json::{Value, json};

/// By the name in the catalogue, `desktop:paw…`.
pub fn default(id: &str) -> Value {
    match id.trim_start_matches("desktop:") {
        "pawAfter" => json!("edit"),
        "pawWords" => json!("copy"),
        "pawFloat" => json!(true),
        "pawName" => json!("{date}_{time}"),
        "pawFormat" => json!("png"),
        "pawQuality" => json!(90),
        "pawPointer" | "pawShadow" => json!(false),
        "pawBorder" => json!(true),
        "pawDelay" => json!(0),
        "pawFilm" => json!("mp4"),
        "pawFps" => json!(60),
        "pawSound" => json!("desktop"),
        _ => Value::Null,
    }
}

/// Something Pawprint does, what starts it, and the keys that go with it.
#[derive(Clone, Copy, Debug)]
pub struct Way {
    pub name: &'static str,
    pub command: &'static str,
    pub keys: &'static str,
}

pub const RECORD: Way = Way { name: "Record, or end the film", command: "pawprint record toggle", keys: "SUPER + SHIFT + R" };

/// Restarting the shell was on Super+Shift+R until Pawprint made films.
pub const RESTART: Way = Way { name: "Restart the shell", command: "den shell restart", keys: "SUPER + CTRL + SHIFT + R" };

/// Those that are wanted most come first.
pub const WAYS: [Way; 10] = [
    Way { name: "Choose an area, a window or a panel", command: "pawprint", keys: "SUPER + Print" },
    RECORD,
    Way { name: "The active window", command: "pawprint window", keys: "ALT + Print" },
    Way { name: "The screen in use", command: "pawprint screen", keys: "CTRL + Print" },
    Way { name: "Copy the words in an area", command: "pawprint words", keys: "SUPER + SHIFT + T" },
    Way { name: "Every screen", command: "pawprint all", keys: "CTRL + SHIFT + Print" },
    Way { name: "What is under the pointer", command: "pawprint pointer", keys: "SUPER + ALT + Print" },
    Way { name: "Copy what a QR code says", command: "pawprint codes", keys: "SUPER + ALT + T" },
    Way { name: "Film the screen in use", command: "pawprint record toggle screen", keys: "SUPER + ALT + R" },
    Way { name: "Hold the film, or go on", command: "pawprint record pause", keys: "SUPER + SHIFT + P" },
];

/// How it stands with one of them.
#[derive(Clone, PartialEq, Eq, Debug, Serialize)]
pub struct Offer {
    pub name: &'static str,
    pub command: &'static str,
    /// Those it has, or would get.
    pub keys: String,
    pub there: bool,
    /// What is on these keys now, and loses them.
    pub instead: String,
    /// The keys that gets in return; none if those are taken too.
    pub moves: String,
}

fn runs(b: &Bind, command: &str) -> bool {
    matches!(&b.act, Act::Run { command: c } if c.trim() == command)
}

pub fn offers(binds: &[Bind]) -> Vec<Offer> {
    let on = |keys: &str| binds.iter().find(|b| normal(&b.keys) == normal(keys));
    WAYS.iter().map(|w| {
        let offer = |keys: &str, there| Offer { name: w.name, command: w.command, keys: keys.into(), there, instead: String::new(), moves: String::new() };
        if let Some(b) = binds.iter().find(|b| runs(b, w.command) && !b.keys.is_empty()) {
            return offer(&b.keys, true);
        }
        let taken = on(w.keys);
        Offer {
            instead: taken.map(|b| b.name.clone()).unwrap_or_default(),
            moves: taken.filter(|b| runs(b, RESTART.command) && on(RESTART.keys).is_none()).map(|_| RESTART.keys.into()).unwrap_or_default(),
            ..offer(w.keys, false)
        }
    }).collect()
}

/// The shortcuts with this one added. What was on its keys stays, on others or without any.
pub fn add(binds: &[Bind], command: &str) -> Result<Vec<Bind>, String> {
    let offer = offers(binds).into_iter().find(|o| o.command == command).ok_or("Pawprint has no such command")?;
    if offer.there {
        return Err(format!("{} has {} already", offer.name, offer.keys));
    }
    let mut all = binds.to_vec();
    for b in all.iter_mut().filter(|b| normal(&b.keys) == normal(&offer.keys)) {
        b.keys.clone_from(&offer.moves);
    }
    // One that lost its keys gets some again, instead of a second.
    if let Some(b) = all.iter_mut().find(|b| runs(b, command)) {
        b.keys = offer.keys;
    } else {
        all.push(Bind { keys: offer.keys, name: offer.name.into(), group: "Tools".into(), act: Act::Run { command: command.into() }, locked: false, repeat: false });
    }
    Ok(all)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::settings::desk::{conflicts, default_binds};

    #[test]
    fn a_new_desktop_has_the_recorder() {
        let all = default_binds();
        let offers = offers(&all);
        assert!(offers.iter().any(|o| o.command == RECORD.command && o.there && o.keys == RECORD.keys));
        assert!(offers.iter().all(|o| o.instead.is_empty()), "nothing it offers is taken");
        assert!(offers.iter().any(|o| o.command == "pawprint" && o.there), "and Super+Shift+S");
        let whole = offers.iter().filter(|o| !o.there).fold(all, |all, o| add(&all, o.command).unwrap());
        assert_eq!(conflicts(&whole), []);
        assert!(add(&whole, "pawprint").is_err() && add(&whole, "rm").is_err());
    }

    #[test]
    fn an_older_one_is_told_what_moves() {
        let mut all = default_binds();
        all.retain(|b| !runs(b, RECORD.command));
        let at = all.iter().position(|b| runs(b, RESTART.command)).unwrap();
        all[at].keys = "super+shift+r".into();
        let offer = offers(&all).into_iter().find(|o| o.command == RECORD.command).unwrap();
        assert_eq!((offer.instead.as_str(), offer.moves.as_str(), offer.there), ("Restart the shell", RESTART.keys, false));
        let now = add(&all, RECORD.command).unwrap();
        assert_eq!((now[at].keys.as_str(), now.last().unwrap().keys.as_str(), now.len()), (RESTART.keys, RECORD.keys, all.len() + 1));
        // Its new keys are taken: it stays without any.
        all[0].keys = "CTRL + SUPER + SHIFT + r".into();
        let now = add(&all, RECORD.command).unwrap();
        assert!(now[at].keys.is_empty() && now[0] == all[0]);
        assert_eq!(offers(&now).into_iter().find(|o| o.command == RECORD.command).unwrap().instead, "");
    }
}
