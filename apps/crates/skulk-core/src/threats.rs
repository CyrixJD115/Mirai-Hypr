//! Public lists of bad addresses, kept on this computer and compared here.
use serde_json::Value;
use std::{
    collections::{HashMap, HashSet},
    net::IpAddr,
    sync::RwLock,
};

#[derive(Default)]
struct Lists {
    control: HashMap<IpAddr, String>, // servers that command malware (abuse.ch Feodo)
    noisy: HashMap<IpAddr, u64>,      // most reported today (SANS DShield)
    tor: HashSet<IpAddr>,
    stolen: Vec<(u128, u32, bool)>, // networks run by criminals (Spamhaus DROP)
}
#[derive(Default)]
pub struct Threats(RwLock<Lists>);

fn bits(ip: IpAddr) -> (u128, bool) {
    match ip {
        IpAddr::V4(a) => (u128::from(u32::from(a)) << 96, false),
        IpAddr::V6(a) => (u128::from(a), true),
    }
}
pub fn network(cidr: &str) -> Option<(u128, u32, bool)> {
    let (ip, len) = cidr.split_once('/')?;
    let (b, six) = bits(ip.parse().ok()?);
    let len = len.parse::<u32>().ok().filter(|l| *l <= if six { 128 } else { 32 })?;
    Some((b, len, six))
}
fn within(ip: IpAddr, (net, len, six): (u128, u32, bool)) -> bool {
    let (b, s) = bits(ip);
    s == six && (len == 0 || (b ^ net) >> (128 - len) == 0)
}

impl Threats {
    pub fn update(&self) {
        let text = |name: &str, url: &str, h| crate::cached(name, url, h, 8 << 20).map(|b| String::from_utf8_lossy(&b).into_owned()).unwrap_or_default();
        let mut l = Lists::default();
        let feodo: Value = serde_json::from_str(&text("feodo.json", "https://feodotracker.abuse.ch/downloads/ipblocklist.json", 6.)).unwrap_or_default();
        for e in feodo.as_array().into_iter().flatten() {
            if let Some(ip) = e["ip_address"].as_str().and_then(|s| s.parse().ok()) {
                l.control.insert(ip, e["malware"].as_str().unwrap_or("malware").to_owned());
            }
        }
        let shield: Value = serde_json::from_str(&text("dshield.json", "https://isc.sans.edu/api/topips/records/100?json", 6.)).unwrap_or_default();
        for e in shield.as_array().into_iter().flatten() {
            if let Some(ip) = e["source"].as_str().and_then(|s| s.parse().ok()) {
                l.noisy.insert(ip, e["reports"].as_u64().unwrap_or(0));
            }
        }
        l.tor = text("tor.txt", "https://check.torproject.org/torbulkexitlist", 6.).lines().filter_map(|s| s.trim().parse().ok()).collect();
        for (name, url) in [("drop4.json", "https://www.spamhaus.org/drop/drop_v4.json"), ("drop6.json", "https://www.spamhaus.org/drop/drop_v6.json")] {
            for line in text(name, url, 12.).lines() {
                l.stolen.extend(serde_json::from_str::<Value>(line).ok().and_then(|v| network(v["cidr"].as_str()?)));
            }
        }
        *self.0.write().unwrap() = l;
    }
    pub fn size(&self) -> usize {
        let l = self.0.read().unwrap();
        l.control.len() + l.noisy.len() + l.tor.len() + l.stolen.len()
    }
    /// (what it is, is it dangerous?)
    pub fn check(&self, ip: IpAddr) -> Option<(String, bool)> {
        let l = self.0.read().unwrap();
        if let Some(m) = l.control.get(&ip) {
            return Some((format!("{m} control server (abuse.ch)"), true));
        }
        if l.stolen.iter().any(|n| within(ip, *n)) {
            return Some(("network on Spamhaus DROP".into(), true));
        }
        if let Some(n) = l.noisy.get(&ip) {
            return Some((format!("{n} attacks reported today (DShield)"), true));
        }
        l.tor.contains(&ip).then(|| ("Tor exit".into(), false))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn networks_hold_their_own() {
        let n = network("1.10.16.0/20").unwrap();
        assert!(within("1.10.31.255".parse().unwrap(), n) && !within("1.10.32.0".parse().unwrap(), n));
        let six = network("2a06:e480::/29").unwrap();
        assert!(within("2a06:e487::1".parse().unwrap(), six) && !within("2a06:e488::".parse().unwrap(), six) && !within("1.2.3.4".parse().unwrap(), six));
        assert!(network("1.2.3.4/33").is_none());
    }
}
