//! Everything the visuals show, as one line of JSON for each look: all from
//! /proc and /sys, and from the NVIDIA tool only while that card is awake
//! anyway.

use crate::machine::{Live, Watcher};
use serde::Serialize;
use std::collections::HashMap;
use std::fs::{read_dir, read_to_string};
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

fn text(p: impl AsRef<Path>) -> String {
    read_to_string(p).unwrap_or_default().trim().to_owned()
}

fn number(p: impl AsRef<Path>) -> Option<f64> {
    text(p).parse().ok()
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Gpu {
    /// Which card the numbers are of.
    pub name: String,
    pub load: f64,
    pub memory: f64,
    pub heat: f64,
    pub watts: f64,
    /// The large card may be asleep.
    pub awake: bool,
}

#[derive(Clone, Debug, Serialize)]
pub struct Task {
    pub name: String,
    /// 1 is one core.
    pub cpu: f64,
    pub memory: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Hash, Serialize)]
pub struct Link {
    pub to: String,
    pub what: String,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Reading {
    #[serde(flatten)]
    pub all: Live,
    pub cores: Vec<f64>,
    /// GHz.
    pub speed: f64,
    pub swap: f64,
    /// Bytes per second.
    pub read: f64,
    pub write: f64,
    pub gpu: Gpu,
    /// Turns per minute.
    pub fans: Vec<f64>,
    pub disk_heat: f64,
    /// What the battery gives or takes, and the seconds until it is empty or full.
    pub watts: f64,
    pub left: u64,
    pub health: f64,
    pub load: f64,
    pub tasks: usize,
    pub top: Vec<Task>,
    pub links: Vec<Link>,
}

/// Idle and total time of every core.
pub(crate) fn cores(stat: &str) -> Vec<(u64, u64)> {
    let one = |l: &str| {
        let v: Vec<u64> = l.split_whitespace().skip(1).take(8).filter_map(|n| n.parse().ok()).collect();
        (v.len() == 8).then(|| (v[3] + v[4], v.iter().sum()))
    };
    stat.lines().skip(1).take_while(|l| l.starts_with("cpu")).filter_map(one).collect()
}

/// Bytes read and written by whole disks.
fn disks(stats: &str, whole: impl Fn(&str) -> bool) -> (u64, u64) {
    stats.lines().map(|l| l.split_whitespace().collect::<Vec<_>>()).filter(|f| f.len() > 9 && whole(f[2])).fold((0, 0), |(r, w), f| {
        let bytes = |i: usize| f[i].parse::<u64>().unwrap_or(0) * 512;
        (r + bytes(5), w + bytes(9))
    })
}

/// "0100007F:1F90" as an address and a port.
fn address(hex: &str) -> Option<(std::net::IpAddr, u16)> {
    let (ip, port) = hex.split_once(':')?;
    let port = u16::from_str_radix(port, 16).ok()?;
    let word = |i: usize| u32::from_str_radix(ip.get(i * 8..i * 8 + 8)?, 16).ok().map(u32::to_le_bytes);
    let ip = if ip.len() == 8 {
        std::net::IpAddr::from(word(0)?)
    } else {
        let mut all = [0u8; 16];
        for i in 0..4 {
            all[i * 4..i * 4 + 4].copy_from_slice(&word(i)?);
        }
        let v6 = std::net::Ipv6Addr::from(all);
        v6.to_ipv4_mapped().map_or(v6.into(), Into::into)
    };
    Some((ip, port))
}

fn service(port: u16) -> String {
    match port {
        443 => "https".into(),
        80 => "http".into(),
        22 => "ssh".into(),
        53 | 853 => "dns".into(),
        993 | 143 | 465 | 587 => "mail".into(),
        5222 | 5228 => "push".into(),
        p => format!("port {p}"),
    }
}

/// Open connections to other computers.
fn links(table: &str) -> Vec<Link> {
    let open = |l: &str| {
        let f: Vec<&str> = l.split_whitespace().collect();
        let (ip, port) = address(f.get(2)?).filter(|_| f.get(3) == Some(&"01"))?;
        (!ip.is_loopback()).then(|| Link { to: ip.to_string(), what: service(port) })
    };
    table.lines().skip(1).filter_map(open).collect()
}

/// Name, ticks of processor time and pages of memory, from /proc/N/stat.
fn task(stat: &str) -> Option<(String, u64, u64)> {
    let (a, b) = (stat.find('(')?, stat.rfind(')')?);
    let f: Vec<&str> = stat[b + 1..].split_whitespace().collect();
    Some((stat[a + 1..b].to_owned(), f.get(11)?.parse::<u64>().ok()? + f.get(12)?.parse::<u64>().ok()?, f.get(21)?.parse().ok()?))
}

/// The NVIDIA tool, kept running: starting it each time costs far more.
struct Nvidia {
    child: Child,
    last: Arc<Mutex<Option<Gpu>>>,
}

fn nvidia_line(l: &str) -> Option<Gpu> {
    let f: Vec<&str> = l.split(',').map(str::trim).collect();
    let n = |i: usize| f.get(i).and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0);
    (f.len() >= 6).then(|| Gpu { name: f[0].trim_start_matches("NVIDIA GeForce ").into(), load: n(1) / 100.0, memory: n(2) / n(3).max(1.0), heat: n(4), watts: n(5), awake: true })
}

