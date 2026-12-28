//! Where an address is, looked up in a file on this computer: DB-IP's free
//! databases (CC BY 4.0). No address is ever sent to anyone to be located.
use serde::Deserialize;
use std::{collections::HashMap, fs, io::Read, net::IpAddr, path::PathBuf, sync::RwLock};

type Db = maxminddb::Reader<maxminddb::Mmap>;
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Place {
    pub lat: f64,
    pub lon: f64,
    pub city: String,
    pub region: String,
    pub country: String,
    pub cc: String,
}
#[derive(Deserialize, Default)]
struct Named {
    #[serde(default)]
    names: HashMap<String, String>,
    iso_code: Option<String>,
}
impl Named {
    fn en(&self) -> String {
        self.names.get("en").cloned().unwrap_or_default()
    }
}
#[derive(Deserialize)]
struct Spot {
    latitude: Option<f64>,
    longitude: Option<f64>,
}
#[derive(Deserialize)]
struct Record {
    #[serde(default)]
    city: Named,
    #[serde(default)]
    country: Named,
    #[serde(default)]
    subdivisions: Vec<Named>,
    location: Option<Spot>,
}
#[derive(Deserialize)]
struct Net {
    autonomous_system_number: Option<u32>,
    autonomous_system_organization: Option<String>,
}

#[derive(Default)]
pub struct Geo {
    city: RwLock<Option<Db>>,
    asn: RwLock<Option<Db>>,
}
fn file(kind: &str) -> PathBuf {
    crate::cache_dir().join(format!("dbip-{kind}.mmdb"))
}
impl Geo {
    pub fn ready(&self) -> bool {
        self.city.read().unwrap().is_some()
    }
    pub fn place(&self, ip: IpAddr) -> Option<Place> {
        let db = self.city.read().unwrap();
        let r: Record = db.as_ref()?.lookup(ip).ok()?.decode().ok()??;
        let at = r.location?;
        let (lat, lon) = at.latitude.zip(at.longitude)?;
        // No country and the middle of the sea: that is "unknown", not a place.
        if r.country.iso_code.is_none() || (lat == 0. && lon == 0.) {
            return None;
        }
        Some(Place {
            lat,
            lon,
            // "Frankfurt am Main (Bockenheim)" is still Frankfurt.
            city: r.city.en().split(" (").next().unwrap_or_default().to_owned(),
            region: r.subdivisions.first().map(Named::en).unwrap_or_default(),
            country: r.country.en(),
            cc: r.country.iso_code.unwrap_or_default(),
        })
    }
    /// The network it belongs to, and who runs that.
    pub fn org(&self, ip: IpAddr) -> Option<(u32, String)> {
        let db = self.asn.read().unwrap();
        let r: Net = db.as_ref()?.lookup(ip).ok()?.decode().ok()??;
        Some((r.autonomous_system_number?, r.autonomous_system_organization.unwrap_or_default()))
    }
    fn open(&self) {
        for (kind, slot) in [("city", &self.city), ("asn", &self.asn)] {
            // SAFETY: the files are only ever replaced by a rename, never changed.
            if let Ok(db) = unsafe { Db::open_mmap(file(kind)) } {
                *slot.write().unwrap() = Some(db);
            }
        }
    }
    /// Opens what is there, and gets this month's files when they are old.
    pub fn update(&self, say: impl Fn(&str)) -> Result<(), String> {
        self.open();
        let mut result = Ok(());
        for (kind, mb) in [("asn", 6), ("city", 60)] {
            let age = fs::metadata(file(kind)).and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).map(|a| a.as_secs() / 86400);
            if age.is_some_and(|d| d < 32) {
                continue;
            }
            say(&format!("Getting the {} database, about {mb} MB, once a month", if kind == "asn" { "network" } else { "address" }));
            // Early in a month its file may not be there yet.
            result = months().iter().map(|m| download(kind, m)).find(Result::is_ok).unwrap_or_else(|| Err("could not get the address database from db-ip.com".into()));
        }
        self.open();
        say("");
        if self.ready() { Ok(()) } else { result }
    }
}
fn months() -> [String; 2] {
    // SAFETY: plain C calls on a local struct.
    let (mut y, mut m) = unsafe {
        let t = libc::time(std::ptr::null_mut());
        let mut tm = std::mem::zeroed::<libc::tm>();
        libc::gmtime_r(&t, &mut tm);
        (tm.tm_year + 1900, tm.tm_mon + 1)
    };
    let this = format!("{y}-{m:02}");
    m -= 1;
    if m == 0 {
        (y, m) = (y - 1, 12);
    }
    [this, format!("{y}-{m:02}")]
}
fn download(kind: &str, month: &str) -> Result<(), String> {
    let packed = crate::fetch(&format!("https://download.db-ip.com/free/dbip-{kind}-lite-{month}.mmdb.gz"), 200 << 20, 900)?;
    let mut data = Vec::new();
    flate2::read::GzDecoder::new(&packed[..]).take(1 << 30).read_to_end(&mut data).map_err(|e| e.to_string())?;
    maxminddb::Reader::from_source(&data[..]).map_err(|e| e.to_string())?;
    crate::write(&file(kind), &data).map_err(|e| e.to_string())
}

/// Addresses that lead nowhere on the map.
pub fn is_private(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(a) => a.is_private() || a.is_loopback() || a.is_link_local() || a.is_unspecified() || a.is_multicast() || a.is_broadcast() || is_tailnet(ip) || a.octets()[0] == 0,
        IpAddr::V6(a) => a.is_loopback() || a.is_unspecified() || a.is_multicast() || a.is_unique_local() || a.is_unicast_link_local(),
    }
}
/// 100.64.0.0/10 and Tailscale's own fd7a:115c:a1e0::/48.
pub fn is_tailnet(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(a) => a.octets()[0] == 100 && a.octets()[1] & 0xc0 == 64,
        IpAddr::V6(a) => a.segments()[..3] == [0xfd7a, 0x115c, 0xa1e0],
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn private_addresses_stay_off_the_map() {
        for ip in ["127.0.0.1", "192.168.1.4", "100.115.95.115", "fe80::1", "fd7a:115c:a1e0::1", "224.0.0.251", "::"] {
            assert!(is_private(ip.parse().unwrap()), "{ip}");
        }
        for ip in ["1.1.1.1", "100.20.1.1", "2606:4700::1111", "172.56.189.22"] {
            assert!(!is_private(ip.parse().unwrap()), "{ip}");
        }
        assert!(is_tailnet("100.64.0.1".parse().unwrap()) && !is_tailnet("100.128.0.1".parse().unwrap()));
    }
}
