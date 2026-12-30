//! Home: who and what this computer is, and how it is doing. Only while the
//! page is there and the window in use does anything look.

use den_core::machine::{self, Live, Watcher, bytes, rate, span};
use rt::{Handle, Task};
use serde_json::{Value, json};
use std::sync::{Mutex, OnceLock, PoisonError};
use std::time::{Duration, Instant};

pub const SAMPLE: Duration = Duration::from_secs(2);
/// Readings that fit: the last minute, one that comes in and one that goes.
const ROOM: usize = 32;

/// Nothing where nobody looked.
type Past = Vec<Option<f64>>;

#[derive(Default)]
struct Seen {
    watcher: Watcher,
    cpu: Past,
    net: Past,
    last: Option<Instant>,
    /// Which reading this is, so that the window knows a new one.
    n: u64,
}

#[derive(Default)]
pub struct Home {
    seen: Mutex<Seen>,
    window: OnceLock<Handle>,
}

fn push(past: &mut Past, missed: usize, v: f64) {
    past.extend(std::iter::repeat_n(None, missed.min(ROOM)));
    past.push(Some((v * 1e3).round() / 1e3));
    past.drain(..past.len().saturating_sub(ROOM));
    if past.iter().flatten().count() < 2 {
        past.drain(..past.len() - 1);
    }
}

/// What the page draws, in the words it says it in.
fn show(l: &Live, cpu: &Past, net: &Past, steps: usize, n: u64) -> Value {
    let ring = |name, value: f64, small: String, danger| json!({ "name": name, "value": value.clamp(0.0, 1.0), "small": small, "danger": danger });
    let mut rings = vec![
        ring("Processor", l.cpu, if l.heat > 0.0 { format!("{:.0} °C", l.heat) } else { "%".into() }, l.heat > 92.0),
        ring("Memory", l.memory, bytes(l.memory_used), l.memory > 0.9),
        ring("Disk", l.disk, format!("{} free", bytes(l.disk_free)), l.disk > 0.9),
    ];
    if let Some(b) = l.battery {
        rings.push(ring("Battery", b, if l.charging { "plugged in" } else { "on battery" }.into(), b < 0.2 && !l.charging));
    }
    json!({ "n": n, "steps": steps, "every": SAMPLE.as_millis() as u64, "rings": rings, "up": span(l.uptime), "graphs": [
        { "name": "Load", "says": format!("{:.0} %", l.cpu * 100.0), "past": cpu },
        { "name": "Network", "says": format!("↓ {}   ↑ {}", rate(l.down), rate(l.up)), "past": net },
    ] })
}

impl Home {
    pub fn begin(&self, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        // The rings are there at once and fill when there is a reading.
        let l = Live { battery: machine::battery().map(|_| 0.0), charging: true, ..Live::default() };
        rt.set("live", show(&l, &vec![], &vec![], 0, 0));
        rt.set("facts", json!({ "user": "", "host": "", "lines": [] }));
    }

    /// What does not change while we look. Asking the hardware takes a moment.
    pub fn facts(&self) {
        let f = machine::facts();
        if let Some(rt) = self.window.get() {
            rt.set("facts", json!({ "user": f.user, "host": f.host, "lines": f.lines() }));
        }
    }

    /// Looks every two seconds until the page is left.
    pub fn watch(&self, task: &Task) {
        let mut s = self.seen.lock().unwrap_or_else(PoisonError::into_inner);
        if s.last.is_none() {
            // Load and traffic are what happened between two looks.
            s.watcher.look();
            if task.wait_cancelled(Duration::from_millis(300)) {
                return;
            }
        }
        while !task.is_cancelled() {
            let missed = s.last.map_or(0, |t| (t.elapsed().as_secs_f64() / SAMPLE.as_secs_f64()).round().max(1.0) as usize - 1);
            s.last = Some(Instant::now());
            s.n += 1;
            let l = s.watcher.look();
            push(&mut s.cpu, missed, l.cpu);
            push(&mut s.net, missed, l.traffic());
            if let Some(rt) = self.window.get() {
                rt.set("live", show(&l, &s.cpu, &s.net, missed + 1, s.n));
            }
            if task.wait_cancelled(SAMPLE) {
                return;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_minute_with_the_time_away_left_open() {
        let mut p = vec![];
        push(&mut p, 0, 0.25);
        push(&mut p, 0, 0.5);
        push(&mut p, 2, 0.75);
        assert_eq!(p, [Some(0.25), Some(0.5), None, None, Some(0.75)]);
        for _ in 0..50 {
            push(&mut p, 0, 1.0);
        }
        assert_eq!(p.len(), ROOM);
        push(&mut p, 10_000, 0.1);
        assert_eq!(p, [Some(0.1)], "after a long time it begins anew");
    }

    #[test]
    fn rings_say_what_is_wrong() {
        let l = Live { cpu: 0.4, heat: 95.0, memory: 0.5, battery: Some(0.1), ..Live::default() };
        let v = show(&l, &vec![], &vec![], 1, 1);
        assert_eq!((&v["rings"][0]["small"], &v["rings"][0]["danger"], &v["rings"][3]["danger"]), (&json!("95 °C"), &json!(true), &json!(true)));
        let v = show(&Live::default(), &vec![], &vec![], 1, 1);
        assert_eq!((v["rings"].as_array().map(Vec::len), &v["rings"][0]["small"]), (Some(3), &json!("%")), "no battery, no sensor");
    }
}
