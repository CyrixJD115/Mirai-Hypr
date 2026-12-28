//! Temporary power policies for `den watch`. The helper's stdin is a pipe owned
//! by Den. It reaches EOF even if the watcher crashes or is killed.

use crate::system::ask;
use serde::Serialize;
use serde_json::Value;
use std::io::{BufRead, BufReader};
use std::os::fd::OwnedFd;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};

#[derive(Default, Serialize, Clone, Debug)]
pub struct Status {
    pub current: Option<String>,
    pub available: Vec<String>,
}

pub fn status() -> Status {
    // Get both properties in a single call, without starting a Python interpreter
    // for every refresh. Older daemons use a different bus name.
    const SERVICE: &str = "org.freedesktop.UPower.PowerProfiles";
    let args = [
        "--system",
        "--timeout=2s",
        "--json=short",
        "call",
        SERVICE,
        "/org/freedesktop/UPower/PowerProfiles",
        "org.freedesktop.DBus.Properties",
        "GetAll",
        "s",
        SERVICE,
    ];
    if let Some(v) = ask("busctl", &args).ok().and_then(|s| serde_json::from_str::<Value>(&s).ok()) {
        let props = &v["data"][0];
        let current = props["ActiveProfile"]["data"].as_str().map(String::from);
        let available = props["Profiles"]["data"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|p| p["Profile"]["data"].as_str().map(String::from))
            .collect();
        return Status { current, available };
    }
    parse_list(&ask("timeout", &["2", "powerprofilesctl", "list"]).unwrap_or_default())
}

fn parse_list(list: &str) -> Status {
    let mut out = Status::default();
    for line in list.lines() {
        let line = line.trim();
        let name = line.trim_start_matches('*').trim().trim_end_matches(':');
        if matches!(name, "power-saver" | "balanced" | "performance") {
            out.available.push(name.to_owned());
            if line.starts_with('*') {
                out.current = Some(name.to_owned());
            }
        }
    }
    out
}

// power-profiles-daemon can only hold performance and power-saver. For balanced,
// avoid displacing other applications' holds. Restore only if the user or a
// different application hasn't changed the policy in the meantime.
const BALANCED: &str = r#"
ctl() { timeout 2 "$program" "$@"; }
free() { holds=$(ctl list-holds) || exit 1; [ -z "$holds" ]; }
restore() {
    now=$(ctl get) || exit 1
    if [ "$now" = balanced ] && free; then
        ctl set "$old" || exit 1
    fi
}
program=$1
old=$(ctl get) || exit 1
case "$old" in
    balanced) ;;
    performance|power-saver)
        free || { echo busy; exit 1; }
        trap '' PIPE
        trap 'exit' TERM INT HUP
        trap restore EXIT
        ctl set balanced || exit 1
        ;;
    *) exit 1 ;;
esac
echo ready
read -r _ || :
"#;

fn start(profile: &str, program: &str) -> Result<Child, String> {
    let mut cmd = if profile == "balanced" {
        let mut cmd = Command::new("sh");
        cmd.args(["-c", BALANCED, "den-balanced", program]);
        cmd
    } else {
        let mut cmd = Command::new(program);
        cmd.args([
            "launch",
            "--profile",
            profile,
            "--reason",
            "FurArchy game mode",
            "--appid",
            "org.furarchy.Den",
            "--",
            "sh",
            "-c",
            "echo ready; read -r _ || :",
        ]);
        cmd
    };
    // Receiving the marker proves the daemon accepted the request. Spawning
    // powerprofilesctl alone succeeds even for unsupported profiles.
    let fail = |e| format!("powerprofilesctl: {e}");
    let (reader, writer) = UnixStream::pair().map_err(fail)?;
    reader.set_read_timeout(Some(Duration::from_secs(3))).map_err(fail)?;
    let mut child =
        cmd.process_group(0).stdin(Stdio::piped()).stdout(OwnedFd::from(writer)).stderr(Stdio::null()).spawn().map_err(fail)?;
    drop(cmd);
    let mut line = String::new();
    if BufReader::new(reader).read_line(&mut line).is_ok() && line.trim() == "ready" {
        return Ok(child);
    }
    drop(child.stdin.take());
    std::thread::spawn(move || child.wait());
    if line.trim() == "busy" {
        return Err("Another application holds the power profile".into());
    }
    Err(format!("powerprofilesctl could not activate {profile}"))
}

#[derive(Default)]
pub struct Power {
    profile: Option<&'static str>,
    child: Option<Child>,
    error: Option<String>,
}

impl Power {
    pub fn sync(&mut self, requested: Option<&str>) -> Result<(), String> {
        self.apply(requested, "powerprofilesctl")
    }

