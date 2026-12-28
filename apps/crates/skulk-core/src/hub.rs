//! What everything meets in. One Skulk runs for the whole session; the window
//! and every widget talk to it through a socket, in lines of JSON. It starts
//! with the first of them and goes when the last one has been gone a while.
use crate::{
    cities, geo::{Geo, Place}, history::History, names::Names, net::Watch, now, settings, tail::{self, Tail}, threats::Threats, trace,
    world::{self, Cable},
};
use serde_json::{Map, Value, json};
use std::{
    collections::{HashMap, HashSet, VecDeque},
    fs, io::{self, BufRead, BufReader, Write},
    net::{IpAddr, ToSocketAddrs},
    os::unix::net::{UnixListener, UnixStream},
    process::{Command, Stdio},
    sync::{Arc, Condvar, Mutex, atomic::{AtomicBool, AtomicU64, Ordering::Relaxed}, mpsc::{Receiver, SyncSender, sync_channel}},
    time::{Duration, Instant},
};

struct Client {
    tx: SyncSender<Arc<str>>,
    layers: HashSet<String>,
}
/// What deep capture counted since the last look.
#[derive(Default)]
pub struct Deep {
    pub udp: HashMap<(IpAddr, u16), (u64, u64)>,
    pub names: Vec<(IpAddr, String)>,
}
type Job = Box<dyn FnOnce(&Arc<Hub>) + Send>;
pub struct Hub {
    pub geo: Geo,
    pub names: Names,
    pub threats: Threats,
    pub tail: Mutex<Tail>,
    pub history: Mutex<History>,
    pub cables: Mutex<Vec<Cable>>,
    pub deep: Mutex<Option<Deep>>,
    settings: Mutex<Value>,
    clients: Mutex<HashMap<u64, Client>>,
    latest: Mutex<HashMap<String, Arc<str>>>,
    world: Mutex<(Map<String, Value>, bool)>,
    health: Mutex<Map<String, Value>>,
    events: Mutex<VecDeque<Value>>,
    done: Mutex<HashSet<String>>,
    unnamed: Mutex<Vec<IpAddr>>,
    temps: Mutex<HashMap<(i32, i32), (f64, Value)>>,
    bell: (Mutex<u64>, Condvar),
    count: AtomicU64,
    sniffing: AtomicBool,
    jobs: SyncSender<Job>,
    queue: Mutex<Option<Receiver<Job>>>,
    quiet: bool,
}
/// Everyone gets these; the rest only who asked for it.
const ALWAYS: [&str; 5] = ["net", "tail", "world", "event", "health"];

impl Hub {
    fn new(quiet: bool) -> Arc<Self> {
        let (jobs, queue) = sync_channel(400);
        Arc::new(Self {
            geo: Geo::default(), names: Names::default(), threats: Threats::default(), tail: Mutex::default(),
            history: Mutex::new(if quiet { History::default() } else { History::load() }),
            cables: Mutex::default(), deep: Mutex::default(), settings: Mutex::new(settings::load()), clients: Mutex::default(), latest: Mutex::default(),
            world: Mutex::default(), health: Mutex::default(), events: Mutex::default(), done: Mutex::default(), unnamed: Mutex::default(), temps: Mutex::default(),
            bell: Default::default(), count: AtomicU64::new(1), sniffing: AtomicBool::new(false), jobs, queue: Mutex::new(Some(queue)), quiet,
        })
    }
    /// For tests: touches no files.
    pub fn quiet() -> Arc<Self> {
        Self::new(true)
    }

