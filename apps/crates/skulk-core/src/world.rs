//! How the world's network and its weather are doing right now, from public
//! feeds. Each one only runs while somebody looks at it. Nothing here is made
//! up or filled in: a feed that is silent shows as silent.
//!
//!   routes   RIPE RIS Live: routers telling each other about networks, as it happens
//!   pings    RIPE Atlas: measurements between real machines, as they come in
//!   flow     what internet exchanges carry, from the ones that publish it
//!   outages  IODA, Georgia Tech: countries that dropped off the net
//!   cables   TeleGeography's map of cables under the sea (CC BY-NC-SA)
//!   sky      clouds (EUMETSAT, by Matt Eason), rain (RainViewer), aurora (NOAA)
//!   quakes   USGS;  storms  NASA EONET;  station  the ISS (CelesTrak)
use crate::{cities, distance, fetch_json, hub::Hub, now};
use image::{ImageBuffer, Rgb, RgbImage};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, HashSet, VecDeque},
    fs,
    net::{IpAddr, TcpStream},
    sync::Arc,
    time::{Duration, Instant},
};
use tungstenite::{Message, WebSocket, stream::MaybeTlsStream};

/// name, seconds between two looks, what looks
type Look = fn(&Hub) -> Result<(), String>;
const FEEDS: [(&str, u64, Look); 7] =
    [("cables", 86400, cables), ("sky", 600, sky), ("quakes", 60, quakes), ("storms", 3600, storms), ("flow", 300, flow), ("outages", 600, outages), ("station", 60, station)];

pub fn start(hub: &Arc<Hub>) {
    for (name, every, look) in FEEDS {
        let hub = hub.clone();
        std::thread::spawn(move || {
            loop {
                hub.until_wanted(name);
                let ok = match look(&hub) {
                    Ok(()) => { hub.health(name, ""); true }
                    Err(e) => { hub.health(name, &e); false }
                };
                hub.nap(Duration::from_secs(if ok { every } else { every.min(120) }));
            }
        });
    }
    for (name, listen) in [("routes", routes as Look), ("pings", pings)] {
        let hub = hub.clone();
        std::thread::spawn(move || {
            loop {
                hub.until_wanted(name);
                if let Err(e) = listen(&hub) {
                    hub.health(name, &e);
                    hub.nap(Duration::from_secs(15));
                }
            }
        });
    }
}

// --- streams ---------------------------------------------------------------
type Ws = WebSocket<MaybeTlsStream<TcpStream>>;
fn connect(url: &str) -> Result<Ws, String> {
    let (mut ws, _) = tungstenite::connect(url).map_err(|e| e.to_string())?;
    let tcp = match ws.get_mut() {
        MaybeTlsStream::Plain(s) => s,
        MaybeTlsStream::Rustls(s) => &mut s.sock,
        _ => return Err("unknown kind of connection".into()),
    };
    tcp.set_read_timeout(Some(Duration::from_millis(400))).map_err(|e| e.to_string())?;
    Ok(ws)
}
/// The next text; None if there was none in time.
fn next(ws: &mut Ws) -> Result<Option<String>, String> {
    match ws.read() {
        Ok(Message::Text(t)) => Ok(Some(t.to_string())),
        Ok(Message::Close(_)) => Err("the other side hung up".into()),
        Ok(_) => Ok(None),
        Err(tungstenite::Error::Io(e)) if matches!(e.kind(), std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut) => Ok(None),
        Err(e) => Err(e.to_string()),
    }
}

const COLLECTORS: [(&str, f64, f64); 7] =
    [("rrc16", 25.76, -80.19), ("rrc22", 44.43, 26.10), ("rrc06", 35.69, 139.69), ("rrc19", -26.2, 28.05), ("rrc23", 1.35, 103.82), ("rrc14", 37.44, -122.14), ("rrc26", 25.2, 55.27)];

