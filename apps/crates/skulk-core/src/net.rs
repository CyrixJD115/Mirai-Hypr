//! This computer's connections, once a second: who talks to whom, how fast,
//! and where that is.
use crate::{
    diag::{self, Key, Owners, Proto, Socket},
    geo::{self, Place},
    history::{Entry, Moment},
    hub::Hub,
    names::Source,
};
use serde_json::{Value, json};
use std::{
    collections::{BTreeSet, HashMap, HashSet},
    net::IpAddr,
};

struct Flow {
    bytes: (u64, u64),
    seen: u64,
}
#[derive(Default)]
struct Host {
    place: Option<Place>,
    org: Option<(u32, String)>,
    located: bool,
    flag: Option<(String, bool)>,
    apps: BTreeSet<String>,
    ports: BTreeSet<u16>,
    down: f64,
    up: f64,
    rx: u64,
    tx: u64,
    rtt: Option<f64>,
    best: Option<f64>,
    conns: u32,
    udp: bool, // carries traffic that nobody counts
    inbound: bool,
    first: f64,
    last: f64,
    told: bool,
    noted: (u64, u64), // what the history already has
}
#[derive(Default)]
pub struct Watch {
    flows: HashMap<Key, Flow>,
    hosts: HashMap<IpAddr, Host>,
    owners: Owners,
    wires: Option<(u64, u64)>,
    when: f64,
    turn: u64,
    ports: HashSet<(Proto, u16)>,
    sums: (u64, u64),
}
/// Doors into other computers.
fn is_remote(port: u16) -> bool {
    matches!(port, 22 | 2222 | 3389 | 5900..=5903 | 5938 | 21115..=21119)
}
fn service(port: u16) -> &'static str {
    match port {
        20 | 21 => "FTP",
        22 => "SSH",
        25 | 465 | 587 => "Mail",
        53 => "DNS",
        67 | 68 => "DHCP",
        80 | 8080 => "HTTP",
        123 => "Clock",
        137..=139 | 445 => "Windows shares",
        443 | 8443 => "HTTPS",
        631 => "Printing",
        993 | 143 => "IMAP",
        1716 => "KDE Connect",
        2049 => "NFS",
        3306 => "MySQL",
        3389 => "Remote desktop",
        5037 => "Android debugging",
        5353 => "mDNS",
        5355 => "LLMNR",
        5432 => "PostgreSQL",
        5900..=5903 => "VNC",
        6379 => "Redis",
        6463..=6472 => "Discord",
        8096 | 8920 => "Jellyfin",
        11434 => "Ollama",
        21115..=21119 => "RustDesk",
        27036 | 27031 => "Steam",
        32400 => "Plex",
        41641 => "Tailscale",
        51820 => "WireGuard",
        _ => "",
    }
}
/// Who can reach a door: this computer, the tailnet, one network, everyone near.
fn open_to(ip: IpAddr) -> &'static str {
    if ip.is_loopback() { "self" } else if geo::is_tailnet(ip) { "tailnet" } else if ip.is_unspecified() { "all" } else { "network" }
}

