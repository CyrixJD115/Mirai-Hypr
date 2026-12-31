//! Facts and live readings of this computer, all from /proc and /sys.

use serde::Serialize;
use std::fs::read_to_string;
use std::path::{Path, PathBuf};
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

impl Live {
    /// Traffic from 0 to 1, on a curve, so that a little shows beside a lot.
    pub fn traffic(&self) -> f64 {
        (((self.down + self.up) / 1e3 + 1.0).log10() / 5.0).clamp(0.0, 1.0)
    }
}

pub fn bytes(n: u64) -> String {
    let n = n as f64 / (1u64 << 30) as f64;
    if n >= 1024.0 { format!("{:.1} TiB", n / 1024.0) } else if n >= 64.0 { format!("{n:.0} GiB") } else { format!("{n:.1} GiB") }
}

pub fn rate(n: f64) -> String {
    if n >= 1e6 { format!("{:.1} MB/s", n / 1e6) } else { format!("{:.0} kB/s", n / 1e3) }
}

pub fn span(s: u64) -> String {
    let (d, h, m) = (s / 86400, s / 3600 % 24, s / 60 % 60);
    if d > 0 { format!("{d}d {h}h {m}m") } else if h > 0 { format!("{h}h {m}m") } else { format!("{m}m") }
}

/// Without the maker's marketing.
fn plain(cpu: &str) -> String {
    let words = cpu.replace("(R)", "").replace("(TM)", "");
    let skip = |w: &&str| !["Gen", "CPU", "Processor"].contains(w) && !(w.ends_with("th") && w.starts_with(|c: char| c.is_ascii_digit()));
    words.split('@').next().unwrap_or_default().split_whitespace().filter(skip).collect::<Vec<_>>().join(" ")
}

impl Facts {
    /// Line by line, without what is not known. More of the same kind has no name again.
    pub fn lines(&self) -> Vec<(&'static str, String)> {
        let mut all = vec![
            ("Machine", self.model.clone()),
            ("System", self.system.clone()),
            ("Kernel", self.kernel.clone()),
            ("Desktop", self.desktop.clone()),
            ("Processor", format!("{} · {} threads", plain(&self.cpu), self.cores)),
        ];
        let named = |name, of: &[String]| of.iter().enumerate().map(|(i, v)| (if i == 0 { name } else { "" }, v.clone())).collect::<Vec<_>>();
        all.extend(named("Graphics", &self.gpus));
        all.extend(named("Screens", &self.screens));
        all.push(("Packages", if self.packages == 0 { String::new() } else { self.packages.to_string() }));
        all.retain(|(_, v)| !v.is_empty());
        all
    }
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

/// Size and what is free for us, asked of the kernel: every two seconds is too
/// often to start a program for it.
fn disk(path: &std::ffi::CStr) -> Option<(u64, u64)> {
    // SAFETY: plain numbers, for which nothing but zeros is fine.
    let mut s: libc::statvfs = unsafe { std::mem::zeroed() };
    // SAFETY: the path ends with a zero, and `s` outlives the call.
    (unsafe { libc::statvfs(path.as_ptr(), &mut s) } == 0).then(|| (s.f_blocks as u64 * s.f_frsize as u64, s.f_bavail as u64 * s.f_frsize as u64))
}

/// The first one there is. Some computers call it BAT1. A test has a folder of its own.
pub fn battery() -> Option<PathBuf> {
    let from = std::env::var_os("FURARCHY_POWER_SUPPLY").map_or_else(|| "/sys/class/power_supply".into(), PathBuf::from);
    let mut all: Vec<_> = std::fs::read_dir(from).ok()?.flatten().map(|e| e.path()).filter(|p| p.file_name().is_some_and(|n| n.as_encoded_bytes().starts_with(b"BAT"))).collect();
    all.sort();
    all.into_iter().next()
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
        if let Some((size, free)) = disk(c"/") {
            (l.disk, l.disk_free) = (1.0 - free as f64 / size.max(1) as f64, free);
        }
        if let Some(b) = battery() {
            l.battery = line(&b.join("capacity").to_string_lossy()).parse::<f64>().ok().map(|p| p / 100.0);
            l.charging = line(&b.join("status").to_string_lossy()) != "Discharging";
        }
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
    fn words() {
        assert_eq!(plain("12th Gen Intel(R) Core(TM) i5-12450H"), "Intel Core i5-12450H");
        assert_eq!(plain("AMD Ryzen 9 7940HS w/ Radeon 780M Graphics"), "AMD Ryzen 9 7940HS w/ Radeon 780M Graphics");
        assert_eq!((span(59), span(3700), span(90061)), ("0m".into(), "1h 1m".into(), "1d 1h 1m".into()));
        assert_eq!((bytes(1 << 30), bytes(1 << 41)), ("1.0 GiB".into(), "2.0 TiB".into()));
        assert_eq!((rate(2_500.0), rate(3_240_000.0)), ("2 kB/s".into(), "3.2 MB/s".into()));
    }

    #[test]
    fn says_only_what_is_known() {
        let f = Facts { user: "fox".into(), host: "den".into(), model: String::new(), system: "Arch Linux".into(), kernel: "7.1".into(), desktop: String::new(), cpu: "X".into(), cores: 4, gpus: vec!["A".into(), "B".into()], screens: vec![], packages: 0 };
        assert_eq!(f.lines(), [("System", "Arch Linux".into()), ("Kernel", "7.1".into()), ("Processor", "X · 4 threads".into()), ("Graphics", "A".into()), ("", "B".into())]);
    }

    #[test]
    fn little_traffic_shows() {
        let l = |down| Live { down, ..Live::default() }.traffic();
        assert!(l(0.0) == 0.0 && l(5e3) > 0.1 && l(1e6) > l(1e5) && l(1e12) == 1.0);
    }

    #[test]
    fn looks_at_this_computer() {
        let mut w = Watcher::default();
        w.look();
        std::thread::sleep(std::time::Duration::from_millis(120));
        let l = w.look();
        assert!(l.disk > 0.0 && l.disk < 1.0 && l.disk_free > 0, "{l:?}");
        assert!((0.0..=1.0).contains(&l.cpu) && l.memory > 0.0 && l.memory < 1.0 && l.uptime > 0, "{l:?}");
    }
}