    // --- telling --------------------------------------------------------------
    fn send(&self, topic: &str, line: &Arc<str>) {
        for c in self.clients.lock().unwrap().values().filter(|c| ALWAYS.contains(&topic) || c.layers.contains(topic)) {
            let _ = c.tx.try_send(line.clone()); // who does not listen misses it
        }
    }
    /// Newcomers hear it as well.
    pub fn publish(&self, topic: &str, v: &Value) {
        let line: Arc<str> = v.to_string().into();
        self.latest.lock().unwrap().insert(topic.to_owned(), line.clone());
        self.send(topic, &line);
    }
    /// Only for who is there now.
    pub fn stream(&self, topic: &str, v: &Value) {
        self.send(topic, &v.to_string().into());
    }
    pub fn world(&self, key: &str, v: Value) {
        let mut w = self.world.lock().unwrap();
        if w.0.get(key) != Some(&v) {
            w.0.insert(key.to_owned(), v);
            w.1 = true;
        }
    }
    /// How a feed does: no text means well.
    pub fn health(&self, feed: &str, trouble: &str) {
        let mut h = self.health.lock().unwrap();
        if h.get(feed).and_then(Value::as_str) != Some(trouble) {
            h.insert(feed.to_owned(), json!(trouble));
            self.publish("health", &json!({"on": "health", "feeds": &*h}));
        }
    }
    pub fn event(&self, kind: &str, level: u8, text: &str, at: Option<(f64, f64)>) {
        let v = json!({"on": "event", "t": now(), "kind": kind, "level": level, "text": text, "lat": at.map(|a| a.0), "lon": at.map(|a| a.1)});
        {
            let mut e = self.events.lock().unwrap();
            e.push_back(v.clone());
            if e.len() > 120 {
                e.pop_front();
            }
        }
        self.stream("event", &v);
        if level >= 3 && !self.quiet && self.setting("notify") == true {
            let text = text.to_owned();
            std::thread::spawn(move || Command::new("notify-send").args(["-a", "Skulk", "-u", "critical", "Skulk", &text]).stdout(Stdio::null()).stderr(Stdio::null()).status());
        }
    }
    pub fn once(&self, key: &str, f: impl FnOnce()) {
        if self.done.lock().unwrap().insert(key.to_owned()) {
            f();
        }
    }

    // --- waiting ----------------------------------------------------------------
    fn ring(&self) {
        *self.bell.0.lock().unwrap() += 1;
        self.bell.1.notify_all();
    }
    pub fn nap(&self, time: Duration) {
        std::thread::sleep(time);
    }
    pub fn wanted(&self, topic: &str) -> bool {
        self.clients.lock().unwrap().values().any(|c| c.layers.contains(topic))
    }
    pub fn until_wanted(&self, topic: &str) {
        let mut seen = self.bell.0.lock().unwrap();
        while !self.wanted(topic) {
            seen = self.bell.1.wait(seen).unwrap();
        }
    }

    // --- knowing ----------------------------------------------------------------
    pub fn setting(&self, key: &str) -> Value {
        self.settings.lock().unwrap()[key].clone()
    }
    pub fn keeps_history(&self) -> bool {
        self.setting("history") == true
    }
    pub fn home_is_set(&self) -> bool {
        settings::spot(&self.setting("home")).is_some()
    }
    /// Where this computer is: as set, else as its public address says, else
    /// at the relay Tailscale finds nearest.
    pub fn home(&self) -> Option<Place> {
        let set = self.setting("home");
        if let Some((lat, lon)) = settings::spot(&set) {
            return Some(Place { lat, lon, city: set["name"].as_str().unwrap_or("Home").to_owned(), ..Place::default() });
        }
        self.tail.lock().unwrap().own.iter().find_map(|ip| self.geo.place(*ip))
    }
    pub fn unnamed(&self, ips: Vec<IpAddr>) {
        *self.unnamed.lock().unwrap() = ips;
    }

