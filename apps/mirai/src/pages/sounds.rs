//! Sounds: a sample of each group, and the switch for key sounds, which is a
//! plugin that has to be built first.

use super::{Page, Pages};
use crate::Shared;
use crate::den::{Den, call};
use den_core::{extras, shell};
use rt::{App, Handle};
use serde_json::{Map, Value, json};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, OnceLock};

const PLUGIN: &str = "keysounds";

#[derive(Default)]
struct Sounds {
    /// It is being built, also while another page is open.
    building: AtomicBool,
    window: OnceLock<Handle>,
}

impl Page for Sounds {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let get = |k: &str| den.store.get(k);
        let groups: Map<String, Value> = den.store.all.iter().filter(|s| !extras::samples(&s.id).is_empty())
            .map(|s| (s.id.clone(), json!({ "all": extras::samples(&s.id), "heard": extras::audible(&den.store, &s.id) }))).collect();
        rt.set("sounds", json!({
            "groups": groups, "on": get("desktop:sounds") == true && get("desktop:soundVolume") != 0.0,
            "keys": den.store.plugins().get(PLUGIN) == Some(&true), "building": self.building.load(Ordering::Relaxed),
        }));
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Sounds::default());
    all.push(("Sounds", page.clone()));
    // With the same player, files and levels as the desktop. A group can be heard while its switch is off.
    app = s.slow(app, "sounds.play", |s, _, event: String| {
        s.lock().store.flush();
        shell::tell(&["sounds", "preview", &event])
    });
    s.slow(app, "sounds.keys", move |s, _, on: bool| {
        let rt = page.window.get().ok_or("The page is not open.")?;
        if !on {
            return s.act(rt, |den| den.store.set_plugin(PLUGIN, false)).map_err(|e| e.0);
        }
        if page.building.swap(true, Ordering::Relaxed) {
            return Err("It is being built already.".into());
        }
        s.lock().store.flush();
        page.show(&s.lock(), rt);
        // It builds it for the Hyprland that runs, and switches it on.
        let done = call(&["plugin", "on", PLUGIN], true);
        page.building.store(false, Ordering::Relaxed);
        s.act(rt, |den| {
            den.store.read_again();
            done
        }).map_err(|e| e.0)
    })
}
