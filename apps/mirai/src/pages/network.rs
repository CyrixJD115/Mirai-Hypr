//! Network: Wi-Fi, cables and Bluetooth. All of it may take long, so all of it
//! can be stopped, and nothing here waits for anything else.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::system::{self, Air, Blue, Wifi, until};
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

const EVERY: Duration = Duration::from_secs(8);
const SHOWN: usize = 14;

/// Wi-Fi or Bluetooth: what was found, and what is being done.
#[derive(Default)]
struct Half<T> {
    now: Option<Result<T, String>>,
    searching: bool,
    /// The one that is being joined, by its key; `*` is the switch.
    busy: String,
    /// How often something was done here: what was read before that is old.
    turned: u64,
    stop: Arc<AtomicBool>,
}

#[derive(Default)]
struct Network {
    window: OnceLock<Handle>,
    air: Mutex<Half<Air>>,
    blue: Mutex<Half<Blue>>,
}

fn lock<T>(half: &Mutex<Half<T>>) -> MutexGuard<'_, Half<T>> {
    half.lock().unwrap_or_else(PoisonError::into_inner)
}

/// How many bars, 0 to 4.
fn bars(signal: u8) -> u8 {
    (signal.min(100) + 12) / 25
}

/// Those that were there keep their order among those that are as strong, so
/// that the list does not stir with every reading.
fn calm(new: &mut [Wifi], old: &[Wifi]) {
    let was = |w: &Wifi| old.iter().position(|o| o.name == w.name).unwrap_or(usize::MAX);
    new.sort_by_key(|w| (!w.on, !w.known, 4 - bars(w.signal), was(w), 100 - w.signal.min(100)));
}

fn problem<T>(now: Option<&Result<T, String>>) -> &str {
    now.and_then(|r| r.as_ref().err()).map_or("", |e| e.trim_start_matches("Error: "))
}

impl Network {
    fn show_air(&self, half: &Half<Air>) {
        let Some(rt) = self.window.get() else { return };
        let none = Air::default();
        let air = half.now.as_ref().and_then(|r| r.as_ref().ok()).unwrap_or(&none);
        rt.list("wifi", "key", air.near.iter().take(SHOWN).map(|w| json!({ "key": w.name, "bars": bars(w.signal), "locked": w.locked, "on": w.on, "known": w.known, "busy": half.busy == w.name })).collect::<Vec<_>>());
        rt.set("wifi", json!({ "known": half.now.is_some(), "problem": problem(half.now.as_ref()), "here": air.here, "on": air.on, "wires": air.wires, "searching": half.searching, "busy": half.busy }));
    }

    fn show_blue(&self, half: &Half<Blue>) {
        let Some(rt) = self.window.get() else { return };
        let none = Blue::default();
        let blue = half.now.as_ref().and_then(|r| r.as_ref().ok()).unwrap_or(&none);
        rt.list("blue", "key", blue.things.iter().map(|t| json!({ "key": t.id, "title": t.name, "on": t.on, "paired": t.paired, "battery": t.battery.map_or(-1, i32::from), "busy": half.busy == t.id })).collect::<Vec<_>>());
        rt.set("blue", json!({ "known": half.now.is_some(), "problem": problem(half.now.as_ref()), "here": blue.here, "on": blue.on, "searching": half.searching, "busy": half.busy }));
    }
}

/// One half with what differs: how it is read, put in order and shown.
struct Side<T: 'static> {
    page: Arc<Network>,
    half: fn(&Network) -> &Mutex<Half<T>>,
    read: fn(bool) -> Result<T, String>,
    calm: fn(&mut T, &T),
    show: fn(&Network, &Half<T>),
}

impl<T> Clone for Side<T> {
    fn clone(&self) -> Self {
        Self { page: self.page.clone(), ..*self }
    }
}

impl<T: Default> Side<T> {
    /// What was read, in an order that people can follow.
    fn take(&self, h: &mut Half<T>, mut new: Result<T, String>) {
        if let Ok(new) = &mut new {
            (self.calm)(new, h.now.as_ref().and_then(|r| r.as_ref().ok()).unwrap_or(&T::default()));
        }
        h.now = Some(new);
    }

    fn change(&self, act: impl FnOnce(&mut Half<T>)) {
        let mut half = lock((self.half)(&self.page));
        act(&mut half);
        (self.show)(&self.page, &half);
    }

    /// Looks every few seconds, unless something is being done: then what is read is on its way to change.
    fn watch(&self, task: &Task) {
        loop {
            let (before, free) = { let h = lock((self.half)(&self.page)); (h.turned, h.busy.is_empty() && !h.searching) };
            if free {
                let read = until(&|| task.is_cancelled(), || (self.read)(false));
                if task.is_cancelled() {
                    return;
                }
                if lock((self.half)(&self.page)).turned == before {
                    self.change(|h| self.take(h, read));
                }
            }
            if task.wait_cancelled(EVERY) {
                return;
            }
        }
    }

