//! Skulk's engine, without a window. It reads this computer's connections from
//! the kernel, finds out where they lead without telling anyone, and listens
//! to the public feeds that show how the world's network is doing right now.
//! Everything it says is measured; what it cannot know, it leaves out.
pub mod chart;
pub mod cities;
pub mod diag;
pub mod geo;
pub mod history;
pub mod hub;
pub mod names;
pub mod net;
pub mod settings;
pub mod tail;
pub mod threats;
pub mod trace;
pub mod world;

use std::{env, fs, io, path::PathBuf, time::Duration};

pub fn now() -> f64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0., |d| d.as_secs_f64())
}
fn dir(var: &str, home: &str) -> PathBuf {
    env::var_os(var)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| PathBuf::from(env::var_os("HOME").unwrap_or_else(|| "/nonexistent".into())).join(home))
}
pub fn cache_dir() -> PathBuf {
    dir("XDG_CACHE_HOME", ".cache").join("skulk")
}
pub fn state_dir() -> PathBuf {
    dir("XDG_STATE_HOME", ".local/state").join("skulk")
}
pub fn config_dir() -> PathBuf {
    dir("XDG_CONFIG_HOME", ".config").join("furarchy")
}
pub fn socket() -> PathBuf {
    env::var_os("XDG_RUNTIME_DIR").map_or_else(|| cache_dir().join("run"), PathBuf::from).join("skulk.sock")
}
/// Replaces a file in one step, so that nobody ever reads half of it.
pub fn write(path: &std::path::Path, data: &[u8]) -> io::Result<()> {
    if let Some(d) = path.parent() {
        fs::create_dir_all(d)?;
    }
    let part = path.with_extension(format!("part{}", std::process::id()));
    fs::write(&part, data)?;
    fs::rename(part, path)
}

/// One request, without saying who asks. At most `most` bytes come back.
pub fn fetch(url: &str, most: u64, seconds: u64) -> Result<Vec<u8>, String> {
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(seconds)))
        .user_agent("skulk/0.1")
        .build()
        .into();
    let mut reply = agent.get(url).call().map_err(|e| e.to_string())?;
    reply.body_mut().with_config().limit(most).read_to_vec().map_err(|e| e.to_string())
}
pub fn fetch_json(url: &str, most: u64) -> Result<serde_json::Value, String> {
    serde_json::from_slice(&fetch(url, most, 30)?).map_err(|e| e.to_string())
}
/// From a file while it is fresh, else from the net; an old copy beats none.
pub fn cached(name: &str, url: &str, hours: f64, most: u64) -> Result<Vec<u8>, String> {
    let path = cache_dir().join(name);
    let age = fs::metadata(&path).and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok());
    if age.is_some_and(|a| a.as_secs_f64() < hours * 3600.) {
        return fs::read(path).map_err(|e| e.to_string());
    }
    match fetch(url, most, 60) {
        Ok(data) => {
            let _ = write(&path, &data);
            Ok(data)
        }
        Err(e) => fs::read(path).map_err(|_| e),
    }
}

/// Kilometres along the ground.
pub fn distance(a: (f64, f64), b: (f64, f64)) -> f64 {
    let (la, lb) = (a.0.to_radians(), b.0.to_radians());
    let (dla, dlo) = ((lb - la) / 2., (b.1 - a.1).to_radians() / 2.);
    let h = dla.sin().powi(2) + la.cos() * lb.cos() * dlo.sin().powi(2);
    2. * 6371. * h.sqrt().min(1.).asin()
}
/// Light in glass covers about 200 km in a millisecond, and an answer has to
/// come back: nothing that answers in `rtt` can be further away than this.
pub fn reach(rtt_ms: f64) -> f64 {
    rtt_ms * 100.
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn distances_and_light() {
        let (dallas, frankfurt) = ((32.78, -96.8), (50.11, 8.68));
        assert!((distance(dallas, frankfurt) - 8245.).abs() < 60.);
        assert!(distance((0., 179.9), (0., -179.9)) < 25.);
        // 9 ms can never be Frankfurt, seen from Dallas; 110 ms can.
        assert!(reach(9.) < distance(dallas, frankfurt) && reach(110.) > distance(dallas, frankfurt));
    }
}
