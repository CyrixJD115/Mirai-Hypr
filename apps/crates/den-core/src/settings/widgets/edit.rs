//! Putting widgets on the desktop and into the Game Bar, and setting them up.

use super::{Type, Widget, duplicate, fresh, set};
use crate::settings::Kind;
use serde_json::{Value, json};

/// The screen that stands for the Game Bar.
pub const GAME: &str = "gamebar";

impl Widget {
    pub fn in_game_bar(&self) -> bool {
        self.screen == GAME
    }

    /// Where it is, in a few words.
    pub fn whereabouts(&self) -> &str {
        match self.screen.as_str() {
            GAME if self.away => "Hidden in spread view",
            GAME if self.pin && self.through => "Pinned · Click-through",
            GAME if self.pin => "Pinned",
            GAME => "Game Bar",
            "" => "All desktops",
            screen => screen,
        }
    }
}

/// The value in force: the user's, or what its kind begins with.
pub fn value(w: &Widget, types: &[Type], key: &str) -> Value {
    match key {
        "x" => json!(w.x),
        "y" => json!(w.y),
        "scale" => json!(w.scale),
        "turn" => json!(w.turn),
        "opacity" => json!(w.opacity),
        "tilt" => json!(w.tilt),
        "lean" => json!(w.lean),
        "locked" => json!(w.locked),
        "pin" => json!(w.pin),
        "through" => json!(w.through),
        "away" => json!(w.away),
        "spot" => json!(w.spot),
        "back" => json!(w.back),
        "tone" => json!(w.tone),
        "screen" => json!(w.screen),
        _ => w.set.get(key).cloned().or_else(|| types.iter().find(|t| t.name == w.kind)?.options.iter().find(|o| o.key == key).map(|o| o.default.clone())).unwrap_or_default(),
    }
}

/// About how large it is, in pixels at its own size: only the shell knows it exactly.
pub fn room(w: &Widget, types: &[Type]) -> (f64, f64) {
    let own = |key: &str| value(w, types, key).as_f64().filter(|n| *n >= 24.0);
    let wide = own("width").or_else(|| own("size")).unwrap_or(260.0);
    let high = own("height").or_else(|| own("tall")).or_else(|| own("size").filter(|_| own("width").is_none())).unwrap_or(wide * 0.5);
    (wide, high)
}

/// Something that can be set on one widget.
#[derive(Clone, PartialEq, Debug)]
pub struct Field {
    pub section: &'static str,
    pub key: String,
    pub title: String,
    pub kind: Kind,
    /// Whether it counts, as the others stand.
    pub counts: bool,
    /// One of its kind's own, which goes back to a default.
    pub own: bool,
}

/// Everything that can be set, in the order it is shown.
pub fn fields(w: &Widget, types: &[Type], screens: &[String]) -> Vec<Field> {
    let named = |of: &[(&str, &str)]| Kind::Choice { of: of.iter().map(|(v, n)| (json!(v), (*n).to_owned())).collect() };
    let number = |min: f64, max: f64, step: f64, unit: &str| Kind::Number { min, max, step, unit: unit.into() };
    let field = |section, key: &str, title: &str, kind, counts| Field { section, key: key.into(), title: title.into(), kind, counts, own: false };
    let game = w.in_game_bar();
    let mut where_ = vec![("", "All desktops"), (GAME, "Game Bar")];
    where_.extend(screens.iter().map(|s| (s.as_str(), s.as_str())));
    let away = format!("{}, not there now", w.screen);
    if !where_.iter().any(|(s, _)| *s == w.screen) {
        where_.push((&w.screen, &away));
    }
    let mut out = vec![
        field("Placement", "screen", "Show on", named(&where_), true),
        field("Placement", "pin", "Stay over the game", Kind::Switch, game),
        field("Placement", "through", "Pass clicks to the game", Kind::Switch, game && w.pin),
        field("Placement", "away", "Hide in spread view and over the game", Kind::Switch, game),
        field("Placement", "spot", "New wallpaper", named(&[("free", "Stay here"), ("quiet", "Quiet area"), ("busy", "Busy area")]), !game),
        field("Placement", "locked", "Lock position", Kind::Switch, true),
        field("Placement", "x", "Across", number(0.0, 1.0, 0.005, ""), true),
        field("Placement", "y", "Down", number(0.0, 1.0, 0.005, ""), true),
    ];
    // Broken definitions can include invalid slider bounds. Keep placement
    // and removal usable while the author repairs the plugin.
    for o in types.iter().find(|t| t.name == w.kind && t.broken.is_none()).iter().flat_map(|t| &t.options) {
        let counts = o.when.as_ref().is_none_or(|(key, v)| value(w, types, key) == *v);
        out.push(Field { own: true, ..field("Widget options", &o.key, &o.title, o.kind.clone(), counts) });
    }
    let mut tones = vec![("accent", "Accent"), ("second", "Second"), ("text", "Text"), ("amber", "Amber"), ("red", "Red"), ("green", "Green"), ("violet", "Violet")];
    if w.tone.starts_with('#') {
        tones.push((&w.tone, "Your own"));
    }
    out.extend([
        field("Appearance", "tone", "Colour", named(&tones), true),
        field("Appearance", "back", "Background", named(&[("none", "None"), ("glass", "Glass"), ("solid", "Solid")]), true),
        field("Appearance", "scale", "Size", number(0.3, 4.0, 0.05, "x"), true),
        field("Appearance", "turn", "Turn", number(-180.0, 180.0, 1.0, "°"), true),
        field("Appearance", "tilt", "Tilt sideways", number(-60.0, 60.0, 1.0, "°"), true),
        field("Appearance", "lean", "Tilt back", number(-60.0, 60.0, 1.0, "°"), true),
        field("Appearance", "opacity", "Opacity", number(0.1, 1.0, 0.01, ""), true),
    ]);
    out
}

