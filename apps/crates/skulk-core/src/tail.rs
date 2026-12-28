//! The tailnet: which machines are in it, how they are reached and where they
//! are. Asked from the Tailscale that runs here.
use crate::geo::{Geo, Place, is_private};
use serde_json::{Value, json};
use std::{
    collections::HashMap,
    io::{Read, Write},
    net::{IpAddr, SocketAddr},
    os::unix::net::UnixStream,
    process::Command,
    time::Duration,
};

fn local_api(path: &str) -> Option<Value> {
    let mut s = UnixStream::connect("/run/tailscale/tailscaled.sock").ok()?;
    s.set_read_timeout(Some(Duration::from_secs(5))).ok()?;
    write!(s, "GET /localapi/v0/{path} HTTP/1.0\r\nHost: local-tailscaled.sock\r\n\r\n").ok()?;
    let mut all = Vec::new();
    s.read_to_end(&mut all).ok()?;
    let at = all.windows(4).position(|w| w == b"\r\n\r\n")?;
    serde_json::from_slice(&all[at + 4..]).ok()
}

#[derive(Clone, Debug)]
pub struct Relay {
    pub id: u64,
    pub code: String,
    pub name: String,
    pub lat: f64,
    pub lon: f64,
}
#[derive(Default)]
pub struct Tail {
    pub relays: Vec<Relay>,
    ends: HashMap<String, Vec<IpAddr>>, // machine -> the public addresses it was seen at
    last: HashMap<String, (u64, u64, f64)>,
    pub by_ip: HashMap<IpAddr, String>,
    pub own: Vec<IpAddr>,
}
fn public(addr: &str) -> Option<IpAddr> {
    let ip = addr.parse::<SocketAddr>().map(|a| a.ip()).or_else(|_| addr.parse()).ok()?;
    (!is_private(ip)).then_some(ip)
}
fn texts(v: &Value) -> impl Iterator<Item = &str> {
    v.as_array().into_iter().flatten().filter_map(Value::as_str)
}