    // --- answering ----------------------------------------------------------------
    fn later(self: &Arc<Self>, job: impl FnOnce(&Arc<Hub>) + Send + 'static) -> bool {
        self.jobs.try_send(Box::new(job)).is_ok()
    }
    fn ask(self: &Arc<Self>, me: u64, tx: &SyncSender<Arc<str>>, q: &Value) {
        let id = q["id"].clone();
        let reply = {
            let (tx, id) = (tx.clone(), id);
            move |mut v: Value| {
                (v["on"], v["id"]) = (json!("reply"), id.clone());
                let _ = tx.try_send(v.to_string().into());
            }
        };
        let at = settings::spot(q);
        let text = |k: &str| q[k].as_str().unwrap_or_default().to_owned();
        match q["ask"].as_str().unwrap_or_default() {
            "layers" => {
                let new: HashSet<String> = q["set"].as_array().into_iter().flatten().filter_map(Value::as_str).map(str::to_owned).collect();
                let old = self.clients.lock().unwrap().get_mut(&me).map(|c| std::mem::replace(&mut c.layers, new.clone())).unwrap_or_default();
                for l in new.difference(&old) {
                    if let Some(line) = self.latest.lock().unwrap().get(l) {
                        let _ = tx.try_send(line.clone());
                    }
                }
                self.ring();
            }
            "cities" => {
                let Some((lat, lon)) = at else { return };
                let list = cities::around(lat, lon, q["r"].as_f64().unwrap_or(60.), q["n"].as_u64().unwrap_or(30).min(60) as usize);
                let tell = move |hub: &Hub| {
                    let temps = hub.temps.lock().unwrap();
                    json!({"list": list.iter().map(|c| json!({"name": c.name, "cc": c.cc, "lat": c.lat, "lon": c.lon, "people": c.people, "capital": c.capital,
                        "air": temps.get(&square(c.lat, c.lon)).map(|t| &t.1)})).collect::<Vec<_>>(),
                        "missing": list.iter().filter(|c| temps.get(&square(c.lat, c.lon)).is_none_or(|t| now() - t.0 > 3000.)).map(|c| [c.lat, c.lon]).collect::<Vec<_>>()})
                };
                let first = tell(self);
                let missing: Vec<(f64, f64)> = first["missing"].as_array().into_iter().flatten().filter_map(|p| Some((p[0].as_f64()?, p[1].as_f64()?))).collect();
                reply(first);
                if q["air"] == true && !missing.is_empty() {
                    self.later(move |hub| if hub.air(&missing).is_ok() { reply(tell(hub)) });
                }
            }
            "tile" => {
                let (style, z, x, y) = (text("style"), q["z"].as_u64().unwrap_or(99) as u32, q["x"].as_u64().unwrap_or(0) as u32, q["y"].as_u64().unwrap_or(0) as u32);
                self.later(move |_| reply(match tile(&style, z, x, y) { Ok((p, names)) => json!({"file": p, "names": names}), Err(e) => json!({"error": e}) }));
            }
            "here" => { self.later(move |hub| if let Some(p) = at { reply(hub.here(p)) }); }
            "find" => { let t = text("text"); self.later(move |hub| reply(json!({"list": hub.find(&t)}))); }
            "trace" => { let t = text("ip"); self.later(move |hub| reply(hub.way(&t))); }
            "ping" => { let t = text("ip"); self.later(move |_| reply(match tail::ping(&t) { Ok((ms, way)) => json!({"ms": ms, "way": way}), Err(e) => json!({"error": e}) })); }
            "relays" => {
                self.later(move |hub| {
                    let times = tail::race();
                    let t = hub.tail.lock().unwrap();
                    let mut list: Vec<Value> = t.relays.iter().map(|r| json!({"name": r.name, "code": r.code, "lat": r.lat, "lon": r.lon, "ms": times.get(&r.id)})).collect();
                    list.sort_by(|a, b| a["ms"].as_f64().unwrap_or(1e9).total_cmp(&b["ms"].as_f64().unwrap_or(1e9)));
                    reply(json!({"list": list}));
                });
            }
            "timeline" => reply(json!({"list": self.history.lock().unwrap().timeline()})),
            "rewind" => reply(self.history.lock().unwrap().at(q["t"].as_f64().unwrap_or(0.))),
            "history" => {
                let h = self.history.lock().unwrap();
                reply(json!({"list": h.list(&text("text"), q["remote"] == true, 400), "countries": h.countries()}));
            }
            "forget" => { self.history.lock().unwrap().forget(); reply(json!({"ok": true})); }
            "known" => { self.later(move |hub| reply(json!({"list": hub.known_hosts()}))); }
            "events" => reply(json!({"list": &*self.events.lock().unwrap()})),
            "settings" => reply(json!({"all": &*self.settings.lock().unwrap(), "always": always_on()})),
            "set" => {
                let mut s = self.settings.lock().unwrap();
                let good = settings::set(&mut s, &text("key"), q["value"].clone());
                let error = if good { settings::save(&s).err() } else { Some("that value makes no sense".into()) };
                reply(json!({"all": &*s, "error": error}));
            }
            "capture" => { let on = q["value"] == true; self.later(move |hub| { let r = hub.capture(on); reply(json!({"on": r.is_ok() && on, "error": r.err()})) }); }
            "always" => { let on = q["value"] == true; self.later(move |_| { let error = keep_running(on).err(); reply(json!({"always": always_on(), "error": error})) }); }
            _ => reply(json!({"error": "unknown question"})),
        }
    }