/// Change one thing of one of them. Without a value an own option goes back to what its kind says.
pub fn change(all: &mut [Widget], types: &[Type], id: &str, key: &str, v: Option<Value>) -> Result<(), String> {
    let w = all.iter_mut().find(|w| w.id == id).ok_or("This widget is gone.")?;
    match v {
        Some(v) => set(w, types, key, v)?,
        // Drop the override so this instance follows future plugin defaults.
        None => drop(w.set.remove(key)),
    }
    if key == "pin" && w.pin {
        w.away = false;
    }
    Ok(())
}

/// Is it what somebody looks for? A kind, or one widget by its id.
pub fn fits(t: Option<&Type>, id: &str, words: &str) -> bool {
    let said = match t {
        Some(t) => format!("{id} {} {} {} {} {}", t.name, t.title, t.help, t.category, t.keywords.join(" ")),
        None => id.to_owned(),
    }.to_lowercase();
    words.to_lowercase().split_whitespace().all(|w| said.contains(w))
}

/// The places in the list, as they are shown: the desktop from front to back,
/// the Game Bar from left to right.
pub fn order(all: &[Widget], game: bool) -> Vec<usize> {
    let mut out: Vec<_> = (0..all.len()).filter(|&i| all[i].in_game_bar() == game).collect();
    if !game { out.reverse(); }
    out
}

/// One step up in the list it is shown in, or down.
pub fn reorder(all: &mut [Widget], id: &str, up: bool) -> bool {
    let Some(w) = all.iter().find(|w| w.id == id) else { return false };
    let shown = order(all, w.in_game_bar());
    let Some(pair) = shown.windows(2).find(|p| all[p[usize::from(up)]].id == id) else { return false };
    all.swap(pair[0], pair[1]);
    true
}