impl Nvidia {
    fn start() -> Option<Self> {
        let mut child = Command::new("nvidia-smi")
            .args(["--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw", "--format=csv,noheader,nounits", "-l", "2"])
            .stdout(Stdio::piped()).stderr(Stdio::null()).stdin(Stdio::null()).spawn().ok()?;
        let out = child.stdout.take()?;
        let last = Arc::<Mutex<Option<Gpu>>>::default();
        let to = last.clone();
        std::thread::spawn(move || {
            for l in BufReader::new(out).lines().map_while(Result::ok) {
                *to.lock().expect("never poisoned") = nvidia_line(&l);
            }
        });
        Some(Self { child, last })
    }
}

impl Drop for Nvidia {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

struct Before {
    at: Instant,
    cores: Vec<(u64, u64)>,
    disks: (u64, u64),
    tasks: HashMap<u32, u64>,
}

pub struct Eye {
    watcher: Watcher,
    before: Option<Before>,
    nvidia: Option<Nvidia>,
    /// The sensors, found once.
    fans: Vec<PathBuf>,
    drive: Option<PathBuf>,
    small: Option<PathBuf>,
    large: Option<PathBuf>,
    top: Vec<Task>,
    count: usize,
    turn: usize,
}

fn entries(p: &str) -> Vec<PathBuf> {
    let mut all: Vec<_> = read_dir(p).into_iter().flatten().flatten().map(|e| e.path()).collect();
    all.sort();
    all
}

/// Whether a screen hangs on this card. It then never sleeps, and asking it
/// how it is does not keep it awake.
fn has_screen(card: &Path) -> bool {
    let name = card.file_name().unwrap_or_default().to_string_lossy().into_owned();
    entries("/sys/class/drm").iter().any(|p| p.file_name().is_some_and(|f| f.to_string_lossy().starts_with(&format!("{name}-"))) && text(p.join("status")) == "connected")
}

impl Eye {
    pub fn open() -> Self {
        let sensors = entries("/sys/class/hwmon");
        let fans = sensors.iter().flat_map(|h| (1..5).map(|i| h.join(format!("fan{i}_input")))).filter(|p| p.is_file()).collect();
        let cards: Vec<PathBuf> = entries("/sys/class/drm").into_iter().filter(|p| p.file_name().is_some_and(|f| f.to_string_lossy().strip_prefix("card").is_some_and(|n| n.bytes().all(|b| b.is_ascii_digit())))).collect();
        let of = |maker: &str| cards.iter().find(|c| text(c.join("device/vendor")) == maker).cloned();
        Self {
            watcher: Watcher::default(), before: None, nvidia: None, fans,
            drive: sensors.iter().find(|h| text(h.join("name")) == "nvme").map(|h| h.join("temp1_input")),
            small: of("0x8086"), large: of("0x10de"), top: vec![], count: 0, turn: 0,
        }
    }

