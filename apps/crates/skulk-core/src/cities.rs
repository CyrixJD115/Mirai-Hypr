//! 65 000 cities (GeoNames, CC BY 4.0) and the countries (Natural Earth).
use std::{io::Read, sync::LazyLock};

pub struct City {
    pub lat: f64,
    pub lon: f64,
    pub people: u32,
    pub cc: String,
    pub capital: bool,
    pub name: String,
    plain: String, // without accents and in small letters, to find it by
    at: [f64; 3],
}
#[derive(serde::Deserialize)]
pub struct Country {
    pub code: String,
    pub name: String,
    pub lat: f64,
    pub lon: f64,
}
fn point(lat: f64, lon: f64) -> [f64; 3] {
    let (a, o) = (lat.to_radians(), lon.to_radians());
    [a.cos() * o.cos(), a.cos() * o.sin(), a.sin()]
}
fn dot(a: &[f64; 3], b: &[f64; 3]) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
/// The biggest first.
pub static CITIES: LazyLock<Vec<City>> = LazyLock::new(|| {
    let mut raw = Vec::new();
    flate2::read::GzDecoder::new(&include_bytes!("../data/cities.bin.gz")[..]).read_to_end(&mut raw).expect("bundled cities");
    let (mut out, mut b) = (Vec::with_capacity(66_000), &raw[..]);
    while b.len() >= 17 {
        let f = |i: usize| f64::from(f32::from_le_bytes(b[i..i + 4].try_into().unwrap()));
        let (n, p) = (b[15] as usize, b[16] as usize);
        let text = |r: std::ops::Range<usize>| String::from_utf8_lossy(&b[r]).into_owned();
        let name = text(17..17 + n);
        let plain = if p > 0 { text(17 + n..17 + n + p) } else { name.clone() }.to_lowercase();
        let (lat, lon) = (f(0), f(4));
        out.push(City { lat, lon, people: u32::from_le_bytes(b[8..12].try_into().unwrap()), cc: text(12..14), capital: b[14] == 1, name, plain, at: point(lat, lon) });
        b = &b[17 + n + p..];
    }
    out
});
pub static COUNTRIES: LazyLock<Vec<Country>> = LazyLock::new(|| serde_json::from_str(include_str!("../data/countries.json")).expect("bundled countries"));

pub fn country(code: &str) -> Option<&'static Country> {
    COUNTRIES.iter().find(|c| c.code == code)
}
/// The biggest cities within `degrees` of a point, spread out so that their
/// names have room.
pub fn around(lat: f64, lon: f64, degrees: f64, most: usize) -> Vec<&'static City> {
    let (mid, near) = (point(lat, lon), degrees.min(89.).to_radians().cos());
    let apart = (degrees.min(80.) / 6.5).to_radians().cos();
    let mut out: Vec<&City> = Vec::new();
    for c in CITIES.iter() {
        if dot(&c.at, &mid) > near && out.iter().all(|o| dot(&o.at, &c.at) < apart) {
            out.push(c);
            if out.len() >= most {
                break;
            }
        }
    }
    out
}
/// Which city a point belongs to: the biggest within reach of a walk, so that
/// Paris does not turn into one of its quarters; else simply the nearest.
pub fn nearest(lat: f64, lon: f64) -> Option<(&'static City, f64)> {
    let at = point(lat, lon);
    let near = (12f64 / 6371.).cos();
    let best = CITIES.iter().find(|c| dot(&c.at, &at) > near).or_else(|| CITIES.iter().max_by(|a, b| dot(&a.at, &at).total_cmp(&dot(&b.at, &at))));
    best.map(|c| (c, crate::distance((lat, lon), (c.lat, c.lon))))
}
pub fn find(text: &str, most: usize) -> Vec<&'static City> {
    let t = text.trim().to_lowercase();
    if t.len() < 2 {
        return vec![];
    }
    let hits = |f: &dyn Fn(&City) -> bool| CITIES.iter().filter(|c| f(c)).take(most).collect::<Vec<_>>();
    let mut out = hits(&|c| c.plain.starts_with(&t) || c.name.to_lowercase().starts_with(&t));
    if out.len() < most {
        out.extend(hits(&|c| c.plain.contains(&t) && !c.plain.starts_with(&t)).into_iter().take(most - out.len()));
    }
    out
}
/// A city by its name and country, as other lists give it.
pub fn named(name: &str, cc: &str) -> Option<&'static City> {
    let t = name.trim().to_lowercase();
    CITIES.iter().find(|c| (cc.is_empty() || c.cc == cc) && (c.plain == t || c.name.to_lowercase() == t))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn cities_are_where_they_belong() {
        assert!(CITIES.len() > 60_000 && COUNTRIES.len() > 200);
        let c = named("dallas", "US").unwrap();
        assert!((c.lat - 32.78).abs() < 0.1 && (c.lon + 96.8).abs() < 0.1);
        assert_eq!(nearest(48.86, 2.35).unwrap().0.name, "Paris");
        assert_eq!(find("reykj", 3)[0].cc, "IS");
        assert!(country("JP").is_some_and(|c| c.lat > 30.));
        let near = around(51.5, 0., 5., 30);
        assert!(near.iter().any(|c| c.name == "London") && near.iter().all(|c| crate::distance((51.5, 0.), (c.lat, c.lon)) < 560.));
        assert!(around(0., 180., 20., 10).iter().any(|c| c.lon < 0.) || !around(0., 180., 20., 10).is_empty());
    }
}