    /// Nothing else is done meanwhile. Answers whether it was stopped.
    fn work<R>(&self, task: &Task, busy: &str, act: impl FnOnce() -> Result<R, String>) -> Option<Result<R, String>> {
        let stop = Arc::new(AtomicBool::new(false));
        {
            let mut h = lock((self.half)(&self.page));
            if !h.busy.is_empty() || h.searching {
                return None;
            }
            h.turned += 1;
            h.stop.clone_from(&stop);
            if busy.is_empty() { h.searching = true } else { busy.clone_into(&mut h.busy) }
            (self.show)(&self.page, &h);
        }
        let over = || stop.load(Ordering::Relaxed) || task.is_cancelled();
        let done = until(&over, act);
        let stopped = over();
        if stopped {
            self.change(|h| (h.busy, h.searching) = (String::new(), false));
        }
        // How it is now, before the row lets go of it.
        let read = (self.read)(false);
        self.change(|h| {
            h.turned += 1;
            self.take(h, read);
            // Once this one was stopped, another may be at it already.
            if Arc::ptr_eq(&h.stop, &stop) {
                (h.busy, h.searching) = (String::new(), false);
            }
        });
        (!stopped).then_some(done)
    }

    fn stop(&self) {
        lock((self.half)(&self.page)).stop.store(true, Ordering::Relaxed);
    }

    /// Search anew. What is found shows at the end.
    fn search(&self, task: &Task) {
        let _ = self.work(task, "", || (self.read)(true));
    }
}

impl Page for Network {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.show_air(&lock(&self.air));
        self.show_blue(&lock(&self.blue));
    }

    /// Joining goes on, searching does not.
    fn left(&self, _: &mut Den, _: &Handle) {
        let (air, blue) = (lock(&self.air), lock(&self.blue));
        for (searching, stop) in [(air.searching, &air.stop), (blue.searching, &blue.stop)] {
            if searching {
                stop.store(true, Ordering::Relaxed);
            }
        }
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Network::default());
    all.push(("Network", page.clone()));
    let air = Side::<Air> { page: page.clone(), half: |n| &n.air, read: system::air, calm: |new, old| calm(&mut new.near, &old.near), show: Network::show_air };
    let blue = Side::<Blue> { page, half: |n| &n.blue, read: system::blue, calm: |_, _| {}, show: Network::show_blue };

    let (a, b) = (air.clone(), blue.clone());
    let app = s.slow(app, "network.watch", move |_, task, _: Value| {
        a.watch(task);
        Ok(())
    });
    let app = s.slow(app, "network.watchBlue", move |_, task, _: Value| {
        b.watch(task);
        Ok(())
    });
    let (a, b) = (air.clone(), blue.clone());
    let app = s.slow(app, "network.search", move |_, task, _: Value| {
        a.search(task);
        Ok(())
    });
    let app = s.slow(app, "network.searchBlue", move |_, task, _: Value| {
        b.search(task);
        Ok(())
    });
    let (a, b) = (air.clone(), blue.clone());
    let app = s.slow(app, "network.power", move |_, task, on: bool| a.work(task, "*", || system::wifi_power(on)).unwrap_or(Ok(())));
    let app = s.slow(app, "network.powerBlue", move |_, task, on: bool| b.work(task, "*", || system::blue_power(on)).unwrap_or(Ok(())));
    let (a, b) = (air.clone(), blue.clone());
    // Answers whether another password may help. What was wrong is said from here: the page may be left by now.
    let app = s.slow(app, "network.join", move |_, task, (name, password): (String, String)| {
        let one = lock(&a.page.air).now.as_ref().and_then(|r| r.as_ref().ok()).and_then(|n| n.near.iter().find(|w| w.name == name)).cloned();
        let one = one.ok_or_else(|| format!("{name} is not in reach any more"))?;
        let done = a.work(task, &name, || system::wifi_join(&one, &password));
        let Some(Err(wrong)) = done else { return Ok(false) };
        if let Some(rt) = a.page.window.get() {
            rt.emit("say", &wrong);
        }
        Ok(one.locked && !one.on && wrong.contains("password"))
    });
    let app = s.slow(app, "network.pair", move |_, task, id: String| {
        let one = lock(&b.page.blue).now.as_ref().and_then(|r| r.as_ref().ok()).and_then(|n| n.things.iter().find(|t| t.id == id)).cloned();
        let one = one.ok_or("it is not there any more")?;
        b.work(task, &id, || system::blue_join(&one)).unwrap_or(Ok(()))
    });
    s.slow(app, "network.stop", move |_, _, which: String| {
        if which == "blue" { blue.stop() } else { air.stop() }
        Ok(())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_list_does_not_stir() {
        let w = |name: &str, signal, on, known| Wifi { name: name.into(), signal, locked: true, on, known };
        let old = [w("home", 80, true, true), w("b", 52, false, false), w("a", 50, false, false)];
        let mut new = [w("a", 55, false, false), w("b", 49, false, false), w("strong", 97, false, false), w("home", 70, true, true)];
        calm(&mut new, &old);
        assert_eq!(new.each_ref().map(|w| w.name.as_str()), ["home", "strong", "b", "a"]);
        assert_eq!([0, 12, 13, 50, 100, 255].map(bars), [0, 0, 1, 2, 4, 4]);
    }
}