    /// The air at some places, forty at a time, kept for most of an hour.
    fn air(&self, at: &[(f64, f64)]) -> Result<(), String> {
        for some in at.chunks(40) {
            let join = |f: fn(&(f64, f64)) -> f64| some.iter().map(|p| format!("{:.1}", f(p))).collect::<Vec<_>>().join(",");
            let v = crate::fetch_json(&format!("https://api.open-meteo.com/v1/forecast?latitude={}&longitude={}&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m,wind_direction_10m,is_day&timezone=auto", join(|p| p.0), join(|p| p.1)), 2 << 20)?;
            let one = [v.clone()];
            let list = v.as_array().map_or(&one[..], |l| l);
            let mut temps = self.temps.lock().unwrap();
            for (p, v) in some.iter().zip(list) {
                let c = &v["current"];
                if c["temperature_2m"].is_number() {
                    temps.insert(square(p.0, p.1), (now(), json!({"c": c["temperature_2m"], "wet": c["relative_humidity_2m"], "code": c["weather_code"], "wind": c["wind_speed_10m"], "from": c["wind_direction_10m"], "day": c["is_day"] == 1, "shift": v["utc_offset_seconds"]})));
                }
            }
            if temps.len() > 5000 {
                temps.retain(|_, t| now() - t.0 < 3600.);
            }
        }
        Ok(())
    }
    fn here(&self, at: (f64, f64)) -> Value {
        let old = |h: &Hub| h.temps.lock().unwrap().get(&square(at.0, at.1)).filter(|t| now() - t.0 < 3000.).map(|t| t.1.clone());
        let air = old(self).or_else(|| { self.air(&[at]).ok()?; old(self) });
        let city = cities::nearest(at.0, at.1);
        let cables = self.cables.lock().unwrap();
        let cable = world::cable_near(&cables, at).filter(|c| c.1 < 150.);
        json!({"lat": at.0, "lon": at.1, "air": air, "city": city.map(|c| &c.0.name), "cc": city.map(|c| &c.0.cc), "country": city.and_then(|c| cities::country(&c.0.cc)).map(|c| &c.name),
            "people": city.map(|c| c.0.people), "km": city.map(|c| c.1.round()), "cable": cable.map(|c| c.0), "cableKm": cable.map(|c| c.1.round()),
            "far": self.home().map(|h| crate::distance((h.lat, h.lon), at).round())})
    }
    /// Cities by name; and an address or a host, wherever it is.
    fn find(&self, text: &str) -> Vec<Value> {
        let text = text.trim();
        let mut out = Vec::new();
        let host = text.trim_start_matches("https://").trim_start_matches("http://").split(['/', '?']).next().unwrap_or_default();
        if host.contains(['.', ':']) && !host.contains(' ') {
            let ip = host.parse::<IpAddr>().ok().or_else(|| (host, 443).to_socket_addrs().ok()?.map(|a| a.ip()).min_by_key(IpAddr::is_ipv6));
            if let Some(ip) = ip && let Some(p) = self.geo.place(ip) {
                out.push(json!({"kind": "address", "name": host, "ip": ip, "lat": p.lat, "lon": p.lon, "city": p.city, "cc": p.cc, "org": self.geo.org(ip).map(|o| o.1)}));
            }
        }
        out.extend(cities::find(text, 8).into_iter().map(|c| json!({"kind": "city", "name": c.name, "cc": c.cc, "lat": c.lat, "lon": c.lon, "people": c.people})));
        out
    }
    fn way(&self, to: &str) -> Value {
        let Ok(ip) = to.parse::<IpAddr>() else { return json!({"error": "not an address"}) };
        let hops = match trace::trace(ip) {
            Ok(h) => h,
            Err(e) => return json!({"error": format!("cannot trace: {e}")}),
        };
        let ips: Vec<IpAddr> = hops.iter().filter_map(|h| h.ip).filter(|i| !crate::geo::is_private(*i)).collect();
        if self.setting("reverse") == true {
            std::thread::scope(|s| for ip in &ips { s.spawn(|| self.names.look_up(&[*ip])); });
        }
        let home = self.home().map(|h| (h.lat, h.lon));
        let (mut last, mut list) = (home, Vec::new());
        let cables = self.cables.lock().unwrap();
        for h in &hops {
            let place = h.ip.and_then(|i| self.geo.place(i));
            let at = place.as_ref().map(|p| (p.lat, p.lon));
            // A router that answers sooner than light could is not where the database has it.
            let lie = at.zip(home).is_some_and(|(a, b)| crate::distance(a, b) > crate::reach(h.ms) + 300.);
            let by = match (last, at) { (Some(a), Some(b)) if !lie => world::cables_between(&cables, a, b), _ => vec![] };
            if !lie {
                last = at.or(last);
            }
            list.push(json!({"n": h.ttl, "ip": h.ip, "ms": (h.ms * 10.).round() / 10., "name": h.ip.and_then(|i| self.names.get(i)).map(|n| n.0), "private": h.ip.is_some_and(crate::geo::is_private),
                "org": h.ip.and_then(|i| self.geo.org(i)).map(|o| o.1), "city": place.as_ref().map(|p| &p.city), "cc": place.as_ref().map(|p| &p.cc),
                "lat": place.as_ref().map(|p| p.lat), "lon": place.as_ref().map(|p| p.lon), "lie": lie, "cables": by}));
        }
        // Some providers let no answer through: then nothing is known past their door.
        let hidden = !hops.is_empty() && ips.is_empty() && !crate::geo::is_private(ip);
        json!({"to": ip, "hops": list, "hidden": hidden, "arrived": hops.last().is_some_and(|h| h.ip == Some(ip))})
    }
    /// The computers in the SSH settings. Only names and addresses are read.
    fn known_hosts(&self) -> Vec<Value> {
        let text = std::env::var_os("HOME").and_then(|h| fs::read_to_string(std::path::Path::new(&h).join(".ssh/config")).ok()).unwrap_or_default();
        let tail = self.tail.lock().unwrap().by_ip.clone();
        std::thread::scope(|s| {
            let jobs: Vec<_> = ssh_hosts(&text).into_iter().map(|(name, host)| {
                let tail = &tail;
                s.spawn(move || {
                    let ip = host.parse::<IpAddr>().ok().or_else(|| (&host[..], 22).to_socket_addrs().ok()?.map(|a| a.ip()).min_by_key(IpAddr::is_ipv6));
                    let p = ip.and_then(|i| self.geo.place(i)).filter(|_| ip.is_some_and(|i| !crate::geo::is_private(i)));
                    json!({"name": name, "host": host, "ip": ip, "peer": ip.and_then(|i| tail.get(&i)), "near": ip.is_some_and(|i| crate::geo::is_private(i) && !crate::geo::is_tailnet(i)),
                        "lat": p.as_ref().map(|p| p.lat), "lon": p.as_ref().map(|p| p.lon), "city": p.as_ref().map(|p| &p.city), "cc": p.as_ref().map(|p| &p.cc)})
                })
            }).collect();
            jobs.into_iter().filter_map(|j| j.join().ok()).collect()
        })
    }