    /// Only the graphics card. One that sleeps is not woken for this.
    pub fn gpu(&mut self) -> Gpu {
        let awake = self.large.as_ref().is_some_and(|c| text(c.join("device/power/runtime_status")) == "active");
        let ask = awake && self.large.as_ref().is_some_and(|c| has_screen(c));
        if !ask {
            self.nvidia = None;
        } else if self.nvidia.is_none() {
            self.nvidia = Nvidia::start();
        }
        if let Some(g) = self.nvidia.as_ref().and_then(|n| n.last.lock().expect("never poisoned").clone()) {
            return g;
        }
        // The small one does not tell its load without rights, but its speed.
        let clock = |f: &str| self.small.as_ref().and_then(|c| number(c.join("gt/gt0").join(f)));
        let load = clock("rps_act_freq_mhz").zip(clock("rps_RP0_freq_mhz")).map_or(0.0, |(a, m)| a / m.max(1.0));
        Gpu { name: if self.small.is_some() { "Intel".into() } else { String::new() }, load, awake, ..Gpu::default() }
    }

    fn tasks(&mut self, seconds: f64) -> HashMap<u32, u64> {
        let old = self.before.as_ref().map(|b| &b.tasks);
        let mut now = HashMap::new();
        let mut all: HashMap<String, Task> = HashMap::new();
        for p in read_dir("/proc").into_iter().flatten().flatten() {
            let Some(pid) = p.file_name().to_str().and_then(|n| n.parse::<u32>().ok()) else { continue };
            let Some((name, ticks, pages)) = task(&text(p.path().join("stat"))) else { continue };
            now.insert(pid, ticks);
            // The same program several times counts as one.
            let one = all.entry(name.clone()).or_insert(Task { name, cpu: 0.0, memory: 0 });
            one.memory += pages * 4096;
            one.cpu += old.and_then(|o| o.get(&pid)).map_or(0.0, |o| ticks.saturating_sub(*o) as f64 / 100.0 / seconds);
        }
        self.count = now.len();
        self.top = all.into_values().collect();
        self.top.sort_by(|a, b| b.cpu.total_cmp(&a.cpu).then(b.memory.cmp(&a.memory)));
        self.top.truncate(8);
        now
    }

