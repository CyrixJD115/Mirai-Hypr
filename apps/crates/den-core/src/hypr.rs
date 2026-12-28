//! Talking to Hyprland, and writing its settings in its own language (Lua).

use serde_json::Value;
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

/// Ask Hyprland something, as `hyprctl` does.
pub fn request(text: &str) -> Result<String, String> {
    request_to(&std::env::var("HYPRLAND_INSTANCE_SIGNATURE").map_err(|_| "Hyprland is not running")?, text)
}

/// Ask a certain one, by its signature.
pub fn request_to(who: &str, text: &str) -> Result<String, String> {
    let path = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").ok_or("Hyprland is not running")?).join("hypr").join(who).join(".socket.sock");
    let talk = || -> std::io::Result<String> {
        let mut s = UnixStream::connect(&path)?;
        s.set_read_timeout(Some(Duration::from_secs(3)))?;
        s.write_all(text.as_bytes())?;
        let mut answer = String::new();
        s.read_to_string(&mut answer)?;
        Ok(answer)
    };
    talk().map_err(|e| format!("Hyprland does not answer: {e}"))
}

/// Run Lua in Hyprland. Its complaints come back as errors.
pub fn eval(lua: &str) -> Result<(), String> {
    let answer = request(&format!("eval {lua}"))?;
    let answer = answer.trim();
    if answer == "ok" {
        return Ok(());
    }
    // "error: return <all of our code>:1: what is wrong"
    Err(answer.rsplit(":1: ").next().unwrap_or(answer).to_owned())
}

pub fn json(what: &str) -> Result<Value, String> {
    serde_json::from_str(&request(&format!("j/{what}"))?).map_err(|e| format!("Hyprland's answer is unclear: {e}"))
}

/// Text as a Lua string. Everything a user types goes through here.
pub fn quote(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        match c {
            '"' | '\\' => out.extend(['\\', c]),
            '\n' => out += "\\n",
            '\r' => out += "\\r",
            '\0' => {}
            c => out.push(c),
        }
    }
    out + "\""
}

/// A JSON value in Lua.
pub fn lua(v: &Value) -> String {
    match v {
        Value::Null => "nil".into(),
        Value::Bool(b) => b.to_string(),
        Value::Number(n) => n.to_string(),
        Value::String(s) => quote(s),
        Value::Array(a) => format!("{{ {} }}", a.iter().map(lua).collect::<Vec<_>>().join(", ")),
        Value::Object(o) => format!("{{ {} }}", o.iter().map(|(k, v)| format!("[{}] = {}", quote(k), lua(v))).collect::<Vec<_>>().join(", ")),
    }
}

/// `#rrggbb` or `#rrggbbaa` as Hyprland writes colours.
pub fn color(hex: &str) -> String {
    let h = hex.trim_start_matches('#').to_lowercase();
    format!("rgba({h}{})", if h.len() == 6 { "ff" } else { "" })
}

/// One option as a call: `general:col.active_border` becomes nested tables.
pub fn config(option: &str, value: &Value) -> String {
    let parts: Vec<String> = option.split([':', '.']).map(|p| quote(&p.replace('-', "_"))).collect();
    let mut out = match value {
        Value::String(s) if s.starts_with('#') => quote(&color(s)),
        v => lua(v),
    };
    for p in parts.iter().rev() {
        out = format!("{{ [{p}] = {out} }}");
    }
    format!("hl.config({out})")
}

/// Hyprland's own answer for an option's value, in the form we use.
pub fn plain(raw: &Value) -> Value {
    let Value::String(s) = raw else { return raw.clone() };
    if s == "[[EMPTY]]" {
        return "".into();
    }
    // "ee00e0f0 0deg": alpha first. Gradients of several colours keep the first.
    let first = s.split(' ').next().unwrap_or_default();
    if first.len() == 8 && first.bytes().all(|b| b.is_ascii_hexdigit()) {
        return format!("#{}{}", first[2..].to_uppercase(), first[..2].to_uppercase()).into();
    }
    // "5 5 5 5": the same gap on all sides.
    let sides: Vec<&str> = s.split(' ').collect();
    if sides.len() == 4 && let Ok(n) = sides[0].parse::<i64>() {
        return n.into();
    }
    raw.clone()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn writes_lua() {
        assert_eq!(config("general:col.active_border", &json!("#00E0F0")), r#"hl.config({ ["general"] = { ["col"] = { ["active_border"] = "rgba(00e0f0ff)" } } })"#);
        assert_eq!(config("input:touchpad:tap-to-click", &json!(true)), r#"hl.config({ ["input"] = { ["touchpad"] = { ["tap_to_click"] = true } } })"#);
        assert_eq!(quote("a\"b\\c\n"), r#""a\"b\\c\n""#);
        assert_eq!(lua(&json!({"x": [1, "a\") os.exit("]})), r#"{ ["x"] = { 1, "a\") os.exit(" } }"#);
    }

    #[test]
    fn reads_answers() {
        assert_eq!(plain(&json!("ee00e0f0 0deg")), json!("#00E0F0EE"));
        assert_eq!(plain(&json!("5 5 5 5")), json!(5));
        assert_eq!(plain(&json!("[[EMPTY]]")), json!(""));
        assert_eq!(plain(&json!("dwindle")), json!("dwindle"));
        assert_eq!(plain(&json!(0.5)), json!(0.5));
    }
}
