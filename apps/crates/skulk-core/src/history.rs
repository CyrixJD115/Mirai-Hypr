//! What was contacted before. It stays on this computer, in a file that only
//! its owner can read, and holds no contents: a name, a place, sums and times.
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{BTreeSet, HashMap, VecDeque},
    fs,
    net::IpAddr,
    os::unix::fs::PermissionsExt,
    path::PathBuf,
};

#[derive(Serialize, Deserialize, Clone, Default)]
#[serde(default)]
pub struct Entry {
    pub name: String,
    pub ip: String,
    pub lat: Option<f64>,
    pub lon: Option<f64>,
    pub city: String,
    pub cc: String,
    pub org: String,
    pub apps: BTreeSet<String>,
    pub first: f64,
    pub last: f64,
    pub rx: u64,
    pub tx: u64,
    /// ssh, remote desktop and the like: "out" or "in".
    pub remote: String,
    pub visits: u32,
}
pub struct Moment {
    pub t: f64,
    pub down: f64,
    pub up: f64,
    pub hosts: Vec<(IpAddr, f32, f32)>,
}
#[derive(Default)]
pub struct History {
    all: HashMap<String, Entry>,
    pub fresh: bool, // nothing was known when it began
    dirty: bool,
    pub moments: VecDeque<Moment>,
    pub faces: HashMap<IpAddr, Value>, // how the hosts of those moments looked
}
const KEEP: usize = 6000;
const MOMENTS: usize = 720; // an hour, every five seconds

fn file() -> PathBuf {
    crate::state_dir().join("history.json")
}
impl History {
    pub fn load() -> Self {
        let all: HashMap<String, Entry> = fs::read(file()).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
        Self { fresh: all.is_empty(), all, ..Self::default() }
    }
    pub fn knows_country(&self, cc: &str) -> bool {
        self.all.values().any(|e| e.cc == cc)
    }
    /// Adds to what is known; a visit is new after ten quiet minutes.
    pub fn add(&mut self, seen: Entry) {
        self.dirty = true;
        let key = if seen.name.is_empty() { seen.ip.clone() } else { seen.name.clone() };
        let e = self.all.entry(key).or_insert_with(|| Entry { first: seen.last, ..seen.clone() });
        if e.visits == 0 || seen.last - e.last > 600. {
            e.visits += 1;
        }
        if e.first < seen.last {
            e.rx += seen.rx;
            e.tx += seen.tx;
            e.apps.extend(seen.apps);
        }
        e.last = seen.last;
        (e.ip, e.lat, e.lon, e.city, e.cc, e.org) = (seen.ip, seen.lat, seen.lon, seen.city, seen.cc, seen.org);
        if !seen.remote.is_empty() {
            e.remote = seen.remote;
        }
    }
    pub fn save(&mut self) {
        if !std::mem::take(&mut self.dirty) {
            return;
        }
        if self.all.len() > KEEP {
            let mut ages: Vec<f64> = self.all.values().map(|e| e.last).collect();
            ages.sort_by(f64::total_cmp);
            let from = ages[ages.len() - KEEP];
            self.all.retain(|_, e| e.last >= from);
        }
        if let Ok(b) = serde_json::to_vec(&self.all)
            && crate::write(&file(), &b).is_ok()
        {
            let _ = fs::set_permissions(file(), fs::Permissions::from_mode(0o600));
        }
    }
    pub fn forget(&mut self) {
        *self = Self { fresh: true, ..Self::default() };
        let _ = fs::remove_file(file());
    }
    pub fn list(&self, text: &str, remote: bool, most: usize) -> Vec<&Entry> {
        let t = text.to_lowercase();
        let has = |s: &str| s.to_lowercase().contains(&t);
        let mut out: Vec<&Entry> = self.all.values()
            .filter(|e| (!remote || !e.remote.is_empty()) && (t.is_empty() || has(&e.name) || has(&e.city) || has(&e.org) || e.ip.contains(&t) || e.apps.iter().any(|a| has(a))))
            .collect();
        out.sort_by(|a, b| b.last.total_cmp(&a.last));
        out.truncate(most);
        out
    }
    pub fn countries(&self) -> HashMap<&str, u64> {
        let mut out = HashMap::new();
        for e in self.all.values().filter(|e| !e.cc.is_empty()) {
            *out.entry(&e.cc[..]).or_default() += e.rx + e.tx;
        }
        out
    }
    pub fn remember(&mut self, m: Moment) {
        self.moments.push_back(m);
        if self.moments.len() > MOMENTS {
            self.moments.pop_front();
            if self.moments.len() % 60 == 0 || self.faces.len() > 4000 {
                let used: std::collections::HashSet<IpAddr> = self.moments.iter().flat_map(|m| m.hosts.iter().map(|h| h.0)).collect();
                self.faces.retain(|ip, _| used.contains(ip));
            }
        }
    }
    /// The connections as they were at a time within the last hour.
    pub fn at(&self, t: f64) -> Value {
        let Some(m) = self.moments.iter().min_by(|a, b| (a.t - t).abs().total_cmp(&(b.t - t).abs())) else { return json!({"hosts": []}) };
        let hosts: Vec<Value> = m.hosts.iter().filter_map(|(ip, down, up)| {
            let mut v = self.faces.get(ip)?.clone();
            (v["down"], v["up"], v["live"]) = (json!(down), json!(up), json!(true));
            Some(v)
        }).collect();
        json!({"t": m.t, "down": m.down, "up": m.up, "hosts": hosts})
    }
    pub fn timeline(&self) -> Vec<[f64; 3]> {
        self.moments.iter().map(|m| [m.t.round(), m.down.round(), m.up.round()]).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn visits_sums_and_rewinding() {
        let mut h = History::default();
        let see = |t: f64, rx| Entry { name: "a.example".into(), ip: "1.2.3.4".into(), last: t, rx, cc: "NL".into(), ..Entry::default() };
        for (t, rx) in [(100., 5), (101., 5), (5000., 7)] {
            h.add(see(t, rx));
        }
        let e = h.list("", false, 9)[0];
        assert_eq!((e.visits, e.rx, e.first), (2, 17, 100.));
        assert!(h.knows_country("NL") && !h.knows_country("DE") && h.list("zzz", false, 9).is_empty() && h.list("", true, 9).is_empty());
        let ip: IpAddr = "1.2.3.4".parse().unwrap();
        h.faces.insert(ip, json!({"ip": "1.2.3.4", "down": 0}));
        for t in 0..800 {
            h.remember(Moment { t: t as f64, down: t as f64, up: 0., hosts: vec![(ip, t as f32, 0.)] });
        }
        assert_eq!(h.moments.len(), MOMENTS);
        assert_eq!(h.at(300.2)["hosts"][0]["down"], 300.0);
    }
}
