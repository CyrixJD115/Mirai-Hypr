//! ~/.config/furarchy/skulk.json
use serde_json::{Value, json};
use std::{fs, os::unix::fs::PermissionsExt, path::PathBuf};

pub fn file() -> PathBuf {
    crate::config_dir().join("skulk.json")
}
fn default() -> Value {
    json!({
        "home": null,         // {"lat", "lon", "name"}; else worked out from the public address
        "reverse": true,      // ask the name server for names of bare addresses
        "notify": true,       // a notification when something on a list of bad addresses is contacted
        "history": true,      // remember the places contacted
        "routes": "light",    // how many RIPE collectors to hear: light, wide, everything
        "view": {},           // what the window looked like
    })
}
pub fn load() -> Value {
    let mut all = default();
    let saved: Value = fs::read(file()).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
    for (k, v) in saved.as_object().into_iter().flatten() {
        set(&mut all, k, v.clone());
    }
    all
}
/// Takes a value only if it makes sense for its name.
pub fn set(all: &mut Value, key: &str, v: Value) -> bool {
    let good = match key {
        "home" => v.is_null() || spot(&v).is_some(),
        "reverse" | "notify" | "history" => v.is_boolean(),
        "routes" => ["light", "wide", "everything"].contains(&v.as_str().unwrap_or_default()),
        "view" => v.is_object(),
        _ => false,
    };
    if good {
        all[key] = v;
    }
    good
}
pub fn spot(v: &Value) -> Option<(f64, f64)> {
    v["lat"].as_f64().zip(v["lon"].as_f64()).filter(|(a, o)| a.abs() <= 90. && o.abs() <= 180.)
}
pub fn save(all: &Value) -> Result<(), String> {
    let text = serde_json::to_vec_pretty(all).map_err(|e| e.to_string())?;
    crate::write(&file(), &text).map_err(|e| e.to_string())?;
    fs::set_permissions(file(), fs::Permissions::from_mode(0o600)).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn nonsense_is_not_kept() {
        let mut s = default();
        assert!(!set(&mut s, "home", json!({"lat": 200, "lon": 0})) && !set(&mut s, "routes", json!("all")) && !set(&mut s, "x", json!(1)));
        assert!(set(&mut s, "home", json!({"lat": 32.7, "lon": -96.8, "name": "Home"})) && set(&mut s, "home", Value::Null));
    }
}