    // --- deep capture -------------------------------------------------------------
    /// Gives the small helper the one right it needs, asked for by polkit, or
    /// takes it away again.
    fn capture(self: &Arc<Self>, on: bool) -> Result<(), String> {
        let helper = helper().ok_or("skulk-sniff is not installed")?;
        let mut c = Command::new("pkexec");
        c.arg("setcap").args(if on { vec!["cap_net_raw=ep"] } else { vec!["-r"] }).arg(&helper);
        let out = c.output().map_err(|e| e.to_string())?;
        if !out.status.success() {
            return Err(String::from_utf8_lossy(&out.stderr).lines().last().unwrap_or("not allowed").to_owned());
        }
        if on { self.sniff() } else { *self.deep.lock().unwrap() = None; Ok(()) }
    }
    fn sniff(self: &Arc<Self>) -> Result<(), String> {
        let helper = helper().ok_or("skulk-sniff is not installed")?;
        if self.sniffing.swap(true, Relaxed) {
            return Ok(());
        }
        let child = Command::new(helper).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn();
        let mut child = child.inspect_err(|_| self.sniffing.store(false, Relaxed)).map_err(|e| e.to_string())?;
        let mut lines = BufReader::new(child.stdout.take().ok_or("no output")?).lines();
        // Its first line says whether it may listen at all.
        if lines.next().and_then(Result::ok).as_deref() != Some("{\"ready\":true}") {
            let _ = child.wait();
            self.sniffing.store(false, Relaxed);
            return Err("not allowed to listen".into());
        }
        let hub = self.clone();
        std::thread::spawn(move || {
            for line in lines.map_while(Result::ok) {
                let v: Value = serde_json::from_str(&line).unwrap_or_default();
                let mut deep = hub.deep.lock().unwrap();
                let d = deep.get_or_insert_with(Deep::default);
                for u in v["udp"].as_array().into_iter().flatten() {
                    if let (Some(ip), Some(port)) = (u[0].as_str().and_then(|s| s.parse().ok()), u[1].as_u64()) {
                        let e = d.udp.entry((ip, port as u16)).or_default();
                        *e = (e.0 + u[2].as_u64().unwrap_or(0), e.1 + u[3].as_u64().unwrap_or(0));
                    }
                }
                d.names.extend(v["names"].as_array().into_iter().flatten().filter_map(|n| Some((n[0].as_str()?.parse().ok()?, n[1].as_str()?.to_owned()))));
            }
            let _ = child.kill();
            let _ = child.wait();
            hub.sniffing.store(false, Relaxed);
        });
        Ok(())
    }
}