    pub fn look(&mut self) -> Reading {
        let mut r = Reading { all: self.watcher.look(), gpu: self.gpu(), ..Reading::default() };
        let at = Instant::now();
        let seconds = self.before.as_ref().map_or(1.0, |b| b.at.elapsed().as_secs_f64().max(0.05));
        let cores = cores(&text("/proc/stat"));
        let disks = disks(&text("/proc/diskstats"), |n| Path::new("/sys/block").join(n).join("device").exists());
        if let Some(b) = &self.before {
            r.cores = cores.iter().zip(&b.cores).map(|(n, o)| 1.0 - n.0.saturating_sub(o.0) as f64 / n.1.saturating_sub(o.1).max(1) as f64).map(|v| (v * 1e3).round() / 1e3).collect();
            (r.read, r.write) = (disks.0.saturating_sub(b.disks.0) as f64 / seconds, disks.1.saturating_sub(b.disks.1) as f64 / seconds);
        }
        // Going through all programs is the costly part.
        self.turn += 1;
        if self.turn % 2 == 1 || self.before.is_none() {
            let since = if self.turn > 1 { seconds * 2.0 } else { seconds };
            let tasks = self.tasks(since);
            self.before = Some(Before { at, cores, disks, tasks });
        } else if let Some(b) = &mut self.before {
            (b.at, b.cores, b.disks) = (at, cores, disks);
        }
        (r.top, r.tasks) = (self.top.clone(), self.count);
        let info = text("/proc/cpuinfo");
        r.speed = info.lines().filter(|l| l.starts_with("cpu MHz")).filter_map(|l| l.split(':').nth(1)?.trim().parse::<f64>().ok()).fold(0.0, f64::max) / 1000.0;
        let memory = text("/proc/meminfo");
        let kb = |k: &str| memory.lines().find_map(|l| l.strip_prefix(k)?.split_whitespace().next()?.parse::<f64>().ok()).unwrap_or(0.0);
        r.swap = 1.0 - kb("SwapFree:") / kb("SwapTotal:").max(1.0);
        if kb("SwapTotal:") == 0.0 {
            r.swap = 0.0;
        }
        r.fans = self.fans.iter().filter_map(number).collect();
        r.disk_heat = self.drive.as_ref().and_then(number).unwrap_or(0.0) / 1000.0;
        let place = crate::machine::battery().unwrap_or_default();
        let bat = |f: &str| number(place.join(f)).unwrap_or(0.0) / 1e6;
        r.watts = bat("power_now");
        r.health = bat("energy_full") / bat("energy_full_design").max(0.001);
        let missing = if r.all.charging { bat("energy_full") - bat("energy_now") } else { bat("energy_now") };
        r.left = if r.watts > 0.2 { (missing / r.watts * 3600.0) as u64 } else { 0 };
        r.load = text("/proc/loadavg").split(' ').next().and_then(|n| n.parse().ok()).unwrap_or(0.0);
        r.links = links(&text("/proc/net/tcp"));
        r.links.extend(links(&text("/proc/net/tcp6")));
        r.links.sort_by(|a, b| (&a.to, &a.what).cmp(&(&b.to, &b.what)));
        r.links.dedup();
        r.links.truncate(48);
        r
    }
}

/// One line after the other until nobody listens any more.
pub fn stream(pause: f64) -> Result<(), String> {
    let mut eye = Eye::open();
    eye.look();
    std::thread::sleep(Duration::from_millis(250));
    loop {
        let line = serde_json::to_string(&eye.look()).map_err(|e| e.to_string())?;
        let mut out = std::io::stdout().lock();
        if writeln!(out, "{line}").and_then(|()| out.flush()).is_err() {
            return Ok(());
        }
        drop(out);
        std::thread::sleep(Duration::from_secs_f64(pause.clamp(0.25, 60.0)));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_tables() {
        assert_eq!(cores("cpu 1 1 1 1 1 1 1 1\ncpu0 10 0 10 70 10 0 0 0 0 0\ncpu1 0 0 0 5 0 0 0 0 0 0\nintr 1"), [(80, 100), (5, 5)]);
        assert_eq!(disks("259 0 nvme0n1 1 0 4 0 1 0 6 0 0 0 0\n259 1 nvme0n1p1 1 0 4 0 1 0 6 0 0 0 0", |n| n == "nvme0n1"), (2048, 3072));
        assert_eq!(task("12 (a (b) c) S 1 2 3 4 5 6 7 8 9 10 30 12 0 0 20 0 1 0 5 900 77 1"), Some(("a (b) c".into(), 42, 77)));
        assert_eq!(nvidia_line("NVIDIA GeForce RTX 3050, 25, 1024, 4096, 50, 12.5").map(|g| (g.name, g.load, g.memory)), Some(("RTX 3050".into(), 0.25, 0.25)));
    }

    #[test]
    fn reads_connections() {
        let t = "  sl  local rem st\n 0: 0100007F:1F90 0100007F:0050 01 x\n 1: 0A00000A:9999 08080808:01BB 01 x\n 2: 0A00000A:9999 08080808:01BB 06 x";
        assert_eq!(links(t), [Link { to: "8.8.8.8".into(), what: "https".into() }]);
        assert_eq!(address("0000000000000000FFFF000008080808:0016").map(|a| a.0.to_string()), Some("8.8.8.8".into()));
    }
}
