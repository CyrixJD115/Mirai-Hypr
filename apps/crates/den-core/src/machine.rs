//! Facts and live readings of this computer, all from /proc and /sys.

use serde::Serialize;
use std::fs::read_to_string;
use std::path::Path;
use std::process::Command;
use std::time::Instant;

fn line(path: &str) -> String {
    read_to_string(path).unwrap_or_default().trim().to_owned()
}

fn field(text: &str, key: &str, sep: char) -> Option<String> {
    text.lines().find_map(|l| l.split_once(sep).filter(|(k, _)| k.trim() == key).map(|(_, v)| v.trim().trim_matches('"').to_owned()))
}

fn output(program: &str, args: &[&str]) -> String {
    Command::new(program).args(args).output().map(|o| String::from_utf8_lossy(&o.stdout).into_owned()).unwrap_or_default()
}

/// Things that don't change while we look.
#[derive(Clone, Debug, Serialize)]
pub struct Facts {
    pub user: String,
    pub host: String,
    pub model: String,
    pub system: String,
    pub kernel: String,
    pub desktop: String,
    pub cpu: String,
    pub cores: usize,
    pub gpus: Vec<String>,
    pub screens: Vec<String>,
    pub packages: usize,
}

fn gpus() -> Vec<String> {
    // "00:02.0 "VGA compatible controller" "Intel Corporation" "Alder Lake-P … [UHD Graphics]" …
    let named = |l: &str| {
        let part: Vec<&str> = l.split('"').skip(1).step_by(2).collect();
        let (kind, maker, name) = (*part.first()?, *part.get(1)?, *part.get(2)?);
        let short = name.rsplit_once('[').map_or(name, |(_, n)| n.trim_end_matches(']'));
        ["VGA", "3D", "Display"].iter().any(|k| kind.starts_with(k)).then(|| format!("{} {short}", maker.split_whitespace().next().unwrap_or_default()))
    };
    output("lspci", &["-mm"]).lines().filter_map(named).collect()
}

fn screens() -> Vec<String> {
    let all: serde_json::Value = serde_json::from_str(&output("hyprctl", &["monitors", "-j"])).unwrap_or_default();
    let show = |m: &serde_json::Value| Some(format!("{} {}x{} {:.0} Hz", m["name"].as_str()?, m["width"], m["height"], m["refreshRate"].as_f64()?));
    all.as_array().into_iter().flatten().filter_map(show).collect()
}

pub fn facts() -> Facts {
    let os = line("/etc/os-release");
    let cpu = line("/proc/cpuinfo");
    let hyprland = output("hyprctl", &["version", "-j"]);
    let version = serde_json::from_str::<serde_json::Value>(&hyprland).ok().and_then(|v| Some(v["version"].as_str()?.to_owned()));
    Facts {
        user: std::env::var("USER").unwrap_or_default(),
        host: line("/etc/hostname"),
        model: line("/sys/class/dmi/id/product_name"),
        system: field(&os, "PRETTY_NAME", '=').unwrap_or_default(),
        kernel: line("/proc/sys/kernel/osrelease"),
        desktop: version.map(|v| format!("Hyprland {v}")).unwrap_or_default(),
        cpu: field(&cpu, "model name", ':').unwrap_or_default(),
        cores: std::thread::available_parallelism().map_or(0, usize::from),
        gpus: gpus(),
        screens: screens(),
        packages: std::fs::read_dir("/var/lib/pacman/local").map_or(0, |d| d.flatten().filter(|e| e.path().is_dir()).count()),
    }
}

/// Readings from 0 to 1 unless they say otherwise.
#[derive(Clone, PartialEq, Debug, Default, Serialize)]
pub struct Live {
    pub cpu: f64,
    /// Degrees Celsius; 0 when unknown.
    pub heat: f64,
    pub memory: f64,
    pub memory_used: u64,
    pub memory_total: u64,
    pub disk: f64,
    pub disk_free: u64,
    /// Bytes per second.
    pub down: f64,
    pub up: f64,
    pub battery: Option<f64>,
    pub charging: bool,
    pub uptime: u64,
}

/// Rates need two looks, so keep one of these.
#[derive(Default)]
pub struct Watcher {
    cpu: Option<(u64, u64)>,
    net: Option<(Instant, u64, u64)>,
}

fn cpu_times(stat: &str) -> Option<(u64, u64)> {
    let v: Vec<u64> = stat.lines().next()?.split_whitespace().skip(1).take(8).filter_map(|n| n.parse().ok()).collect();
    (v.len() == 8).then(|| (v[3] + v[4], v.iter().sum()))
}

