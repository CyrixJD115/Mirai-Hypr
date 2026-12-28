//! Skulk's window. The engine is skulkd; this connects to it, starts it when
//! it is not there, and hands what it says to QML.
mod qt;
use serde_json::{Value, json};
use std::{
    env, fs,
    io::{BufRead, BufReader, Write},
    path::PathBuf,
    process::ExitCode,
    sync::{Mutex, mpsc},
    time::Duration,
};

const HELP: &str = "Skulk: a live globe of your connections and of the net itself.

  skulk [--find TEXT]      open the window, and look for a place, name or address

For tests: --capture FILE.png --wait MS --script JS --size WxH
In a terminal: skulkd help";

static SEND: Mutex<Option<mpsc::Sender<String>>> = Mutex::new(None);

pub fn say(line: &str) {
    if let Some(s) = &*SEND.lock().unwrap() {
        let _ = s.send(line.to_owned());
    }
}
/// The window is ready to listen.
pub fn begin() {
    let (tx, rx) = mpsc::channel::<String>();
    if SEND.lock().unwrap().replace(tx).is_some() {
        return;
    }
    std::thread::spawn(move || {
        loop {
            match skulk_core::hub::connect().and_then(|s| Ok((s.try_clone()?, s))) {
                Err(e) => qt::deliver(&json!({"on": "gone", "why": e.to_string()}).to_string()),
                Ok((mut to, from)) => {
                    while rx.try_recv().is_ok() {} // questions to an engine that is gone
                    let reader = std::thread::spawn(move || {
                        qt::deliver("{\"on\":\"hello\"}");
                        for line in BufReader::new(from).lines().map_while(Result::ok) {
                            qt::deliver(&line);
                        }
                    });
                    while !reader.is_finished() {
                        if let Ok(line) = rx.recv_timeout(Duration::from_millis(400)) && writeln!(to, "{line}").is_err() {
                            break;
                        }
                    }
                    let _ = to.shutdown(std::net::Shutdown::Both);
                    let _ = reader.join();
                    qt::deliver("{\"on\":\"gone\",\"why\":\"The engine has stopped.\"}");
                }
            }
            std::thread::sleep(Duration::from_secs(2));
        }
    });
    std::thread::spawn(|| {
        let mut was = Value::Null;
        loop {
            let now = look();
            if now != was {
                qt::deliver(&now.to_string());
                was = now;
            }
            std::thread::sleep(Duration::from_secs(2));
        }
    });
}

#[path = "../../fyzen-explorer/assets/themes/palettes.rs"]
mod palettes;

/// Den's theme and its limits for movement.
fn look() -> Value {
    let base = env::var_os("XDG_CONFIG_HOME").map(PathBuf::from).filter(|p| p.is_absolute()).unwrap_or_else(|| PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".config")).join("furarchy");
    let read = |p: PathBuf| fs::read(p).ok().and_then(|b| serde_json::from_slice::<Value>(&b).ok()).unwrap_or_default();
    let set = read(base.join("hypr-shell.json"));
    let name = set["theme"].as_str().filter(|s| !s.is_empty() && !s.starts_with('.') && !s.contains(['/', '\0'])).unwrap_or(palettes::DEFAULT);
    let local = fs::read_to_string(base.join("themes").join(name).join("colors.toml")).ok();
    let t = palettes::palette(name, local.as_deref());
    let color = |key: &str, or: &str| {
        t.get(key).and_then(toml::Value::as_str).filter(|s| s.strip_prefix('#').is_some_and(|h| matches!(h.len(), 6 | 8) && h.bytes().all(|b| b.is_ascii_hexdigit()))).unwrap_or(or).to_owned()
    };
    let tuned = env::var_os("XDG_RUNTIME_DIR").map(|d| read(PathBuf::from(d).join("furarchy/tuner.json"))).unwrap_or_default();
    let number = |k: &str, or: f64| set[k].as_f64().unwrap_or(or);
    let most = if set["tuner"] != false && set["tunerApps"] != "never" { tuned["app_fps"].as_f64().unwrap_or(240.) } else { 240. };
    let fps = number("appFps", 60.).min(number("fpsLimit", 240.)).min(most).clamp(0., 240.);
    json!({"on": "look", "fps": if set["motion"] == false { 0. } else { fps }, "glow": number("holoGlow", 1.).clamp(0., 2.), "line": number("holoLine", 1.).clamp(0., 3.), "heavy": set["holoFrame"] == "heavy",
        "accent": color("accent", "#00E0F0"), "second": color("blue", "#60A8F0"), "warm": color("orange", "#E08A3C"), "danger": color("red", "#F06A98"), "good": color("green", "#00D8A8"),
        "bg": color("background", "#081020"), "ink": color("darker_background", "#000010"), "fg": color("foreground", "#E8F4FC"), "dim": color("dark_foreground", "#7E9ABC")})
}

fn main() -> ExitCode {
    let mut o = json!({"wait": 6000});
    let mut args = env::args().skip(1);
    while let Some(a) = args.next() {
        let key = match &a[..] {
            "--capture" => "capture", "--script" => "script", "--find" => "find", "--size" => "size", "--wait" => "wait",
            _ => {
                println!("{HELP}");
                return ExitCode::from(if a == "--help" || a == "-h" { 0 } else { 2 });
            }
        };
        let Some(v) = args.next() else { eprintln!("{a} needs a value"); return ExitCode::from(2) };
        o[key] = if key == "wait" { json!(v.parse::<u32>().unwrap_or(6000)) } else { json!(v) };
    }
    ExitCode::from(qt::launch(&o.to_string()).clamp(0, 255) as u8)
}