fn routes(hub: &Hub) -> Result<(), String> {
    let depth = hub.setting("routes");
    let mut ws = connect("wss://ris-live.ripe.net/v1/ws/?client=skulk")?;
    let mut ask = |host: Option<&str>| {
        let mut data = json!({"type": "UPDATE", "socketOptions": {"includeRaw": false}});
        if let Some(h) = host {
            data["host"] = json!(h);
        }
        ws.send(Message::text(json!({"type": "ris_subscribe", "data": data}).to_string())).map_err(|e| e.to_string())
    };
    let ears = match depth.as_str().unwrap_or("light") {
        "everything" => { ask(None)?; 0 }
        "wide" => { for c in COLLECTORS { ask(Some(c.0))? } COLLECTORS.len() }
        _ => { for c in &COLLECTORS[..2] { ask(Some(c.0))? } 2 }
    };
    let mut places: HashMap<IpAddr, Option<(f64, f64, String)>> = HashMap::new();
    let mut heard: VecDeque<(f64, u32, u32)> = VecDeque::new(); // when, announced, withdrawn
    let mut lands: HashMap<String, f64> = HashMap::new();
    let mut batch: HashMap<(i32, i32, bool), (f64, f64, u32)> = HashMap::new();
    let (mut sent, mut last, mut bytes) = (Instant::now(), Instant::now(), 0usize);
    let (mut new, mut gone) = (0, 0);
    while hub.wanted("routes") && hub.setting("routes") == depth {
        if let Some(text) = next(&mut ws)? {
            (last, bytes) = (Instant::now(), bytes + text.len());
            let v: Value = serde_json::from_str(&text).unwrap_or_default();
            if v["type"] == "ris_error" {
                return Err(v["data"]["message"].as_str().unwrap_or("RIPE refused").to_owned());
            }
            let list = |v: &Value| v.as_array().into_iter().flatten().filter_map(Value::as_str).map(str::to_owned).collect::<Vec<_>>();
            let announced = v["data"]["announcements"].as_array().into_iter().flatten().flat_map(|a| list(&a["prefixes"]));
            for (prefix, withdrawn) in announced.map(|p| (p, false)).collect::<Vec<_>>().into_iter().chain(list(&v["data"]["withdrawals"]).into_iter().map(|p| (p, true))) {
                *(if withdrawn { &mut gone } else { &mut new }) += 1;
                let Some(ip) = prefix.split('/').next().and_then(|p| p.parse::<IpAddr>().ok()) else { continue };
                if places.len() > 60_000 {
                    places.clear();
                }
                if let Some((lat, lon, cc)) = places.entry(ip).or_insert_with(|| hub.geo.place(ip).map(|p| (p.lat, p.lon, p.cc))) {
                    *lands.entry(cc.clone()).or_default() += 1.;
                    let e = batch.entry(((*lat * 4.) as i32, (*lon * 4.) as i32, withdrawn)).or_insert((*lat, *lon, 0));
                    e.2 += 1;
                }
            }
        } else if last.elapsed().as_secs() > 45 {
            return Err("no word from RIPE for a while".into());
        }
        if sent.elapsed().as_millis() < 500 {
            continue;
        }
        let dt = sent.elapsed().as_secs_f64();
        sent = Instant::now();
        let t = now();
        heard.push_back((t, new, gone));
        (new, gone) = (0, 0);
        while heard.front().is_some_and(|h| t - h.0 > 10.) {
            heard.pop_front();
        }
        lands.values_mut().for_each(|n| *n *= 0.985);
        lands.retain(|_, n| *n > 0.3);
        let mut top: Vec<_> = lands.iter().collect();
        top.sort_by(|a, b| b.1.total_cmp(a.1));
        let span = heard.front().map_or(1., |h| (t - h.0).max(0.5));
        let per = |f: fn(&(f64, u32, u32)) -> u32| f64::from(heard.iter().map(f).sum::<u32>()) / span;
        hub.health("routes", "");
        hub.world("routes", json!({"new": per(|h| h.1).round(), "gone": per(|h| h.2).round(), "ears": ears, "cost": (bytes as f64 / dt).round(),
            "lands": top.iter().take(6).map(|(cc, n)| json!([cc, n.round()])).collect::<Vec<_>>()}));
        bytes = 0;
        let mut sparks: Vec<_> = batch.drain().collect();
        sparks.sort_by_key(|s| std::cmp::Reverse(s.1.2));
        sparks.truncate(90);
        hub.stream("routes", &json!({"on": "sparks", "t": t, "list": sparks.iter().map(|((_, _, w), (lat, lon, n))| json!([lat, lon, u8::from(*w), n])).collect::<Vec<_>>()}));
    }
    let _ = ws.close(None);
    Ok(())
}

