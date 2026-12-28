//! Launch options for `den game run -- ...`. Steam passes its command through
//! as separate arguments. Only processes launched here get Den's MangoHud file.

use super::Monitor;
use crate::{desktop, settings::Store};
use serde::Serialize;
use std::ffi::OsString;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Default, Debug, Clone, Serialize)]
pub struct Tools {
    pub mangohud: bool,
    pub mangoapp: bool,
    pub gamescope: bool,
    pub gamemoderun: bool,
    pub prime_run: bool,
}

impl Tools {
    pub fn probe() -> Self {
        let path = std::env::var_os("PATH").unwrap_or_default();
        let has = |name: &str| {
            std::env::split_paths(&path)
                .any(|dir| dir.join(name).metadata().is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0))
        };
        Self {
            mangohud: has("mangohud"),
            mangoapp: has("mangoapp"),
            gamescope: has("gamescope"),
            gamemoderun: has("gamemoderun"),
            prime_run: has("prime-run"),
        }
    }

    /// For the settings preview. No filesystem or process access.
    pub fn check(&self, s: &Store, monitor: Option<&Monitor>) -> Result<(), String> {
        Launch::read(s, monitor)?.check(self)
    }
}

fn limit(mode: &str, fps: Option<u64>, hz: Option<f64>) -> Result<Option<u32>, String> {
    match mode {
        "off" => Ok(None),
        "custom" => fps
            .filter(|n| (10..=1000).contains(n))
            .map(|n| Some(n as u32))
            .ok_or_else(|| "Choose a frame limit between 10 and 1000 FPS".into()),
        "refresh" | "half" | "vrr" => {
            let hz = hz.filter(|n| n.is_finite() && *n > 0.0).ok_or("Choose an active display or a fixed frame limit")?;
            let target = match mode {
                "half" => hz / 2.0,
                "vrr" => hz - 3.0,
                _ => hz,
            };
            Ok(Some((target.round() as u32).max(1)))
        }
        _ => Err(format!("Unknown game frame limit '{mode}'")),
    }
}

pub fn cap(s: &Store, monitor: Option<&Monitor>) -> Result<Option<u32>, String> {
    limit(s.get("desktop:gameCap").as_str().unwrap_or("off"), s.get("desktop:gameFps").as_u64(), monitor.map(|m| m.hz))
}

#[derive(Copy, Clone, PartialEq, Debug)]
enum Hud {
    Off,
    Fps,
    Detail,
}

impl Hud {
    fn read(s: &Store) -> Result<Self, String> {
        match s.get("desktop:gameHud").as_str().unwrap_or("off") {
            "off" => Ok(Self::Off),
            "fps" => Ok(Self::Fps),
            "detail" => Ok(Self::Detail),
            other => Err(format!("Unknown game HUD '{other}'")),
        }
    }

    fn write(self, path: &Path, cap: Option<u32>) -> Result<(), String> {
        if !path.is_absolute() {
            return Err("MangoHud needs an absolute HOME or XDG_STATE_HOME".into());
        }
        // Explicitly reset no_display when switching back from a hidden limiter.
        let layout = match self {
            Self::Off => "no_display=1",
            Self::Fps => "no_display=0\ncpu_stats=0\ngpu_stats=0\nframe_timing=0\nframetime=0\nfps=1\nfps_only=1",
            Self::Detail => {
                "no_display=0\nfps=1\nframetime=1\nframe_timing=1\ncpu_stats=1\ngpu_stats=1\ncpu_temp=1\ngpu_temp=1\nram=1\nvram=1"
            }
        };
        let text = format!("{layout}\nfps_limit={}\n", cap.unwrap_or(0));
        if std::fs::read(path).is_ok_and(|old| old == text.as_bytes()) {
            return Ok(());
        }
        desktop::write(path, text.as_bytes()).map_err(|e| format!("{}: {e}", path.display()))
    }
}

fn hud_file() -> PathBuf {
    crate::state_dir().join("game-hud.conf")
}

/// Last limit written for MangoHud, which can differ from the base cap.
pub fn configured_limit() -> Option<u32> {
    std::fs::read_to_string(hud_file()).ok()?.lines().find_map(|l| l.strip_prefix("fps_limit=")?.parse().ok()).filter(|n| *n > 0)
}