/// A new one of a kind, or a copy of one that is there, on the desktop or in the Game Bar.
pub fn another(types: &[Type], all: &[Widget], kind: &str, game: bool, copy: Option<&Widget>) -> Result<Widget, String> {
    let t = types.iter().find(|t| t.name == kind).ok_or("This widget is missing. Rescan its folder.")?;
    t.ensure_ready()?;
    let screen = if game { GAME } else { "" };
    if let Some(old) = copy {
        return Ok(duplicate(t, all, old, (old.in_game_bar() != game).then_some(screen)));
    }
    Ok(Widget { screen: screen.into(), ..fresh(t, all) })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn example() -> Type {
        serde_json::from_value(json!({
            "name": "pulse", "title": "Pulse", "category": "System", "keywords": ["memory", "processor"],
            "options": [{ "key": "graph", "kind": "switch", "title": "Graph", "default": true }, { "key": "width", "kind": "number", "title": "Width", "min": 1, "max": 9, "step": 1, "default": 3, "when": ["graph", true] }]
        })).unwrap()
    }

    #[test]
    fn duplicate_and_cross_surface_copies_are_independent() {
        let types = [example()];
        let mut w = another(&types, &[], "pulse", false, None).unwrap();
        w.screen = "DP-2".into();
        w.spot = "busy".into();
        w.x = 0.99;
        set(&mut w, &types, "graph", json!(false)).unwrap();
        let mut all = vec![w.clone()];
        let clone = another(&types, &all, "pulse", false, Some(&w)).unwrap();
        assert_eq!((&clone.screen, &clone.spot, &clone.set), (&w.screen, &w.spot, &w.set));
        assert!(clone.x < w.x);
        all.push(clone);
        let mut game = another(&types, &all, "pulse", true, Some(&w)).unwrap();
        assert_eq!((game.screen.as_str(), game.id.as_str(), game.spot.as_str()), (GAME, "pulse-3", "free"));
        assert_eq!(game.set, w.set);
        game.set.remove("graph");
        assert_eq!(value(&game, &types, "graph"), true);
        assert_eq!(value(&w, &types, "graph"), false);
        game.pin = true;
        game.through = true;
        game.away = true;
        let back = another(&types, &all, "pulse", false, Some(&game)).unwrap();
        assert!(back.screen.is_empty() && !back.pin && !back.through && !back.away);
    }

    #[test]
    fn find_by_tags_and_instance_but_skip_broken_widgets() {
        let mut t = example();
        assert!(fits(Some(&t), "pulse-2", "system Processor pulse-2"));
        assert!(!fits(Some(&t), "pulse-2", "memory pulse-3") && fits(None, "x", " "));
        t.broken = Some("bad bounds".into());
        assert!(another(&[t], &[], "pulse", true, None).is_err());
    }

    #[test]
    fn moving_a_tab_or_layer_skips_the_other_surface() {
        let widget = |id: &str, screen: &str| Widget { id: id.into(), screen: screen.into(), ..Widget::default() };
        let mut all = [widget("a", ""), widget("b", GAME), widget("c", "DP-1"), widget("d", GAME)];
        assert_eq!(order(&all, false), [2, 0]);
        assert_eq!(order(&all, true), [1, 3]);
        assert!(!reorder(&mut all, "b", true));
        assert!(reorder(&mut all, "d", true));
        assert_eq!(all.each_ref().map(|w| w.id.as_str()), ["a", "d", "c", "b"]);
        assert!(reorder(&mut all, "c", false));
        assert_eq!(all.each_ref().map(|w| w.id.as_str()), ["c", "d", "a", "b"]);
        assert!(!reorder(&mut all, "c", false));
    }

    #[test]
    fn about_how_large() {
        let of = |options: Value, set: Value| {
            let t: Type = serde_json::from_value(json!({ "name": "x", "title": "X", "options": options })).unwrap();
            room(&Widget { kind: "x".into(), set: set.as_object().unwrap().clone(), ..Widget::default() }, &[t])
        };
        let number = |key: &str, default: f64| json!({ "key": key, "kind": "number", "title": key, "min": 1, "max": 900, "step": 1, "default": default });
        assert_eq!(of(json!([]), json!({})), (260.0, 130.0));
        assert_eq!(of(json!([number("width", 400.0), number("size", 14.0)]), json!({})), (400.0, 200.0), "the size of its letters");
        assert_eq!(of(json!([number("size", 300.0)]), json!({ "size": 200 })), (200.0, 200.0));
        assert_eq!(of(json!([number("width", 400.0), number("height", 60.0)]), json!({})), (400.0, 60.0));
    }

    #[test]
    fn what_counts_is_shown() {
        let types = [example()];
        let mut all = vec![another(&types, &[], "pulse", false, None).unwrap()];
        let shown = |w: &Widget| fields(w, &types, &["DP-1".into()]).into_iter().filter(|f| f.counts).map(|f| f.key).collect::<Vec<_>>();
        let now = shown(&all[0]);
        assert!(["screen", "spot", "graph", "width", "tone"].iter().all(|k| now.iter().any(|n| n == k)) && !now.iter().any(|k| k == "pin"));
        change(&mut all, &types, "pulse", "graph", Some(json!(false))).unwrap();
        change(&mut all, &types, "pulse", "screen", Some(json!(GAME))).unwrap();
        let now = shown(&all[0]);
        assert!(!now.iter().any(|k| ["spot", "width", "through"].contains(&k.as_str())) && now.iter().any(|k| k == "pin"));
        all[0].away = true;
        change(&mut all, &types, "pulse", "pin", Some(json!(true))).unwrap();
        assert!(!all[0].away && shown(&all[0]).iter().any(|k| k == "through"), "pinned is there");
        change(&mut all, &types, "pulse", "graph", None).unwrap();
        assert!(all[0].set.is_empty() && change(&mut all, &types, "gone", "x", None).is_err());
        // A screen that was unplugged keeps its name in the list.
        all[0].screen = "DP-9".into();
        let Kind::Choice { of } = &fields(&all[0], &types, &[])[0].kind else { panic!() };
        assert_eq!(of.last().unwrap().1, "DP-9, not there now");
        // Every value fits its field.
        for f in fields(&all[0], &types, &[]) {
            assert!(f.kind.check(&value(&all[0], &types, &f.key)).is_ok(), "{}", f.key);
        }
    }
}