fn helper() -> Option<std::path::PathBuf> {
    std::env::current_exe().ok()?.parent().map(|d| d.join("skulk-sniff")).filter(|p| p.is_file())
}
fn square(lat: f64, lon: f64) -> (i32, i32) {
    ((lat * 10.).round() as i32, (lon * 10.).round() as i32)
}
fn ssh_hosts(text: &str) -> Vec<(String, String)> {
    let (mut out, mut names): (Vec<(String, String)>, Vec<String>) = (vec![], vec![]);
    for line in text.lines().map(str::trim).filter(|l| !l.starts_with('#')) {
        let Some((key, value)) = line.split_once(|c: char| c.is_whitespace() || c == '=') else { continue };
        let value = value.trim_matches(|c: char| c.is_whitespace() || c == '=' || c == '"');
        match key.to_lowercase().as_str() {
            "host" => {
                names = value.split_whitespace().filter(|n| !n.contains(['*', '?', '!'])).map(str::to_owned).collect();
                out.extend(names.first().map(|n| (n.clone(), n.clone())));
            }
            "match" => names.clear(),
            "hostname" if !names.is_empty() => if let Some(l) = out.last_mut() { l.1 = value.replace("%h", &l.0) },
            _ => {}
        }
    }
    out
}

/// A piece of the map, kept on disk.
fn tile(style: &str, z: u32, x: u32, y: u32) -> Result<(String, Value), String> {
    if style == "light" {
        return crate::chart::piece(z, x, y).map(|(p, names)| (p.to_string_lossy().into_owned(), names));
    }
    if z > 9 || x >= 1 << z || y >= 1 << z {
        return Err("no such piece".into());
    }
    let (name, url, days) = match style {
        "earth" => {
            // NASA needs a day or two until the whole earth has been put together.
            let day = date(now() - 2.2 * 86400.);
            (format!("earth-{day}"), format!("https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_NOAA20_CorrectedReflectance_TrueColor/default/{day}/GoogleMapsCompatible_Level9/{z}/{y}/{x}.jpg"), 30)
        }
        _ => return Err("no such map".into()),
    };
    let path = crate::cache_dir().join("tiles").join(name).join(format!("{z}-{x}-{y}"));
    let fresh = fs::metadata(&path).and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).is_some_and(|a| a.as_secs() < days * 86400);
    if !fresh {
        let data = crate::fetch(&url, 4 << 20, 20)?;
        image::guess_format(&data).map_err(|e| e.to_string())?;
        crate::write(&path, &data).map_err(|e| e.to_string())?;
    }
    Ok((path.to_string_lossy().into_owned(), json!([])))
}
fn date(t: f64) -> String {
    // SAFETY: plain C calls on a local struct.
    let tm = unsafe {
        let (t, mut tm) = (t as libc::time_t, std::mem::zeroed::<libc::tm>());
        libc::gmtime_r(&raw const t, &raw mut tm);
        tm
    };
    format!("{}-{:02}-{:02}", tm.tm_year + 1900, tm.tm_mon + 1, tm.tm_mday)
}
/// Keeps the map's pieces below 300 MB, the oldest go first.
fn tidy() {
    let mut all: Vec<_> = fs::read_dir(crate::cache_dir().join("tiles")).into_iter().flatten().flatten()
        .flat_map(|d| fs::read_dir(d.path()).into_iter().flatten().flatten())
        .filter_map(|f| f.metadata().ok().and_then(|m| Some((m.modified().ok()?, m.len(), f.path())))).collect();
    all.sort_by_key(|f| std::cmp::Reverse(f.0));
    let mut sum = 0;
    for (_, size, path) in all {
        sum += size;
        if sum > 300 << 20 {
            let _ = fs::remove_file(path);
        }
    }
}