/// One anchor in each of ten countries, all over the world. Each is pinged by
/// about a thousand others every few minutes.
fn anchors() -> Result<Vec<(u64, String, f64, f64)>, String> {
    let path = crate::cache_dir().join("anchors-1.json");
    let fresh = fs::metadata(&path).and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).is_some_and(|a| a.as_secs() < 7 * 86400);
    if let Some(v) = fs::read(&path).ok().filter(|_| fresh).and_then(|b| serde_json::from_slice(&b).ok()) {
        return Ok(v);
    }
    const WANT: [&str; 10] = ["US", "BR", "ZA", "JP", "SG", "AU", "IN", "DE", "GB", "AE"];
    let mut found: HashMap<String, (u64, String, f64, f64)> = HashMap::new();
    for page in [1, 4, 8, 12, 16, 20, 24, 26] {
        let v = fetch_json(&format!("https://atlas.ripe.net/api/v2/anchor-measurements/?type=ping&is_mesh=true&include=target&page_size=500&page={page}"), 8 << 20)?;
        for m in v["results"].as_array().into_iter().flatten() {
            let (a, cc) = (&m["target"], m["target"]["country"].as_str().unwrap_or_default());
            let id = m["measurement"].as_str().and_then(|u| u.trim_end_matches('/').rsplit('/').next()?.parse().ok());
            let at = &a["geometry"]["coordinates"];
            if let (Some(id), Some(lon), Some(lat)) = (id, at[0].as_f64(), at[1].as_f64())
                && m["type"] == "ping" // whatever was asked for, all kinds come
                && WANT.contains(&cc) && a["is_disabled"] == false && m["is_active"] != false
            {
                found.entry(cc.to_owned()).or_insert_with(|| (id, a["city"].as_str().unwrap_or(cc).to_owned(), lat, lon));
            }
        }
        if found.len() == WANT.len() {
            break;
        }
    }
    let list: Vec<_> = found.into_values().collect();
    if list.is_empty() {
        return Err("RIPE Atlas named no anchors".into());
    }
    let _ = crate::write(&path, &serde_json::to_vec(&list).unwrap_or_default());
    Ok(list)
}
fn pings(hub: &Hub) -> Result<(), String> {
    let goals: HashMap<u64, (String, f64, f64)> = anchors()?.into_iter().map(|a| (a.0, (a.1, a.2, a.3))).collect();
    let mut ws = connect("wss://atlas-stream.ripe.net/stream/")?;
    for id in goals.keys() {
        ws.send(Message::text(json!(["atlas_subscribe", {"streamType": "result", "msm": id}]).to_string())).map_err(|e| e.to_string())?;
    }
    let mut times: VecDeque<(f64, f64, bool, u64)> = VecDeque::new(); // when, ms, lost, to whom
    let (mut batch, mut sent, mut last) = (Vec::new(), Instant::now(), Instant::now());
    while hub.wanted("pings") {
        if let Some(text) = next(&mut ws)? {
            last = Instant::now();
            let v: Value = serde_json::from_str(&text).unwrap_or_default();
            let (r, t) = (&v[1], now());
            if v[0] == "atlas_result" && r["type"] == "ping" && let Some((id, (city, lat, lon))) = r["msm_id"].as_u64().and_then(|i| goals.get_key_value(&i)) {
                let ms = r["min"].as_f64().filter(|m| *m > 0.);
                times.push_back((t, ms.unwrap_or(0.), ms.is_none(), *id));
                let from = r["from"].as_str().and_then(|s| s.parse().ok()).and_then(|ip| hub.geo.place(ip));
                if let (Some(p), Some(ms)) = (from, ms) && batch.len() < 40 {
                    // The database can be wrong about the sender. Light cannot.
                    if distance((p.lat, p.lon), (*lat, *lon)) <= crate::reach(ms) + 100. {
                        batch.push(json!([p.lat, p.lon, lat, lon, (ms * 10.).round() / 10., p.city, city]));
                    }
                }
            }
        } else if last.elapsed().as_secs() > 90 {
            return Err("no word from RIPE Atlas for a while".into());
        }
        if sent.elapsed().as_millis() < 700 {
            continue;
        }
        sent = Instant::now();
        let t = now();
        while times.front().is_some_and(|p| t - p.0 > 60.) {
            times.pop_front();
        }
        // An anchor that nobody reaches is switched off. That is no loss on the way.
        let alive: HashSet<u64> = times.iter().filter(|p| !p.2).map(|p| p.3).collect();
        let (all, lost) = times.iter().filter(|p| alive.contains(&p.3)).fold((0, 0), |n, p| (n.0 + 1, n.1 + i32::from(p.2)));
        let mut good: Vec<f64> = times.iter().filter(|p| !p.2).map(|p| p.1).collect();
        good.sort_by(f64::total_cmp);
        hub.health("pings", "");
        hub.world("pings", json!({"n": times.len(), "median": good.get(good.len() / 2), "slow": good.get(good.len() * 9 / 10),
            "lost": f64::from(lost) / f64::from(all.max(1)), "goals": alive.len()}));
        if !batch.is_empty() {
            hub.stream("pings", &json!({"on": "pings", "t": t, "list": std::mem::take(&mut batch)}));
        }
    }
    let _ = ws.close(None);
    Ok(())
}

