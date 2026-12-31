//! The scale from modern to futuristic, on the page Hologram.

use crate::Shared;
use den_core::settings::Store;
use den_core::{packs, style, theme};
use rt::App;
use serde_json::{Value, json};

pub fn add(app: App, s: &Shared) -> App {
    // All parts at once, as one step to undo.
    s.on(app, "scale.follow", |den, _: Value| {
        let parts: Vec<_> = parts().map(|(key, _)| (key, json!(-1))).collect();
        den.store.set_several("All parts follow the style", &parts)
    })
}

fn parts() -> impl Iterator<Item = (String, &'static Value)> {
    style::table()["parts"].as_object().into_iter().flatten().map(|(k, about)| (format!("desktop:{}", style::key(k)), about))
}

/// What does not change with the place itself: names, parts, and the picture behind the sample.
pub fn state(store: &Store) -> Value {
    let look = store.look();
    let own = Some(look.wallpaper).filter(|w| !w.is_empty());
    let picture = own.or_else(|| packs::resolve(&theme::folders(), &look.theme).map(|p| p.wallpaper)).unwrap_or_default();
    json!({
        "names": style::table()["names"], "picture": picture,
        "parts": parts().map(|(key, about)| json!({ "key": key, "name": about["name"], "help": about["help"] })).collect::<Value>(),
    })
}