/// Received and sent, over real devices only: a VPN's bytes would count twice.
fn net_bytes(dev: &str, real: impl Fn(&str) -> bool) -> (u64, u64) {
    let rows = dev.lines().filter_map(|l| l.split_once(':')).filter(|(n, _)| real(n.trim()));
    rows.fold((0, 0), |(d, u), (_, v)| {
        let v: Vec<u64> = v.split_whitespace().filter_map(|n| n.parse().ok()).collect();
        (d + v.first().unwrap_or(&0), u + v.get(8).unwrap_or(&0))
    })
}

/// Of the processor, in degrees Celsius; 0 when unknown.
pub fn heat() -> f64 {
    let zones = std::fs::read_dir("/sys/class/thermal").into_iter().flatten().flatten().map(|e| e.path());
    let cpu = zones.filter(|p| ["x86_pkg_temp", "k10temp", "cpu"].contains(&line(&p.join("type").to_string_lossy()).as_str()));
    cpu.filter_map(|p| line(&p.join("temp").to_string_lossy()).parse::<f64>().ok()).fold(0.0, f64::max) / 1000.0
}

fn disk(path: &str) -> Option<(u64, u64)> {
    let text = output("df", &["-B1", "--output=size,avail", path]);
    let mut n = text.lines().nth(1)?.split_whitespace().filter_map(|n| n.parse().ok());
    Some((n.next()?, n.next()?))
}

impl Watcher {
    /// Only the processor: 0 to 1 since the last look, and 0 at the first.
    pub fn cpu(&mut self) -> f64 {
        let now = cpu_times(&line("/proc/stat"));
        let busy = match (self.cpu, now) {
            (Some((i0, t0)), Some((i1, t1))) => 1.0 - i1.saturating_sub(i0) as f64 / t1.saturating_sub(t0).max(1) as f64,
            _ => 0.0,
        };
        self.cpu = now;
        busy
    }

    pub fn look(&mut self) -> Live {
        let mut l = Live { heat: heat(), cpu: self.cpu(), ..Live::default() };
        let mem = line("/proc/meminfo");
        let kb = |k| field(&mem, k, ':').and_then(|v| v.split_whitespace().next()?.parse::<u64>().ok()).unwrap_or(0) * 1024;
        l.memory_total = kb("MemTotal");
        l.memory_used = l.memory_total.saturating_sub(kb("MemAvailable"));
        l.memory = l.memory_used as f64 / l.memory_total.max(1) as f64;
        let (down, up) = net_bytes(&line("/proc/net/dev"), |n| Path::new("/sys/class/net").join(n).join("device").exists());
        if let Some((then, d, u)) = self.net {
            let s = then.elapsed().as_secs_f64().max(0.05);
            (l.down, l.up) = (down.saturating_sub(d) as f64 / s, up.saturating_sub(u) as f64 / s);
        }
        self.net = Some((Instant::now(), down, up));
        if let Some((size, free)) = disk("/") {
            (l.disk, l.disk_free) = (1.0 - free as f64 / size.max(1) as f64, free);
        }
        l.battery = line("/sys/class/power_supply/BAT0/capacity").parse::<f64>().ok().map(|p| p / 100.0);
        l.charging = line("/sys/class/power_supply/BAT0/status") != "Discharging";
        l.uptime = line("/proc/uptime").split('.').next().and_then(|s| s.parse().ok()).unwrap_or(0);
        l
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_kernels_tables() {
        assert_eq!(cpu_times("cpu  10 0 10 70 10 0 0 0 0 0\ncpu0 1"), Some((80, 100)));
        assert_eq!(cpu_times("nonsense"), None);
        let dev = "Inter-| x\n face |bytes\n lo: 9 0 0 0 0 0 0 0 9 0\n wlan0: 100 1 0 0 0 0 0 0 50 1\n tun0: 7 0 0 0 0 0 0 0 7 0\n";
        assert_eq!(net_bytes(dev, |n| n == "wlan0"), (100, 50));
    }

    #[test]
    fn looks_at_this_computer() {
        let mut w = Watcher::default();
        w.look();
        std::thread::sleep(std::time::Duration::from_millis(120));
        let l = w.look();
        assert!((0.0..=1.0).contains(&l.cpu) && l.memory > 0.0 && l.memory < 1.0 && l.uptime > 0, "{l:?}");
    }
}