const UNIT: &str = "skulkd.service";
fn systemctl(args: &[&str]) -> bool {
    Command::new("systemctl").arg("--user").args(args).stdout(Stdio::null()).stderr(Stdio::null()).status().is_ok_and(|s| s.success())
}
pub fn always_on() -> bool {
    systemctl(&["is-enabled", "--quiet", UNIT])
}
/// Watching in the background, so that the history has no holes. Whatever
/// runs now goes on until then: the unit waits for the socket to be free.
fn keep_running(on: bool) -> Result<(), String> {
    systemctl(&[if on { "enable" } else { "disable" }, UNIT]).then_some(()).ok_or_else(|| "skulkd.service is not installed".into())
}

// --- the socket --------------------------------------------------------------
/// Runs until nobody has been connected for `idle` seconds; 0 is for ever.
pub fn serve(idle: u64) -> io::Result<()> {
    let path = crate::socket();
    if let Some(d) = path.parent() {
        fs::create_dir_all(d)?;
    }
    // The lock decides who is the one; a leftover socket decides nothing.
    let lock = fs::File::create(path.with_extension("lock"))?;
    if lock.try_lock().is_err() {
        return Err(io::Error::new(io::ErrorKind::AddrInUse, "Skulk is already running"));
    }
    let _ = fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    fs::set_permissions(&path, std::os::unix::fs::PermissionsExt::from_mode(0o600))?;
    let hub = Hub::new(false);
    let queue = Arc::new(Mutex::new(hub.queue.lock().unwrap().take().expect("one queue")));
    for _ in 0..8 {
        let (hub, queue) = (hub.clone(), queue.clone());
        std::thread::spawn(move || {
            loop {
                let job = queue.lock().unwrap().recv();
                let Ok(job) = job else { break };
                let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| job(&hub)));
            }
        });
    }
    background(&hub);
    world::start(&hub);
    {
        let hub = hub.clone();
        std::thread::spawn(move || {
            for s in listener.incoming().flatten() {
                let hub = hub.clone();
                std::thread::spawn(move || { let _ = client(&hub, s); });
            }
        });
    }
    let (mut watch, mut lonely) = (Watch::default(), Instant::now());
    let mut next = Instant::now();
    loop {
        let someone = !hub.clients.lock().unwrap().is_empty();
        if someone {
            lonely = Instant::now();
        } else if idle > 0 && lonely.elapsed().as_secs() >= idle {
            break;
        }
        let v = watch.tick(&hub);
        hub.publish("net", &v);
        {
            let mut w = hub.world.lock().unwrap();
            if std::mem::take(&mut w.1) {
                let mut all = w.0.clone();
                all.insert("on".into(), json!("world"));
                hub.publish("world", &Value::Object(all));
            }
        }
        // With nobody looking, once in five seconds is enough for the history.
        next = (next + Duration::from_secs(if someone { 1 } else { 5 })).max(Instant::now());
        while Instant::now() < next {
            std::thread::sleep((next - Instant::now()).min(Duration::from_millis(500)));
            if !someone && !hub.clients.lock().unwrap().is_empty() {
                next = Instant::now();
            }
        }
    }
    hub.history.lock().unwrap().save();
    let _ = fs::remove_file(path);
    Ok(())
}
fn background(hub: &Arc<Hub>) {
    let run = |name: &'static str, every: u64, f: fn(&Arc<Hub>)| {
        let hub = hub.clone();
        std::thread::Builder::new().name(name.into()).spawn(move || loop { f(&hub); hub.nap(Duration::from_secs(every)); }).expect("a thread");
    };
    run("geo", 86400, |h| if let Err(e) = h.geo.update(|s| h.health("map", s)) { h.health("map", &e) });
    run("lists", 6 * 3600, |h| h.threats.update());
    run("relays", 180, |h| {
        let mut t = Tail::default();
        t.learn(); // slow, so not under the lock
        h.tail.lock().unwrap().replace_known(t);
    });
    run("tailnet", 2, |h| {
        let v = h.tail.lock().unwrap().look(&h.geo).unwrap_or_else(|| json!({"on": "tail", "running": false, "peers": []}));
        h.publish("tail", &v);
    });
    run("names", 3, |h| {
        if h.setting("reverse") == true {
            let ips = std::mem::take(&mut *h.unnamed.lock().unwrap());
            h.names.look_up(&ips);
        }
    });
    run("history", 60, |h| h.history.lock().unwrap().save());
    run("tidy", 86400, |_| tidy());
    let _ = hub.sniff(); // if it was allowed before
}
fn client(hub: &Arc<Hub>, s: UnixStream) -> io::Result<()> {
    let me = hub.count.fetch_add(1, Relaxed);
    let (tx, rx) = sync_channel::<Arc<str>>(600);
    let mut out = s.try_clone()?;
    std::thread::spawn(move || {
        for line in rx {
            if out.write_all(line.as_bytes()).and_then(|()| out.write_all(b"\n")).is_err() {
                let _ = out.shutdown(std::net::Shutdown::Both);
                break;
            }
        }
    });
    for topic in ALWAYS {
        if let Some(l) = hub.latest.lock().unwrap().get(topic) {
            let _ = tx.try_send(l.clone());
        }
    }
    hub.clients.lock().unwrap().insert(me, Client { tx: tx.clone(), layers: HashSet::new() });
    for line in BufReader::new(s).lines() {
        let Ok(line) = line else { break };
        if let Ok(q) = serde_json::from_str::<Value>(&line) {
            hub.ask(me, &tx, &q);
        }
    }
    hub.clients.lock().unwrap().remove(&me);
    hub.ring();
    Ok(())
}