// --- the net's own numbers ---------------------------------------------------
/// Exchanges that let anyone read what they carry (IXP Manager's "grapher").
const EXCHANGES: [(&str, &str, &str, &str); 7] = [
    ("LONAP", "London", "GB", "https://portal.lonap.net"),
    ("Frys-IX", "Amsterdam", "NL", "https://ixpmanager.frys-ix.net"),
    ("QIX", "Montréal", "CA", "https://portal.qix.ca"),
    ("INEX", "Dublin", "IE", "https://www.inex.ie/ixp"),
    ("DFW-IX", "Dallas", "US", "https://portal.dfw-ix.net"),
    ("GR-IX", "Athens", "GR", "https://portal.gr-ix.gr"),
    ("BelgiumIX", "Brussels", "BE", "https://portal.belgiumix.net"),
];
fn flow(hub: &Hub) -> Result<(), String> {
    let list: Vec<Value> = std::thread::scope(|s| {
        let all = EXCHANGES.map(|(name, city, cc, url)| {
            s.spawn(move || {
                let v = fetch_json(&format!("{url}/grapher/ixp?id=1&type=json&category=bits&period=day"), 1 << 20).ok()?;
                let n = &v["statistics"];
                let at = cities::named(city, cc)?;
                let bits = n["curin"].as_f64().filter(|b| *b > 0.)?;
                Some(json!({"name": name, "city": city, "lat": at.lat, "lon": at.lon, "bits": bits, "most": n["maxin"], "usual": n["averagein"]}))
            })
        });
        all.into_iter().filter_map(|t| t.join().ok().flatten()).collect()
    });
    if list.is_empty() {
        return Err("no exchange answered".into());
    }
    let sum: f64 = list.iter().filter_map(|x| x["bits"].as_f64()).sum();
    hub.world("flow", json!({"bits": sum, "n": list.len()}));
    hub.publish("flow", &json!({"on": "flow", "list": list}));
    Ok(())
}

/// Countries with an outage now. IODA sometimes reports dozens that all began
/// in the same moment: that is its own instrument failing, not theirs.
pub fn real_outages(all: &[Value], t: f64) -> Vec<(String, String, f64, f64, String)> {
    let moment = |start: f64| (start / 600.) as i64;
    let mut same: HashMap<i64, HashSet<&str>> = HashMap::new();
    for e in all {
        same.entry(moment(e["start"].as_f64().unwrap_or(0.))).or_default().insert(e["location"].as_str().unwrap_or_default());
    }
    let mut out: HashMap<String, (String, f64, f64, String)> = HashMap::new();
    for e in all {
        let (Some(cc), Some(start), Some(long)) = (e["location"].as_str().and_then(|l| l.strip_prefix("country/")), e["start"].as_f64(), e["duration"].as_f64()) else { continue };
        // A quiet network telescope alone (merit-nt) proves little: big countries
        // that are perfectly fine show up there. Lost routes and pings do.
        if !matches!(e["datasource"].as_str(), Some("bgp" | "ping-slash24")) {
            continue;
        }
        // Still going on, or over for less than half an hour; and not for weeks:
        // then the "usual" it is compared with is no longer usual.
        if start + long < t - 1800. || t - start > 4. * 86400. || same[&moment(start)].len() >= 5 {
            continue;
        }
        let score = e["score"].as_f64().unwrap_or(0.);
        let seen = out.entry(cc.to_owned()).or_insert((e["location_name"].as_str().unwrap_or(cc).to_owned(), start, 0., e["datasource"].as_str().unwrap_or_default().to_owned()));
        seen.1 = seen.1.min(start);
        seen.2 = seen.2.max(score);
    }
    let mut out: Vec<_> = out.into_iter().map(|(cc, (n, s, score, by))| (cc, n, s, score, by)).collect();
    out.sort_by(|a, b| b.3.total_cmp(&a.3));
    out
}
fn outages(hub: &Hub) -> Result<(), String> {
    let t = now();
    let v = fetch_json(&format!("https://api.ioda.inetintel.cc.gatech.edu/v2/outages/events?from={}&until={}&limit=1000&entityType=country", t as i64 - 86400, t as i64), 8 << 20)?;
    let list: Vec<Value> = real_outages(v["data"].as_array().ok_or("IODA sent nothing")?, t).into_iter().map(|(cc, name, since, score, by)| {
        let at = cities::country(&cc);
        hub.once(&format!("outage {cc} {since}"), || hub.event("outage", 2, &format!("IODA sees an outage in {name} ({})", if by == "bgp" { "routes are gone" } else { "machines stopped answering" }), at.map(|c| (c.lat, c.lon))));
        json!({"cc": cc, "name": name, "since": since, "score": score, "by": by, "lat": at.map(|c| c.lat), "lon": at.map(|c| c.lon)})
    }).collect();
    hub.world("outages", json!(list.len()));
    hub.publish("outages", &json!({"on": "outages", "list": list}));
    Ok(())
}