impl Tail {
    /// Takes over what another has learned; what this one counts stays.
    pub fn replace_known(&mut self, t: Self) {
        if !t.relays.is_empty() {
            self.relays = t.relays;
        }
        if !t.ends.is_empty() {
            self.ends = t.ends;
        }
    }
    /// The slow part: relays and the addresses the others were last seen at.
    pub fn learn(&mut self) {
        if let Some(map) = local_api("derpmap") {
            self.relays = relays(&map);
        }
        // Only the command can say this, in a format that may change.
        let Ok(out) = Command::new("tailscale").args(["debug", "netmap"]).output() else { return };
        let map: Value = serde_json::from_slice(&out.stdout).unwrap_or_default();
        for p in map["Peers"].as_array().into_iter().flatten() {
            if let Some(name) = p["Name"].as_str() {
                self.ends.insert(name.to_owned(), texts(&p["Endpoints"]).filter_map(public).collect());
            }
        }
    }
    pub fn relay(&self, code: &str) -> Option<&Relay> {
        self.relays.iter().find(|r| r.code == code)
    }
    /// Everything about each machine, None without Tailscale.
    pub fn look(&mut self, geo: &Geo) -> Option<Value> {
        let s = local_api("status")?;
        let now = crate::now();
        self.own = texts(&s["Self"]["Addrs"]).filter_map(public).collect();
        self.by_ip.clear();
        let mut peers = Vec::new();
        for p in s["Peer"].as_object().into_iter().flatten().map(|(_, p)| p) {
            let id = p["DNSName"].as_str().unwrap_or_default().to_owned();
            let name = id.split('.').next().filter(|n| !n.is_empty()).or(p["HostName"].as_str()).unwrap_or("?").to_owned();
            let ips: Vec<&str> = texts(&p["TailscaleIPs"]).collect();
            for ip in ips.iter().filter_map(|i| i.parse().ok()) {
                self.by_ip.insert(ip, name.clone());
            }
            let relay = self.relay(p["Relay"].as_str().unwrap_or_default()).cloned();
            let direct = p["CurAddr"].as_str().filter(|a| !a.is_empty());
            let end = direct.and_then(public).or_else(|| {
                let all = self.ends.get(&id)?;
                all.iter().find(|i| i.is_ipv4()).or(all.first()).copied()
            });
            // Its own address says the town. Its relay only says the region.
            let same = end.is_some_and(|e| self.own.contains(&e)) || direct.is_some_and(|d| public(d).is_none());
            let (at, by): (Option<Place>, &str) = match end.and_then(|e| geo.place(e)) {
                Some(p) => (Some(p), if same { "here" } else { "address" }),
                None if same => (None, "here"),
                None => (relay.as_ref().map(|r| Place { lat: r.lat, lon: r.lon, city: r.name.clone(), ..Place::default() }), "relay"),
            };
            let (rx, tx) = (p["RxBytes"].as_u64().unwrap_or(0), p["TxBytes"].as_u64().unwrap_or(0));
            let (down, up) = match self.last.insert(id.clone(), (rx, tx, now)) {
                Some((r, t, when)) if now > when => (rx.saturating_sub(r) as f64 / (now - when), tx.saturating_sub(t) as f64 / (now - when)),
                _ => (0., 0.),
            };
            let place = at.unwrap_or_default();
            peers.push(json!({
                "id": id, "name": name, "os": p["OS"], "ip": ips.first(), "online": p["Online"], "active": p["Active"],
                "direct": direct, "address": end, "org": end.and_then(|e| geo.org(e)).map(|o| o.1),
                "relay": relay.as_ref().map(|r| &r.name), "relayAt": relay.as_ref().map(|r| [r.lat, r.lon]), "seen": p["LastSeen"],
                "lat": place.lat, "lon": place.lon, "city": place.city, "region": place.region, "cc": place.cc, "by": if by == "relay" && relay.is_none() { "" } else { by },
                "rx": rx, "tx": tx, "down": down, "up": up, "exit": p["ExitNode"], "canExit": p["ExitNodeOption"],
            }));
        }
        peers.sort_by_key(|p| (p["online"] != true, p["name"].as_str().unwrap_or_default().to_lowercase()));
        Some(json!({"on": "tail", "running": s["BackendState"] == "Running", "name": s["Self"]["HostName"], "net": s["CurrentTailnet"]["Name"],
            "ip": s["TailscaleIPs"][0], "relay": s["Self"]["Relay"], "peers": peers}))
    }
}
fn relays(map: &Value) -> Vec<Relay> {
    map["Regions"].as_object().into_iter().flatten().filter_map(|(_, r)| {
        Some(Relay { id: r["RegionID"].as_u64()?, code: r["RegionCode"].as_str()?.into(), name: r["RegionName"].as_str()?.into(), lat: r["Latitude"].as_f64()?, lon: r["Longitude"].as_f64()? })
    }).collect()
}
/// How far each relay is, measured now: region -> milliseconds.
pub fn race() -> HashMap<u64, f64> {
    let Ok(out) = Command::new("tailscale").args(["netcheck", "--format=json"]).output() else { return HashMap::new() };
    let v: Value = serde_json::from_slice(&out.stdout).unwrap_or_default();
    v["RegionLatency"].as_object().into_iter().flatten().filter_map(|(k, v)| Some((k.parse().ok()?, v.as_f64()? / 1e6))).collect()
}
/// (milliseconds, through what)
pub fn ping(ip: &str) -> Result<(f64, String), String> {
    ip.parse::<IpAddr>().map_err(|e| e.to_string())?;
    let out = Command::new("tailscale").args(["ping", "--c", "3", "--timeout", "3s", ip]).output().map_err(|e| e.to_string())?;
    pong(&String::from_utf8_lossy(&out.stdout)).ok_or_else(|| "no answer".into())
}
fn pong(text: &str) -> Option<(f64, String)> {
    text.lines().rev().filter(|l| l.starts_with("pong")).find_map(|l| {
        let (way, ms) = l.split_once(" via ")?.1.rsplit_once(" in ")?;
        Some((ms.trim().strip_suffix("ms")?.parse().ok()?, way.to_owned()))
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn reads_what_tailscale_says() {
        assert_eq!(pong("pong from den (100.74.133.65) via DERP(ord) in 113ms\ndirect connection not established"), Some((113., "DERP(ord)".into())));
        assert_eq!(pong("timeout\npong from den (100.1.1.1) via DERP(ord) in 90ms\npong from den (100.1.1.1) via 203.0.113.4:41641 in 21ms").unwrap().1, "203.0.113.4:41641");
        assert_eq!(pong("no reply"), None);
        assert!(public("192.168.1.4:41641").is_none() && public("100.120.7.128:26436").is_none());
        assert!(public("[2605:59ca:50c9:7b08::1]:41641").is_some());
        assert!(ping("--help").is_err());
    }
}