/// Connects to the running Skulk, or starts one.
pub fn connect() -> io::Result<UnixStream> {
    let path = crate::socket();
    if let Ok(s) = UnixStream::connect(&path) {
        return Ok(s);
    }
    let me = std::env::current_exe()?;
    let beside = me.with_file_name("skulkd");
    let mut c = Command::new(if beside.is_file() { beside } else { "skulkd".into() });
    c.args(["serve", "--idle", "20"]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    // Its own session, so that it does not go down with who happened to start it.
    // SAFETY: setsid is safe to call between fork and exec.
    unsafe { std::os::unix::process::CommandExt::pre_exec(&mut c, || { libc::setsid(); Ok(()) }) };
    let mut child = c.spawn()?;
    std::thread::spawn(move || child.wait());
    for _ in 0..100 {
        std::thread::sleep(Duration::from_millis(50));
        if let Ok(s) = UnixStream::connect(&path) {
            return Ok(s);
        }
    }
    Err(io::Error::other("Skulk's engine does not answer"))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn ssh_settings_give_names_and_addresses_only() {
        let l = ssh_hosts("# x\nHost den den2\n  HostName 100.1.2.3\n  IdentityFile ~/.ssh/secret\nHost *\n  User me\n  HostName no\nHost=plain.example\nHost v\n HostName %h.lan\n");
        assert_eq!(l, [("den".into(), "100.1.2.3".into()), ("plain.example".into(), "plain.example".into()), ("v".into(), "v.lan".into())]);
    }
    #[test]
    fn only_pieces_that_exist() {
        for (s, z, x, y) in [("light", 30, 0, 0), ("earth", 10, 0, 0), ("light", 2, 4, 0), ("../x", 1, 0, 0)] {
            assert!(tile(s, z, x, y).is_err());
        }
        assert_eq!(date(0.), "1970-01-01");
    }
    #[test]
    fn layers_decide_who_hears_what() {
        let hub = Hub::quiet();
        let (tx, rx) = sync_channel(9);
        hub.clients.lock().unwrap().insert(1, Client { tx: tx.clone(), layers: HashSet::new() });
        hub.publish("quakes", &json!({"on": "quakes"}));
        assert!(rx.try_recv().is_err() && !hub.wanted("quakes"));
        hub.ask(1, &tx, &json!({"ask": "layers", "set": ["quakes"]}));
        assert!(hub.wanted("quakes") && rx.try_recv().unwrap().contains("quakes"));
        hub.ask(1, &tx, &json!({"ask": "cities", "id": 7, "lat": 51.5, "lon": 0, "r": 4, "n": 5}));
        let v: Value = serde_json::from_str(&rx.try_recv().unwrap()).unwrap();
        assert!(v["id"] == 7 && v["list"][0]["name"] == "London");
    }
}