// --- cables ------------------------------------------------------------------
pub struct Cable {
    pub name: String,
    pub parts: Vec<Vec<(f64, f64)>>, // latitude, longitude
}
fn cables(hub: &Hub) -> Result<(), String> {
    let raw = crate::cached("cables.json", "https://www.submarinecablemap.com/api/v3/cable/cable-geo.json", 24. * 14., 32 << 20)?;
    let v: Value = serde_json::from_slice(&raw).map_err(|e| e.to_string())?;
    let mut all: HashMap<String, Cable> = HashMap::new();
    for f in v["features"].as_array().into_iter().flatten() {
        let name = f["properties"]["name"].as_str().unwrap_or("?").to_owned();
        let parts = f["geometry"]["coordinates"].as_array().into_iter().flatten().map(|l| {
            l.as_array().into_iter().flatten().filter_map(|p| Some((p[1].as_f64()?, p[0].as_f64()?))).collect()
        });
        all.entry(name.clone()).or_insert_with(|| Cable { name, parts: vec![] }).parts.extend(parts);
    }
    if all.is_empty() {
        return Err("the cable map was empty".into());
    }
    let list: Vec<Cable> = all.into_values().collect();
    let mut lines: Vec<Vec<(f64, f64)>> = Vec::new();
    for l in list.iter().flat_map(|c| &c.parts) {
        let mut out: Vec<(f64, f64)> = Vec::new();
        for p in l {
            if let Some(q) = out.last().copied() {
                // Short enough steps to lie on the ball.
                let n = ((p.0 - q.0).hypot(p.1 - q.1) / 3.).ceil().clamp(1., 60.) as i32;
                out.extend((1..n).map(|i| { let k = f64::from(i) / f64::from(n); (q.0 + (p.0 - q.0) * k, q.1 + (p.1 - q.1) * k) }));
            }
            out.push(*p);
        }
        if let [a, b] = out[..] {
            out.insert(1, ((a.0 + b.0) / 2., (a.1 + b.1) / 2.)); // line.vert needs a point that is no end
        }
        lines.push(out);
    }
    let (picture, points) = pack(&lines);
    let path = crate::cache_dir().join("cables.png");
    picture.save(&path).map_err(|e| e.to_string())?;
    let n = list.len();
    *hub.cables.lock().unwrap() = list;
    hub.world("cables", json!(n));
    hub.publish("cables", &json!({"on": "cables", "file": path, "points": points, "count": n}));
    Ok(())
}
/// The same format as lines.png of the map: see data/make.py.
fn pack(lines: &[Vec<(f64, f64)>]) -> (RgbImage, usize) {
    const ACROSS: usize = 4096;
    let total: usize = lines.iter().map(Vec::len).sum();
    let mut out: RgbImage = ImageBuffer::new(ACROSS as u32, (total.div_ceil(ACROSS).max(1) * 3) as u32);
    let mut i = 0;
    for l in lines {
        for (k, (lat, lon)) in l.iter().enumerate() {
            let (x, y) = ((i % ACROSS) as u32, (i / ACROSS * 3) as u32);
            for (r, v) in [(lon + 180.) / 360., (lat + 90.) / 180.].into_iter().enumerate() {
                let n = (v.clamp(0., 1.) * f64::from(0xffffff)).round() as u32;
                out.put_pixel(x, y + r as u32, Rgb([(n >> 16) as u8, (n >> 8) as u8, n as u8]));
            }
            out.put_pixel(x, y + 2, Rgb([if k == 0 || k + 1 == l.len() { 255 } else { 0 }, 3, 0]));
            i += 1;
        }
    }
    (out, total)
}
/// The cable that passes closest, and how far away it is.
pub fn cable_near(all: &[Cable], at: (f64, f64)) -> Option<(&str, f64)> {
    let far = |c: &Cable| c.parts.iter().flat_map(|l| l.windows(2)).map(|w| {
        // Near enough flat for a part of a cable.
        let k = at.0.to_radians().cos();
        let (ax, ay, bx, by) = ((w[0].1 - at.1) * k, w[0].0 - at.0, (w[1].1 - at.1) * k, w[1].0 - at.0);
        let (dx, dy) = (bx - ax, by - ay);
        let f = if dx == 0. && dy == 0. { 0. } else { (-(ax * dx + ay * dy) / (dx * dx + dy * dy)).clamp(0., 1.) };
        (ax + f * dx).hypot(ay + f * dy) * 111.2
    }).fold(f64::MAX, f64::min);
    all.iter().map(|c| (&c.name[..], far(c))).min_by(|a, b| a.1.total_cmp(&b.1))
}
/// Cables that land near both ends: the ones a packet may have taken.
pub fn cables_between(all: &[Cable], a: (f64, f64), b: (f64, f64)) -> Vec<String> {
    if distance(a, b) < 1000. {
        return vec![];
    }
    let mut out: Vec<(f64, &str)> = all.iter().filter_map(|c| {
        let ends = || c.parts.iter().flat_map(|l| [l.first(), l.last()]).flatten();
        let near = |p| ends().map(|e| distance(*e, p)).fold(f64::MAX, f64::min);
        let (x, y) = (near(a), near(b));
        (x < 600. && y < 600.).then_some((x + y, &c.name[..]))
    }).collect();
    out.sort_by(|a, b| a.0.total_cmp(&b.0));
    out.into_iter().take(4).map(|c| c.1.to_owned()).collect()
}