/// MangoHud watches its own file, including atomic replacements. Write even
/// when both settings go off, so an existing game can release the limiter.
pub fn sync(s: &Store, monitor: Option<&Monitor>, temp: Option<f64>) -> Result<(), String> {
    let limit = match (cap(s, monitor)?, temp) {
        (Some(base), Some(t)) => Some(super::thermal::target(&super::thermal::curve(s), t, base)),
        (base, _) => base,
    };
    Hud::read(s)?.write(&hud_file(), limit)
}

struct Launch {
    hud: Hud,
    cap: Option<u32>,
    scope: Option<(u32, u32)>,
    feral: bool,
    prime: bool,
}

impl Launch {
    fn read(s: &Store, monitor: Option<&Monitor>) -> Result<Self, String> {
        let scope = if s.get("desktop:gameScope") == true {
            let m = monitor.filter(|m| m.width > 0 && m.height > 0).ok_or("Choose an active display for Gamescope")?;
            Some((m.width, m.height))
        } else {
            None
        };
        Ok(Self {
            hud: Hud::read(s)?,
            cap: cap(s, monitor)?,
            scope,
            feral: s.get("desktop:gameFeral") == true,
            prime: s.get("desktop:gamePrime") == true,
        })
    }

    fn mangohud(&self) -> bool {
        self.scope.is_none() && (self.hud != Hud::Off || self.cap.is_some())
    }

    fn check(&self, tools: &Tools) -> Result<(), String> {
        let mut missing = Vec::new();
        for (needed, found, name) in [
            (self.prime, tools.prime_run, "prime-run"),
            (self.scope.is_some(), tools.gamescope, "gamescope"),
            (self.scope.is_some() && self.hud != Hud::Off, tools.mangoapp, "mangoapp"),
            (self.feral, tools.gamemoderun, "gamemoderun"),
            (self.mangohud(), tools.mangohud, "mangohud"),
        ] {
            if needed && !found {
                missing.push(name);
            }
        }
        if missing.is_empty() { Ok(()) } else { Err(format!("Missing from PATH: {}", missing.join(", "))) }
    }

    fn build(&self, args: &[OsString], file: &Path) -> Result<Command, String> {
        let Some((game, rest)) = args.split_first().filter(|(game, _)| !game.is_empty()) else {
            return Err("Usage: den game run -- PROGRAM [ARG ...]".into());
        };
        let mut wrappers: Vec<String> = Vec::new();
        if self.prime {
            wrappers.push("prime-run".into());
        }
        if let Some((width, height)) = self.scope {
            // MangoApp observes Gamescope. Only the nested compositor itself
            // can pace the game, via its refresh rate for vsynced clients.
            wrappers.extend(["gamescope".into(), "-W".into(), width.to_string(), "-H".into(), height.to_string()]);
            if let Some(cap) = self.cap {
                wrappers.extend(["-r".into(), cap.to_string()]);
            }
            wrappers.push("-f".into());
            if self.hud != Hud::Off {
                wrappers.push("--mangoapp".into());
            }
            wrappers.push("--".into());
        }
        if self.feral {
            wrappers.push("gamemoderun".into());
        }
        if self.mangohud() {
            wrappers.push("mangohud".into());
        }
        let mut cmd = if let Some((first, tail)) = wrappers.split_first() {
            let mut cmd = Command::new(first);
            cmd.args(tail).arg(game);
            cmd
        } else {
            Command::new(game)
        };
        cmd.args(rest);
        if self.scope.is_some() {
            // Avoid injecting the regular Vulkan layer into Gamescope.
            cmd.env_remove("MANGOHUD");
        }
        if self.hud != Hud::Off || self.mangohud() {
            self.hud.write(file, self.cap)?;
            cmd.env_remove("MANGOHUD_CONFIG").env_remove("MANGOHUD_FPS_LIMIT").env("MANGOHUD_CONFIGFILE", file);
        }
        Ok(cmd)
    }
}

