//! Read fan tachometers without taking control away from firmware. When
//! configured, CoolerControl 5 follows the same power profile as the game.

use crate::extras::has;
use serde::Serialize;
use std::fs;
use std::path::Path;
use std::process::{Command, Stdio};

#[derive(Clone, Debug, Serialize)]
pub struct Fan {
    pub name: String,
    pub rpm: u32,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Status {
    pub fans: Vec<Fan>,
    /// Exposed duty channels. Only the controller can tell which are usable.
    pub pwm_channels: usize,
    /// A CoolerControl frontend is installed. The daemon may still need starting.
    pub editor: bool,
    /// The firmware's own profile, which may differ from the system power plan.
    pub platform: Option<String>,
}

fn text(path: impl AsRef<Path>) -> Option<String> {
    let value = fs::read_to_string(path).ok()?;
    let value = value.trim();
    (!value.is_empty()).then(|| value.to_owned())
}

fn channel(number: &str) -> Option<u32> {
    if number.starts_with('0') || !number.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    number.parse().ok()
}

fn sensors(root: &Path) -> Status {
    let mut out = Status::default();
    let mut chips: Vec<_> = fs::read_dir(root).into_iter().flatten().flatten().map(|e| e.path()).collect();
    chips.sort();
    for chip in chips {
        // Avoid waking an idle discrete GPU to take a reading.
        if matches!(text(chip.join("device/power/runtime_status")).as_deref(), Some("suspended" | "suspending")) {
            continue;
        }
        let mut channels = Vec::new();
        for entry in fs::read_dir(&chip).into_iter().flatten().flatten() {
            let name = entry.file_name();
            let Some(name) = name.to_str() else { continue };
            if let Some(i) = name.strip_prefix("fan").and_then(|s| s.strip_suffix("_input")).and_then(channel) {
                channels.push(i);
            }
            // e.g. HP exposes pwm1_enable (automatic or full speed) without pwm1.
            if name.strip_prefix("pwm").and_then(channel).is_some() && entry.path().is_file() {
                out.pwm_channels += 1;
            }
        }
        if channels.is_empty() {
            continue;
        }
        let device = text(chip.join("name")).unwrap_or_else(|| chip.file_name().unwrap_or_default().to_string_lossy().into_owned());
        channels.sort_unstable();
        for i in channels {
            let get = |suffix| text(chip.join(format!("fan{i}_{suffix}")));
            if get("fault").as_deref() == Some("1") || get("enable").as_deref() == Some("0") {
                continue;
            }
            if let Some(rpm) = get("input").and_then(|s| s.parse().ok()) {
                let label = get("label").unwrap_or_else(|| format!("Fan {i}"));
                out.fans.push(Fan { name: format!("{device} · {label}"), rpm });
            }
        }
    }
    out
}

pub fn status() -> Status {
    Status {
        platform: text("/sys/firmware/acpi/platform_profile"),
        editor: has("coolercontrol") || (has("coolercontrold") && has("xdg-open")),
        ..sensors(Path::new("/sys/class/hwmon"))
    }
}

/// Some AMD systems expose CPU temperature only in hwmon. Prefer an
/// actual die temperature over the fan-control value with a model offset.
fn package_temp(root: &Path) -> Option<f64> {
    fs::read_dir(root)
        .ok()?
        .flatten()
        .filter_map(|entry| {
            let chip = entry.path();
            let (first, fallback) = match text(chip.join("name"))?.as_str() {
                "k10temp" | "zenpower" => ("Tdie", "Tctl"),
                "coretemp" => ("Package id", "Core 0"),
                _ => return None,
            };
            let mut other = None;
            for file in fs::read_dir(&chip).ok()?.flatten() {
                let path = file.path();
                let Some(id) = path
                    .file_name()
                    .and_then(|n| n.to_str())
                    .and_then(|n| n.strip_prefix("temp"))
                    .and_then(|s| s.strip_suffix("_label"))
                    .and_then(channel)
                else {
                    continue;
                };
                let Some(label) = text(&path) else { continue };
                if !label.starts_with(first) && label != fallback {
                    continue;
                }
                let Some(t) = text(chip.join(format!("temp{id}_input"))).and_then(|s| s.parse::<i32>().ok()).filter(|t| *t > 0) else {
                    continue;
                };
                if label.starts_with(first) {
                    return Some(t);
                }
                other = Some(t);
            }
            other
        })
        .max()
        .map(|n| n as f64 / 1000.0)
}

pub fn cpu_c() -> Option<f64> {
    let zones = crate::machine::heat();
    (zones > 0.0).then_some(zones).or_else(|| package_temp(Path::new("/sys/class/hwmon")))
}

/// The desktop client knows custom daemon addresses. Daemon-only installs
/// serve the same curve editor on the default local port.
pub fn open_editor() -> Result<(), String> {
    let mut command = if has("coolercontrol") {
        Command::new("coolercontrol")
    } else if has("coolercontrold") {
        crate::system::ask("systemctl", &["is-active", "--quiet", "coolercontrold.service"])
            .map_err(|_| "Start coolercontrold.service to edit fan curves".to_owned())?;
        let mut web = Command::new("xdg-open");
        web.arg("http://localhost:11987/");
        web
    } else {
        return Err("Install CoolerControl to edit fan curves on supported devices".into());
    };
    let mut child =
        command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("CoolerControl: {e}"))?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_only_duty_channels_and_valid_readings() {
        let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos();
        let root = std::env::temp_dir().join(format!("den-fans-{}-{now}", std::process::id()));
        assert!(sensors(&root).fans.is_empty());
        fs::create_dir(&root).unwrap();
        let chip = root.join("hwmon2");
        fs::create_dir(&chip).unwrap();
        for (name, value) in [
            ("name", "hp\n"),
            ("fan1_input", "2500\n"),
            ("fan1_label", "CPU\n"),
            ("fan2_input", "0"),
            ("fan3_input", "invalid"),
            ("fan4_input", "-1"),
            ("fan5_input", "22"),
            ("fan5_fault", "1"),
            ("fan6_input", "12"),
            ("fan6_enable", "0"),
            ("fan12_input", "1500"),
            ("pwm1_enable", "2"),
            ("pwm1_mode", "1"),
            ("fan01_input", "1500"),
            ("pwm+1", "255"),
            ("pwm0", "255"),
        ] {
            fs::write(chip.join(name), value).unwrap();
        }
        let s = sensors(&root);
        assert_eq!(s.pwm_channels, 0);
        let readings: Vec<_> = s.fans.iter().map(|f| (f.name.as_str(), f.rpm)).collect();
        assert_eq!(readings, [("hp · CPU", 2500), ("hp · Fan 2", 0), ("hp · Fan 12", 1500)]);
        fs::write(chip.join("pwm12"), "100").unwrap();
        assert_eq!(sensors(&root).pwm_channels, 1);
        fs::create_dir_all(chip.join("device/power")).unwrap();
        fs::write(chip.join("device/power/runtime_status"), "suspended\n").unwrap();
        assert!(sensors(&root).fans.is_empty());
        let cpu = root.join("hwmon3");
        fs::create_dir(&cpu).unwrap();
        for (name, value) in
            [("name", "k10temp"), ("temp1_label", "Tctl"), ("temp1_input", "76000"), ("temp2_label", "Tdie"), ("temp2_input", "66000")]
        {
            fs::write(cpu.join(name), value).unwrap();
        }
        assert_eq!(package_temp(&root), Some(66.0));
        fs::remove_dir_all(root).unwrap();
    }
}