// --- earth and sky -------------------------------------------------------------
fn quakes(hub: &Hub) -> Result<(), String> {
    let v = fetch_json("https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/all_day.geojson", 16 << 20)?;
    let cables = hub.cables.lock().unwrap();
    let mut list = Vec::new();
    for f in v["features"].as_array().ok_or("USGS sent nothing")? {
        let (p, at) = (&f["properties"], &f["geometry"]["coordinates"]);
        let (Some(mag), Some(lon), Some(lat), Some(t)) = (p["mag"].as_f64(), at[0].as_f64(), at[1].as_f64(), p["time"].as_f64()) else { continue };
        if mag < 2.5 || p["type"] != "earthquake" {
            continue;
        }
        let place = p["place"].as_str().unwrap_or("somewhere");
        let cable = if mag >= 4.5 { cable_near(&cables, (lat, lon)).filter(|c| c.1 < 60. * (mag - 3.5)) } else { None };
        if mag >= 5. && now() - t / 1000. < 7200. {
            let near = cable.map(|c| format!(", {:.0} km from the cable {}", c.1, c.0)).unwrap_or_default();
            hub.once(&format!("quake {}", f["id"]), || hub.event("quake", if cable.is_some() { 2 } else { 1 }, &format!("Earthquake {mag:.1}, {place}{near}"), Some((lat, lon))));
        }
        list.push(json!({"mag": mag, "lat": lat, "lon": lon, "deep": at[2], "t": t / 1000., "place": place, "cable": cable.map(|c| c.0)}));
    }
    drop(cables);
    hub.world("quakes", json!({"n": list.len(), "most": list.iter().filter_map(|q| q["mag"].as_f64()).fold(0., f64::max)}));
    hub.publish("quakes", &json!({"on": "quakes", "list": list}));
    Ok(())
}
fn storms(hub: &Hub) -> Result<(), String> {
    let v = fetch_json("https://eonet.gsfc.nasa.gov/api/v3/events?status=open&category=severeStorms,volcanoes&days=45", 16 << 20)?;
    let list: Vec<Value> = v["events"].as_array().ok_or("NASA sent nothing")?.iter().filter_map(|e| {
        let track: Vec<[f64; 2]> = e["geometry"].as_array()?.iter().filter_map(|g| Some([g["coordinates"][1].as_f64()?, g["coordinates"][0].as_f64()?])).collect();
        let last = e["geometry"].as_array()?.last()?;
        let at = track.last()?;
        Some(json!({"name": e["title"], "kind": if e["categories"][0]["id"] == "volcanoes" { "volcano" } else { "storm" }, "lat": at[0], "lon": at[1],
            "wind": last["magnitudeValue"], "unit": last["magnitudeUnit"], "date": last["date"], "track": track}))
    }).collect();
    hub.publish("storms", &json!({"on": "storms", "list": list}));
    Ok(())
}

