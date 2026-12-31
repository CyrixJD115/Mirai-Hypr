//! The theme and the style of the desktop, as `Look.qml` reads them.
//! Goes when `den_core::look` is there, which says the same and more.

use den_core::settings::Store;
use den_core::{packs, style, theme, tuner};
use serde_json::{Value, json};

pub fn of(store: &Store) -> Value {
    let pack = packs::resolve(&theme::folders(), &store.look().theme);
    let get = |k: &str| store.get(&format!("desktop:{k}"));
    let live = tuner::levels();
    let fps = tuner::app_fps(store, &live);
    let speed = get("motionSpeed").as_f64().unwrap_or(1.0).clamp(0.25, 3.0);
    let bits = ["accent", "blue", "magenta", "red", "orange", "yellow", "green", "foreground", "dark_foreground", "muted"];
    let bits: Vec<&String> = pack.iter().flat_map(|p| bits.iter().filter_map(|b| p.colors.get(*b))).collect();
    let mut look = style::of(den_core::desktop::read(&den_core::desktop::file()).as_ref().unwrap_or(&serde_json::Map::new()));
    look["duration"] = json!(look["duration"].as_f64().unwrap_or(520.0) / speed);
    look.extend([
        ("colors".into(), json!(pack.as_ref().map(|p| theme::Palette::from_colors(&p.colors)).unwrap_or_default())), ("theme".into(), json!(pack.as_ref().map_or("", |p| &p.title))), ("logo".into(), json!(pack.as_ref().map_or("", |p| &p.logo))),
        ("bits".into(), json!(bits)), ("motion".into(), json!(get("motion") != false && fps > 0.0)), ("fps".into(), json!(fps)), ("every".into(), json!(f64::from(fps) >= live.hz())), ("speed".into(), json!(speed)),
        ("ownLine".into(), get("holoLine")), ("ownGlow".into(), get("holoGlow")),
    ]);
    look.into()
}
