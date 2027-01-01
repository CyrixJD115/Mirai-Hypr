//! Backups: one every day, one now, and the way back.

use super::{Page, Pages};
use crate::Shared;
use crate::den::{self, Den};
use den_core::settings::Store;
use den_core::{config_dir, hypr, system, when};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

#[derive(Default)]
struct Backups {
    window: OnceLock<Handle>,
}

impl Page for Backups {
    fn open(&self, _den: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        let dir = system::backup_dir();
        let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
        rt.set("backupsAt", dir.strip_prefix(home).map_or_else(|_| dir.display().to_string(), |p| format!("~/{}", p.display())));
    }

    fn show(&self, _den: &Den, rt: &Handle) {
        let (all, now) = (system::backups(&system::backup_dir()), when::now());
        rt.list("backups", "name", &all.iter().map(|(name, size)| {
            let (at, why) = system::read_backup(name);
            json!({ "name": name, "when": at.map_or_else(|| name.clone(), |t| when::was(t, now)), "why": why, "size": size_of(*size) })
        }).collect::<Vec<Value>>());
    }

    fn follow(&self, _den: &Den) -> Vec<PathBuf> {
        vec![system::backup_dir()]
    }
}

fn size_of(n: u64) -> String {
    if n >= 1_000_000 { format!("{:.1} MB", n as f64 / 1e6) } else { format!("{} kB", n.div_ceil(1000)) }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Backups::default());
    app = s.slow(app, "backups.make", |s, _, _: Value| {
        s.lock().store.flush();
        system::back_up(&config_dir(), &system::backup_dir(), "mine").map(|name| format!("Your desktop is saved as {name}."))
    });
    let p = page.clone();
    app = s.slow(app, "backups.restore", move |s, _, name: String| {
        let rt = p.window.get().ok_or("open the page first")?;
        // Nothing may be saved over what comes back, so the settings are held all the while.
        s.act(rt, |den| {
            den.store.flush();
            system::restore(&config_dir(), &system::backup_dir(), &name)?;
            den.store = Store::open();
            den.store.aside = true;
            Ok(())
        })
        .map_err(|e| e.0)?;
        let _ = hypr::request("reload");
        let shell = den::call(&["shell", "restart"], true);
        shell.map(|()| "Your desktop is back as it was then. What was there a moment ago is a backup too.").map_err(|e| format!("Your desktop is back as it was then, but {e}"))
    });
    all.push(("Backups", page));
    app
}