const SKY: (u32, u32) = (2048, 1024);
/// One picture of the whole earth: red clouds, green rain, blue aurora.
fn sky(hub: &Hub) -> Result<(), String> {
    let mut out: RgbImage = ImageBuffer::new(SKY.0, SKY.1);
    let mut parts = Vec::new();
    if let Some(c) = crate::cached("clouds.jpg", "https://clouds.matteason.co.uk/images/2048x1024/clouds.jpg", 1., 16 << 20).ok().and_then(|b| image::load_from_memory(&b).ok()) {
        let c = c.into_luma8();
        if c.dimensions() == SKY {
            out.pixels_mut().zip(c.pixels()).for_each(|(o, c)| o.0[0] = c.0[0]);
            parts.push("clouds");
        }
    }
    let mut at = None;
    let rain = rain();
    hub.health("rain", rain.as_ref().err().map_or("", |e| e));
    if let Ok((r, t)) = rain {
        let n = r.width() as f64;
        for (x, y, o) in out.enumerate_pixels_mut() {
            let lat = (90. - (f64::from(y) + 0.5) / f64::from(SKY.1) * 180.).to_radians();
            let my = (1. - (lat.tan() + 1. / lat.cos()).ln() / std::f64::consts::PI) / 2.;
            if (0. ..1.).contains(&my) {
                o.0[1] = r.get_pixel(((f64::from(x) + 0.5) / f64::from(SKY.0) * n) as u32, (my * n) as u32).0[0];
            }
        }
        parts.push("rain");
        at = Some(t);
    }
    let mut most = 0.;
    if let Ok(v) = fetch_json("https://services.swpc.noaa.gov/json/ovation_aurora_latest.json", 8 << 20) {
        let mut grid = vec![0f64; 360 * 181];
        for p in v["coordinates"].as_array().into_iter().flatten() {
            if let (Some(lon), Some(lat), Some(k)) = (p[0].as_i64(), p[1].as_i64(), p[2].as_f64()) && (-90..=90).contains(&lat) {
                grid[(lat + 90) as usize * 360 + lon.rem_euclid(360) as usize] = k;
                most = k.max(most);
            }
        }
        for (x, y, o) in out.enumerate_pixels_mut() {
            let (lon, lat) = ((f64::from(x) + 0.5) / f64::from(SKY.0) * 360. - 180., 180. - (f64::from(y) + 0.5) / f64::from(SKY.1) * 180.);
            let (fx, fy) = (lon.rem_euclid(360.), lat.clamp(0., 179.99));
            let g = |i: usize, j: usize| grid[j * 360 + i % 360];
            let (i, j, u, w) = (fx as usize, fy as usize, fx.fract(), fy.fract());
            let k = (g(i, j) * (1. - u) + g(i + 1, j) * u) * (1. - w) + (g(i, j + 1) * (1. - u) + g(i + 1, j + 1) * u) * w;
            o.0[2] = (k * 2.55).min(255.) as u8;
        }
        parts.push("aurora");
    }
    if parts.is_empty() {
        return Err("no word about the sky".into());
    }
    let kp = fetch_json("https://services.swpc.noaa.gov/json/planetary_k_index_1m.json", 4 << 20).ok().and_then(|v| v.as_array()?.last()?["estimated_kp"].as_f64());
    let path = crate::cache_dir().join(format!("sky-{}.png", now() as u64));
    for old in fs::read_dir(crate::cache_dir()).into_iter().flatten().flatten().filter(|f| f.file_name().to_string_lossy().starts_with("sky-")) {
        // The one before stays: somebody may just be reading it.
        if old.metadata().and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).is_some_and(|a| a.as_secs() > 900) {
            let _ = fs::remove_file(old.path());
        }
    }
    out.save(&path).map_err(|e| e.to_string())?;
    hub.world("sky", json!({"kp": kp, "aurora": most, "parts": parts, "rain": at}));
    hub.publish("sky", &json!({"on": "sky", "file": path, "parts": parts}));
    Ok(())
}
/// The newest radar picture, 2048 pixels wide in Mercator; and its time.
fn rain() -> Result<(image::GrayImage, f64), String> {
    let v = fetch_json("https://api.rainviewer.com/public/weather-maps.json", 1 << 20)?;
    let last = v["radar"]["past"].as_array().and_then(|p| p.last()).ok_or("no radar")?;
    let base = format!("{}{}", v["host"].as_str().unwrap_or("https://tilecache.rainviewer.com"), last["path"].as_str().ok_or("no radar")?);
    let mut out = image::GrayImage::new(2048, 2048);
    for x in 0..4u32 {
        for y in 0..4u32 {
            let tile = crate::fetch(&format!("{base}/512/2/{x}/{y}/2/1_0.png"), 2 << 20, 20)?;
            let tile = image::load_from_memory(&tile).map_err(|e| e.to_string())?.into_rgba8();
            for (i, j, p) in tile.enumerate_pixels() {
                if p.0[3] > 0 && i < 512 && j < 512 {
                    out.put_pixel(x * 512 + i, y * 512 + j, image::Luma([strength(p.0)]));
                }
            }
        }
    }
    Ok((out, last["time"].as_f64().unwrap_or(0.)))
}
/// How hard it rains, read back from RainViewer's one palette: sand, then
/// ever darker blue, then yellow to red.
fn strength([r, g, b, a]: [u8; 4]) -> u8 {
    let (r, g, b) = (f64::from(r), f64::from(g), f64::from(b));
    let k = if a == 0 { 0. } else if r <= b { 0.25 + 0.35 * (1. - g / 230.) } else if a < 255 { 0.14 } else { 0.65 + 0.35 * (1. - g / 255.) };
    (k.clamp(0., 1.) * 255.) as u8
}