    fn apply(&mut self, requested: Option<&str>, program: &str) -> Result<(), String> {
        let next = match requested {
            Some("quiet") => Some("power-saver"),
            Some("performance") => Some("performance"),
            Some("balanced") => Some("balanced"),
            None | Some("system") => None,
            Some(other) => {
                self.release()?;
                return Err(format!("Unknown game profile {other}"));
            }
        };
        // Manual profile changes cancel the daemon's hold. Never reacquire
        // it until the requested mode changes or a new session starts.
        if self.profile != next {
            self.release()?;
            self.profile = next;
            if let Some(name) = next {
                match start(name, program) {
                    Ok(c) => self.child = Some(c),
                    Err(e) => self.error = Some(e),
                }
            }
        }
        if let Some(c) = &mut self.child
            && c.try_wait().map_err(|e| e.to_string())?.is_some()
        {
            self.child = None;
            self.error = Some("Game power profile ended early".into());
        }
        self.error.clone().map_or(Ok(()), Err)
    }

    fn release(&mut self) -> Result<(), String> {
        self.error = None;
        let old = self.profile.take();
        let Some(mut c) = self.child.take() else { return Ok(()) };
        drop(c.stdin.take());
        let start = Instant::now();
        loop {
            if let Some(exit) = c.try_wait().map_err(|e| e.to_string())? {
                // The daemon can already have released a native hold on a
                // manual profile change. In that case the CLI exits nonzero.
                if old == Some("balanced") && !exit.success() {
                    return Err("Could not restore the previous power profile".into());
                }
                return Ok(());
            }
            if start.elapsed() > Duration::from_secs(3) {
                std::thread::spawn(move || c.wait());
                return Err("Timed out releasing the game power profile".into());
            }
            std::thread::sleep(Duration::from_millis(10));
        }
    }
}

impl Drop for Power {
    fn drop(&mut self) {
        let _ = self.release();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::os::unix::fs::{DirBuilderExt, PermissionsExt};

    #[test]
    fn read_cli_profiles_with_and_without_performance() {
        let s = parse_list("* performance:\n    Degraded: no\n\n  balanced:\n  power-saver:\n");
        assert_eq!(s.current.as_deref(), Some("performance"));
        assert_eq!(s.available, ["performance", "balanced", "power-saver"]);
        let s = parse_list("  balanced:\n* power-saver:\n");
        assert_eq!(s.current.as_deref(), Some("power-saver"));
        assert_eq!(s.available, ["balanced", "power-saver"]);
        assert!(parse_list("").current.is_none());
    }

    #[test]
    fn temporary_profiles_respect_manual_changes_holds_and_eof() {
        let d = std::env::temp_dir().join(format!("den-game-power-{}", std::process::id()));
        fs::DirBuilder::new().mode(0o700).create(&d).unwrap();
        let fake = d.join("fake");
        fs::write(
            &fake,
            r#"#!/bin/sh
cd "$(dirname "$0")" || exit 1
case "$1" in
  get) cat current ;;
  list-holds) cat holds ;;
  set) echo "$2" > current ;;
  launch)
    [ ! -f unavailable ] || exit 1
    echo "$3" >> launches
    [ "$8" = -- ] || exit 1
    shift 8
    "$@"
    echo released >> launches ;;
  *) exit 1 ;;
esac
"#,
        )
        .unwrap();
        fs::set_permissions(&fake, fs::Permissions::from_mode(0o700)).unwrap();
        let program = fake.to_str().unwrap();
        let current = d.join("current");
        let holds = d.join("holds");
        fs::write(&current, "performance").unwrap();
        fs::write(&holds, "").unwrap();
        let mut power = Power::default();
        power.apply(Some("quiet"), program).unwrap();
        power.apply(Some("quiet"), program).unwrap();
        power.apply(Some("performance"), program).unwrap();
        power.apply(Some("balanced"), program).unwrap();
        assert_eq!(fs::read_to_string(d.join("launches")).unwrap(), "power-saver\nreleased\nperformance\nreleased\n");
        assert_eq!(fs::read_to_string(&current).unwrap().trim(), "balanced");
        fs::write(&current, "power-saver").unwrap();
        power.apply(Some("balanced"), program).unwrap();
        power.sync(None).unwrap();
        assert_eq!(fs::read_to_string(&current).unwrap().trim(), "power-saver");
        fs::write(&holds, "another application").unwrap();
        assert!(power.apply(Some("balanced"), program).is_err());
        power.sync(Some("system")).unwrap();
        assert_eq!(fs::read_to_string(&current).unwrap().trim(), "power-saver");
        fs::write(&holds, "").unwrap();
        power.apply(Some("balanced"), program).unwrap();
        drop(power);
        assert_eq!(fs::read_to_string(&current).unwrap().trim(), "power-saver");
        let mut power = Power::default();
        fs::write(d.join("unavailable"), "").unwrap();
        assert!(power.apply(Some("performance"), program).is_err());
        power.apply(Some("balanced"), program).unwrap();
        fs::remove_file(&holds).unwrap();
        assert!(power.sync(None).is_err(), "restoration failure must be reported");
        fs::remove_dir_all(d).unwrap();
    }
}
