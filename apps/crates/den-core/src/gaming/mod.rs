//! Gaming telemetry and policy. Display rates come from Hyprland. Only a
//! game's presentation layer (MangoHud or MangoApp) measures rendered FPS.

pub mod cooling;
pub mod facts;
pub mod launch;
pub mod packages;
pub mod power;
pub mod thermal;

use crate::{extras, hypr, settings::Store};
use serde::Serialize;
use serde_json::Value;

#[derive(Clone, Debug, Serialize)]
pub struct Monitor {
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub hz: f64,
    pub vrr: bool,
    pub focused: bool,
}

fn screens(raw: &Value) -> Vec<Monitor> {
    raw.as_array()
        .into_iter()
        .flatten()
        .filter_map(|m| {
            let name = m["name"].as_str()?.trim();
            let hz = m["refreshRate"].as_f64()?;
            let width = u32::try_from(m["width"].as_u64()?).ok()?;
            let height = u32::try_from(m["height"].as_u64()?).ok()?;
            if name.is_empty() || m["disabled"] == true || hz <= 0.0 || width == 0 || height == 0 {
                return None;
            }
            Some(Monitor { name: name.to_owned(), width, height, hz, vrr: m["vrr"] == true, focused: m["focused"] == true })
        })
        .collect()
}

pub fn monitors() -> Vec<Monitor> {
    screens(&hypr::json("monitors").unwrap_or_default())
}

pub fn select<'a>(all: &'a [Monitor], desired: &str) -> Option<&'a Monitor> {
    all.iter().find(|m| m.name == desired.trim()).or_else(|| all.iter().find(|m| m.focused)).or_else(|| all.first())
}

pub fn reference<'a>(s: &Store, all: &'a [Monitor]) -> Option<&'a Monitor> {
    select(all, s.get("desktop:gameMonitor").as_str().unwrap_or_default())
}

fn detect(w: &Value, windowed: bool, own: &str, ignore: &str) -> Option<String> {
    let text = |key: &str| w[key].as_str().unwrap_or_default().trim();
    let classes = [text("class"), text("initialClass")];
    let fullscreen = w["fullscreen"].as_u64().unwrap_or(0) & 2 != 0;
    if (!windowed && !fullscreen)
        || w["hidden"] == true
        || w["mapped"] == false
        || classes.iter().any(|c| extras::matches_class(c, ignore))
        || (text("contentType") != "game" && !classes.iter().any(|c| extras::is_game(c, own)))
    {
        return None;
    }
    [text("initialTitle"), text("title"), classes[0], classes[1]].into_iter().find(|t| !t.is_empty()).map(str::to_owned)
}

pub fn playing(s: &Store) -> Result<Option<String>, String> {
    let w = hypr::json("activewindow")?;
    Ok(detect(
        &w,
        s.get("desktop:gameWindowed") == true,
        s.get("desktop:gameApps").as_str().unwrap_or_default(),
        s.get("desktop:gameIgnore").as_str().unwrap_or_default(),
    ))
}

fn discharging() -> bool {
    std::fs::read_dir("/sys/class/power_supply").into_iter().flatten().flatten().any(|entry| {
        let get = |field: &str| std::fs::read_to_string(entry.path().join(field)).unwrap_or_default();
        get("type").trim() == "Battery" && get("scope").trim() != "Device" && get("status").trim() == "Discharging"
    })
}

pub fn profile(s: &Store) -> String {
    let battery = s.get("desktop:gameBattery");
    if let Some(name @ ("balanced" | "quiet")) = battery.as_str()
        && discharging()
    {
        return name.to_owned();
    }
    s.get("desktop:gameProfile").as_str().unwrap_or("system").to_owned()
}

#[derive(Clone, Debug, Serialize)]
pub struct Status {
    pub monitors: Vec<Monitor>,
    pub power: power::Status,
    pub cooling: cooling::Status,
    pub cpu_c: Option<f64>,
    pub tools: launch::Tools,
}

pub fn status() -> Status {
    Status {
        monitors: monitors(),
        power: power::status(),
        cooling: cooling::status(),
        cpu_c: cooling::cpu_c(),
        tools: launch::Tools::probe(),
    }
}

/// Keep the snapshot in the compositor's Lua state. A reload discards it
/// together with the override. A watcher restart can still restore it.
pub fn effects(reduce: bool) -> Result<(), String> {
    if !reduce {
        return hypr::eval("if furarchy_restore_game then furarchy_restore_game() end");
    }
    hypr::eval(
        r#"
if not furarchy_restore_game then
    local undo = {}
    local function put(section, key, value, sub)
        local name = section .. ":" .. key .. (sub and ":" .. sub or "")
        local before = hl.get_config(name)
        if before == nil then return end
        local function write(v)
            local entry = v
            if sub then entry = { [sub] = v } end
            hl.config({ [section] = { [key] = entry } })
        end
        write(value)
        table.insert(undo, function()
            local now = hl.get_config(name)
            if type(now) == "table" then
                for _, n in pairs(now) do if n ~= 0 then return end end
            elseif now ~= value then return end
            write(before)
        end)
    end
    furarchy_restore_game = function()
        for _, restore in ipairs(undo) do restore() end
        furarchy_restore_game = nil
    end
    put("animations", "enabled", false)
    put("decoration", "blur", false, "enabled")
    put("decoration", "shadow", false, "enabled")
    put("decoration", "rounding", 0)
    put("general", "gaps_in", 0)
    put("general", "gaps_out", 0)
    put("general", "border_size", 0)
end"#,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn prefer_selected_then_focused_monitor_and_preserve_fractional_rates() {
        let displays = screens(&json!([
            {"name":"disconnected","width":1920,"height":1080,"disabled":true,"refreshRate":120},
            {"name":"broken","width":1920,"height":1080,"refreshRate":0},
            {"name":"DP-1","width":1920,"height":1080,"refreshRate":59.94},
            {"name":"DP-2","width":2560,"height":1440,"refreshRate":143.998,"focused":true,"vrr":true}
        ]));
        assert_eq!(displays.len(), 2);
        assert_eq!(select(&displays, "DP-1").unwrap().hz, 59.94);
        assert_eq!(select(&displays, "").unwrap().hz, 143.998);
        assert!(select(&displays, "DP-3").unwrap().vrr);
        assert!(select(&[], "").is_none());
    }

    #[test]
    fn detection_obeys_focus_policy_and_exclusions() {
        let mut game = json!({"class":"Native", "initialClass":"Steam_App_12", "title":"Hello", "fullscreen":2});
        assert_eq!(detect(&game, false, "", "").as_deref(), Some("Hello"));
        assert!(detect(&game, false, "native", "foo, STEAM_app").is_none());
        game["fullscreen"] = json!(1); // Maximized is distinct from fullscreen.
        assert!(detect(&game, false, "", "").is_none());
        game["initialClass"] = json!("other");
        assert!(detect(&game, true, "nati", "").is_some());
        assert!(detect(&game, true, "", "").is_none());
        game["contentType"] = json!("game");
        assert!(detect(&game, true, "", "").is_some());
        game["hidden"] = json!(true);
        assert!(detect(&game, true, "", "").is_none());
    }
}