pub fn command(s: &Store, monitor: Option<&Monitor>, args: &[OsString]) -> Result<Command, String> {
    let launch = Launch::read(s, monitor)?;
    launch.check(&Tools::probe())?;
    launch.build(args, &hud_file())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn plain() -> Launch {
        Launch { hud: Hud::Off, cap: None, scope: None, feral: false, prime: false }
    }

    #[test]
    fn limits_use_the_actual_refresh_and_fixed_limits_work_headless() {
        for (mode, hz, fps) in [("refresh", 59.94, 60), ("half", 143.98, 72), ("vrr", 164.9, 162)] {
            assert_eq!(limit(mode, None, Some(hz)), Ok(Some(fps)));
            assert!(limit(mode, None, None).is_err());
            assert!(limit(mode, None, Some(f64::NAN)).is_err());
        }
        assert_eq!(limit("off", None, None), Ok(None));
        assert_eq!(limit("custom", Some(77), None), Ok(Some(77)));
        for fps in [None, Some(9), Some(1001)] {
            assert!(limit("custom", fps, None).is_err());
        }
    }

    #[test]
    fn plain_launch_does_not_touch_the_environment_or_reinterpret_arguments() {
        let args = ["game path", "$HOME", ";", "--quit", ""].map(OsString::from);
        let cmd = plain().build(&args, Path::new("unused")).unwrap();
        assert_eq!(cmd.get_program(), "game path");
        assert!(cmd.get_args().eq(&args[1..]));
        assert_eq!(cmd.get_envs().count(), 0);
        assert!(plain().build(&[], Path::new("unused")).is_err());
    }

    #[test]
    fn hidden_limit_and_live_changes_use_one_private_file() {
        let file = std::env::temp_dir().join(format!("den-hud-{}-live.conf", std::process::id()));
        let launch = Launch { cap: Some(90), ..plain() };
        assert_eq!(launch.check(&Tools::default()).unwrap_err(), "Missing from PATH: mangohud");
        let cmd = launch.build(&["my game".into()], &file).unwrap();
        assert_eq!(cmd.get_program(), "mangohud");
        assert!(cmd.get_envs().any(|(k, v)| k == "MANGOHUD_CONFIGFILE" && v == Some(file.as_os_str())));
        let read = || std::fs::read_to_string(&file).unwrap();
        assert_eq!(read(), "no_display=1\nfps_limit=90\n");
        Hud::Fps.write(&file, Some(120)).unwrap();
        assert!(read().contains("fps_only=1\nfps_limit=120"));
        Hud::Off.write(&file, None).unwrap();
        assert_eq!(read(), "no_display=1\nfps_limit=0\n");
        std::fs::remove_file(file).unwrap();
    }

    #[test]
    fn gamescope_owns_the_limit_and_uses_mangoapp_only_for_the_hud() {
        let file = std::env::temp_dir().join(format!("den-hud-{}-scope.conf", std::process::id()));
        let mut launch = Launch { scope: Some((2560, 1440)), cap: Some(72), ..plain() };
        let mut tools = Tools { gamescope: true, ..Tools::default() };
        assert_eq!(launch.check(&tools), Ok(()));
        let game = ["example game".into(), "--test".into()];
        let cmd = launch.build(&game, &file).unwrap();
        assert!(cmd.get_args().eq(["-W", "2560", "-H", "1440", "-r", "72", "-f", "--", "example game", "--test"]));
        launch.hud = Hud::Detail;
        assert_eq!(launch.check(&tools).unwrap_err(), "Missing from PATH: mangoapp");
        tools.mangoapp = true;
        launch.feral = true;
        launch.prime = true;
        launch.cap = None;
        assert_eq!(launch.check(&tools).unwrap_err(), "Missing from PATH: prime-run, gamemoderun");
        let cmd = launch.build(&game, &file).unwrap();
        assert_eq!(cmd.get_program(), "prime-run");
        assert!(cmd.get_args().eq([
            "gamescope",
            "-W",
            "2560",
            "-H",
            "1440",
            "-f",
            "--mangoapp",
            "--",
            "gamemoderun",
            "example game",
            "--test"
        ]));
        assert!(std::fs::read_to_string(&file).unwrap().contains("frame_timing=1"));
        std::fs::remove_file(file).unwrap();
    }
}