impl Watch {
    pub fn tick(&mut self, hub: &Hub) -> Value {
        let now = crate::now();
        let dt = if self.when > 0. { (now - self.when).max(0.05) } else { 0. };
        self.when = now;
        self.turn += 1;
        let begun = self.turn > 1;
        let sockets = diag::sockets().unwrap_or_default();
        self.owners.update(&sockets);
        let doors: HashSet<u16> = sockets.iter().filter(|s| s.state == diag::LISTEN).map(|s| s.key.local.1).collect();
        for h in self.hosts.values_mut() {
            (h.down, h.up, h.conns, h.rtt, h.udp) = (0., 0., 0, None, false);
        }
        let (mut inside, mut tcp) = (0, (0, 0));
        for s in &sockets {
            if s.state == diag::LISTEN || s.key.remote.1 == 0 || s.key.remote.0.is_unspecified() {
                continue;
            }
            let ip = s.key.remote.0;
            if ip.is_loopback() || ip == s.key.local.0 {
                inside += 1;
                continue;
            }
            // A connection that was there before us has old bytes; those of a
            // new one are all from this second.
            let bytes = s.bytes.unwrap_or_default();
            let old = self.flows.insert(s.key, Flow { bytes, seen: self.turn }).map(|f| f.bytes).unwrap_or(if begun { (0, 0) } else { bytes });
            let got = (bytes.0.saturating_sub(old.0), bytes.1.saturating_sub(old.1));
            let h = self.hosts.entry(ip).or_insert_with(|| Host { first: now, ..Host::default() });
            h.add(got, dt);
            if !geo::is_tailnet(ip) {
                tcp = (tcp.0 + got.0, tcp.1 + got.1);
            }
            h.conns += 1;
            h.last = now;
            h.udp |= s.bytes.is_none();
            if let Some((_, app)) = self.owners.of(s.inode) {
                h.apps.insert(app.clone());
            }
            h.inbound = s.key.proto == Proto::Tcp && doors.contains(&s.key.local.1);
            h.ports.insert(if h.inbound { s.key.local.1 } else { s.key.remote.1 });
            if let Some((rtt, best)) = s.rtt {
                h.rtt = Some(h.rtt.map_or(rtt, |r| r.min(rtt)));
                h.best = Some(h.best.map_or(best, |b| b.min(best)));
            }
        }
        self.flows.retain(|_, f| f.seen == self.turn);
        // With deep capture, what UDP carries is counted as well.
        let deep = hub.deep.lock().unwrap().take();
        if let Some(d) = &deep {
            for ((ip, port), got) in &d.udp {
                let h = self.hosts.entry(*ip).or_insert_with(|| Host { first: now, ..Host::default() });
                h.add(*got, dt);
                h.ports.insert(*port);
                h.last = now;
                h.udp = false;
                h.conns = h.conns.max(1);
            }
            for (ip, name) in &d.names {
                hub.names.learn(*ip, name, Source::Seen);
            }
        }
        self.hosts.retain(|_, h| now - h.last < 45.);

        let wires = diag::wires();
        let rate = |a: u64, b: u64| if dt > 0. { a.saturating_sub(b) as f64 / dt } else { 0. };
        let was = self.wires.replace(wires).unwrap_or(wires);
        let (down, up) = (rate(wires.0, was.0), rate(wires.1, was.1));
        self.sums = (self.sums.0 + wires.0.saturating_sub(was.0), self.sums.1 + wires.1.saturating_sub(was.1));

        let home = hub.home();
        let mut list = Vec::with_capacity(self.hosts.len());
        let mut bare = Vec::new();
        let mut moment = Moment { t: now, down, up, hosts: Vec::new() };
        let tail = hub.tail.lock().unwrap().by_ip.clone();
        let mut history = hub.history.lock().unwrap();
        for (ip, h) in &mut self.hosts {
            let private = geo::is_private(*ip);
            if !h.located && !private && hub.geo.ready() {
                (h.place, h.org, h.located) = (hub.geo.place(*ip), hub.geo.org(*ip), true);
            }
            if self.turn % 30 == 1 || h.flag.is_none() && !h.told {
                h.flag = hub.threats.check(*ip).filter(|_| !private);
            }
            let known = tail.get(ip).map(|n| (n.clone(), "tailnet")).or_else(|| hub.names.get(*ip).map(|(n, s)| (n, match s { Source::Owner => "owner", Source::Seen => "seen" })));
            if known.is_none() && !private {
                bare.push(*ip);
            }
            let (name, by) = known.unwrap_or_default();
            let remote = h.ports.iter().any(|p| is_remote(*p));
            let kind = if tail.contains_key(ip) || geo::is_tailnet(*ip) { "tail" } else if remote { "remote" } else if private { "lan" } else { "web" };
            let far = home.as_ref().zip(h.place.as_ref()).map(|(h, p)| crate::distance((h.lat, h.lon), (p.lat, p.lon)));
            // 300 km for not knowing exactly where either end is.
            let lie = far.zip(h.best).is_some_and(|(km, ms)| km > crate::reach(ms) + 300.);
            // What Skulk itself fetches is shown, but it is no news and no history.
            let ours = !h.apps.is_empty() && h.apps.iter().all(|a| a == "skulkd");
            if let Some(p) = &h.place
                && !ours
                && !h.told
                && hub.threats.size() > 0
            {
                h.told = true;
                if let Some((what, true)) = &h.flag {
                    let app = h.apps.first().map_or("Something", |a| a.as_str());
                    hub.event("threat", 3, &format!("{app} talks to {ip}: {what}"), Some((p.lat, p.lon)));
                } else if !history.fresh && !p.cc.is_empty() && !history.knows_country(&p.cc) {
                    let who = if name.is_empty() { ip.to_string() } else { name.clone() };
                    hub.event("country", 1, &format!("First contact with {}: {who}", p.country), Some((p.lat, p.lon)));
                }
            }
            let v = json!({
                "ip": ip, "name": name, "by": by, "kind": kind, "in": h.inbound, "live": h.conns > 0, "conns": h.conns,
                "lat": h.place.as_ref().map(|p| p.lat), "lon": h.place.as_ref().map(|p| p.lon),
                "city": h.place.as_ref().map(|p| &p.city), "region": h.place.as_ref().map(|p| &p.region), "country": h.place.as_ref().map(|p| &p.country), "cc": h.place.as_ref().map(|p| &p.cc),
                "asn": h.org.as_ref().map(|o| o.0), "org": h.org.as_ref().map(|o| &o.1),
                "apps": h.apps, "ports": h.ports, "service": h.ports.iter().map(|p| service(*p)).find(|s| !s.is_empty()),
                "down": h.down.round(), "up": h.up.round(), "rx": h.rx, "tx": h.tx, "uncounted": h.udp && deep.is_none(),
                "rtt": h.rtt, "best": h.best, "far": far.map(f64::round), "lie": lie,
                "flag": h.flag.as_ref().map(|f| &f.0), "bad": h.flag.as_ref().is_some_and(|f| f.1), "first": h.first,
            });
            // A little patience, so that the name is known when it is noted.
            if hub.keeps_history() && !ours && (!private || remote) && now - h.first > 4. && (h.noted != (h.rx, h.tx) || h.noted == (0, 0)) {
                let (p, new) = (h.place.clone().unwrap_or_default(), (h.rx - h.noted.0, h.tx - h.noted.1));
                h.noted = (h.rx, h.tx);
                history.add(Entry {
                    name: if by == "owner" { String::new() } else { name.clone() }, ip: ip.to_string(),
                    lat: h.place.as_ref().map(|p| p.lat), lon: h.place.as_ref().map(|p| p.lon), city: p.city, cc: p.cc,
                    org: h.org.as_ref().map(|o| o.1.clone()).unwrap_or_default(), apps: h.apps.clone(), last: now, rx: new.0, tx: new.1,
                    remote: if !remote { "" } else if h.inbound { "in" } else { "out" }.into(), ..Entry::default()
                });
            }
            if h.conns > 0 {
                moment.hosts.push((*ip, h.down as f32, h.up as f32));
                if self.turn % 5 == 0 {
                    history.faces.insert(*ip, v.clone());
                }
            }
            list.push(v);
        }
        if self.turn % 5 == 0 {
            history.remember(moment);
        }
        drop(history);
        hub.unnamed(bare);
        list.sort_by(|a, b| {
            let w = |v: &Value| v["down"].as_f64().unwrap_or(0.) + v["up"].as_f64().unwrap_or(0.);
            w(b).total_cmp(&w(a)).then_with(|| b["rx"].as_u64().cmp(&a["rx"].as_u64())).then_with(|| a["ip"].as_str().cmp(&b["ip"].as_str()))
        });
        let ports = self.doors(&sockets, hub, begun);
        json!({
            "on": "net", "t": now, "hosts": list, "ports": ports, "inside": inside, "down": down.round(), "up": up.round(),
            // Counted on the wire, but on no TCP connection: QUIC, games, calls, tunnels, and the envelopes of it all.
            "rest": [(down - tcp.0 as f64 / dt.max(1e-9)).max(0.).round(), (up - tcp.1 as f64 / dt.max(1e-9)).max(0.).round()],
            "sum": [self.sums.0, self.sums.1], "deep": deep.is_some(),
            "home": home.map(|h| json!({"lat": h.lat, "lon": h.lon, "name": h.city, "sure": hub.home_is_set()})),
        })
    }
    fn doors(&mut self, sockets: &[Socket], hub: &Hub, begun: bool) -> Vec<Value> {
        let mut out: HashMap<(Proto, u16), (Vec<IpAddr>, Option<(u32, String)>, u32)> = HashMap::new();
        for s in sockets {
            let (ip, port) = s.key.local;
            let udp = s.key.proto == Proto::Udp;
            // An unconnected UDP socket with a high number is somebody's own errand.
            if port == 0 || (udp && (s.state != diag::CLOSE || s.key.remote.1 != 0 || (port >= 32768 && port != 41641))) || (!udp && s.state != diag::LISTEN) {
                continue;
            }
            let e = out.entry((s.key.proto, port)).or_insert((vec![], None, s.uid));
            e.0.push(ip);
            e.1 = e.1.take().or_else(|| self.owners.of(s.inode).cloned());
        }
        let mut list: Vec<_> = out.into_iter().map(|((proto, port), (ips, who, uid))| {
            let reach = ["all", "network", "tailnet", "self"].into_iter().find(|r| ips.iter().any(|i| open_to(*i) == *r)).unwrap_or("self");
            let app = who.as_ref().map(|w| w.1.clone());
            if self.ports.insert((proto, port)) && begun && reach == "all" && proto == Proto::Tcp {
                hub.event("port", 2, &format!("{} opened port {port} to the whole network", app.as_deref().unwrap_or("A system service")), None);
            }
            (port, json!({"proto": if proto == Proto::Tcp { "tcp" } else { "udp" }, "port": port, "reach": reach, "app": app, "pid": who.map(|w| w.0), "system": uid == 0, "service": service(port)}))
        }).collect();
        let open: HashSet<(Proto, u16)> = list.iter().map(|(p, v)| (if v["proto"] == "tcp" { Proto::Tcp } else { Proto::Udp }, *p)).collect();
        self.ports.retain(|p| open.contains(p));
        list.sort_by_key(|(p, v)| (["all", "network", "tailnet", "self"].iter().position(|r| v["reach"] == *r), *p));
        list.into_iter().map(|p| p.1).collect()
    }
}
impl Host {
    fn add(&mut self, got: (u64, u64), dt: f64) {
        self.rx += got.0;
        self.tx += got.1;
        if dt > 0. {
            self.down += got.0 as f64 / dt;
            self.up += got.1 as f64 / dt;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{io::{Read, Write}, net::{TcpListener, TcpStream}};
    #[test]
    fn doors_are_sorted_by_who_can_reach_them() {
        for (ip, to) in [("127.0.0.1", "self"), ("::", "all"), ("0.0.0.0", "all"), ("100.100.1.1", "tailnet"), ("192.168.1.2", "network")] {
            assert_eq!(open_to(ip.parse().unwrap()), to);
        }
        assert!(is_remote(22) && !is_remote(443));
    }
    #[test]
    fn a_tick_sees_ports_and_keeps_loopback_off_the_map() {
        let hub = Hub::quiet();
        let l = TcpListener::bind("127.0.0.1:0").unwrap();
        let mut a = TcpStream::connect(l.local_addr().unwrap()).unwrap();
        let mut b = l.accept().unwrap().0;
        let mut w = Watch::default();
        w.tick(&hub);
        a.write_all(b"hello").unwrap();
        b.read_exact(&mut [0; 5]).unwrap();
        let v = w.tick(&hub);
        assert!(v["inside"].as_u64().unwrap() >= 2);
        assert!(v["hosts"].as_array().unwrap().iter().all(|h| h["ip"] != "127.0.0.1"));
        let port = l.local_addr().unwrap().port();
        let mine = v["ports"].as_array().unwrap().iter().find(|p| p["port"] == port && p["proto"] == "tcp").unwrap();
        assert_eq!(mine["reach"], "self");
        assert_eq!(mine["pid"], std::process::id());
    }
}