/// Where the space station is and will be for the next hour and a half.
fn station(hub: &Hub) -> Result<(), String> {
    let raw = crate::cached("iss.json", "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=json", 8., 1 << 16)?;
    let all: Vec<sgp4::Elements> = serde_json::from_slice(&raw).map_err(|e| e.to_string())?;
    let e = all.first().ok_or("no orbit")?;
    let c = sgp4::Constants::from_elements(e).map_err(|e| e.to_string())?;
    let epoch = e.datetime.and_utc().timestamp_micros() as f64 / 1e6;
    let t = (now() / 30.).floor() * 30.;
    let track: Vec<[f64; 4]> = (-20..190).filter_map(|i| {
        let when = t + f64::from(i) * 30.;
        let p = c.propagate(sgp4::MinutesSinceEpoch((when - epoch) / 60.)).ok()?.position;
        let (lat, lon, up) = ground(p, when);
        Some([when, (lat * 1e3).round() / 1e3, (lon * 1e3).round() / 1e3, up.round()])
    }).collect();
    hub.publish("station", &json!({"on": "station", "track": track}));
    Ok(())
}
/// From a place among the stars (km) to one on the turning earth.
fn ground(p: [f64; 3], t: f64) -> (f64, f64, f64) {
    let days = t / 86400. + 2440587.5 - 2451545.;
    let spin = (280.46061837 + 360.98564736629 * days).to_radians();
    let lon = (p[1].atan2(p[0]) - spin).to_degrees().rem_euclid(360.);
    let flat = p[0].hypot(p[1]);
    let lat = (p[2] / (1. - 0.00669438)).atan2(flat).to_degrees();
    (lat, if lon > 180. { lon - 360. } else { lon }, flat.hypot(p[2]) - 6371.)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn a_failing_instrument_is_no_outage() {
        let e = |cc: &str, start: f64, long: f64| json!({"location": format!("country/{cc}"), "location_name": cc, "start": start, "duration": long, "score": 10., "datasource": "bgp"});
        let t = 1_000_000.;
        let mut all: Vec<Value> = ["AD", "AG", "BB", "BI", "BJ", "BN"].iter().map(|c| e(c, t - 7200., 7200.)).collect();
        all.extend([e("DE", t - 3600., 3600.), e("CD", t - 90_000., 3600.), e("GE", t - 20. * 86400., 20. * 86400.)]);
        assert_eq!(real_outages(&all, t).iter().map(|o| &o.0[..]).collect::<Vec<_>>(), ["DE"]);
    }
    #[test]
    fn cables_near_and_between() {
        let c = |n: &str, l: &[(f64, f64)]| Cable { name: n.into(), parts: vec![l.to_vec()] };
        let all = [c("Atlantic", &[(40.5, -74.), (45., -40.), (50.8, -4.5)]), c("Pacific", &[(34., -118.), (35., 139.)])];
        assert_eq!(cable_near(&all, (43., -52.)).unwrap().0, "Atlantic");
        assert_eq!(cables_between(&all, (40.7, -74.), (51.5, -0.1)), ["Atlantic"]);
        assert!(cables_between(&all, (40.7, -74.), (39., -77.)).is_empty());
    }
    #[test]
    fn darker_blue_and_red_mean_more_rain() {
        let order = [[0, 0, 0, 0], [222, 208, 151, 190], [136, 221, 238, 255], [0, 154, 213, 255], [0, 85, 136, 255], [255, 238, 0, 255], [193, 0, 0, 255]];
        assert!(order.windows(2).all(|w| strength(w[0]) < strength(w[1])));
    }
    #[test]
    fn packed_lines_read_back() {
        let (p, n) = pack(&[vec![(51.5, -0.1), (40.7, -74.)]]);
        let at = |x, y| p.get_pixel(x, y).0;
        let v = at(1, 0);
        let lon = f64::from(u32::from(v[0]) << 16 | u32::from(v[1]) << 8 | u32::from(v[2])) / f64::from(0xffffff) * 360. - 180.;
        assert!(n == 2 && (lon + 74.).abs() < 1e-4 && at(0, 2)[0] == 255);
    }
    #[test]
    fn the_earth_turns_under_the_stars() {
        // At noon UTC on the equinox the sun's direction (0h) is overhead near longitude 0.
        let noon = 1774008000.; // 2026-03-20 12:00
        let (lat, lon, _) = ground([7000., 0., 0.], noon);
        assert!(lat.abs() < 0.01 && lon.abs() < 3., "{lon}");
    }
}
