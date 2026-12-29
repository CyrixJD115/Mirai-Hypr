//! Game launches and local diagnostics. Never join Steam's argv into a shell string.

use den_core::{
    gaming::{self, launch, packages},
    settings::Store,
};
use serde_json::{Value, json};
use std::os::unix::process::CommandExt;

pub fn run(args: &[std::ffi::OsString]) -> Result<(), String> {
    let s = Store::open();
    let displays = gaming::monitors();
    let mut cmd = launch::command(&s, gaming::reference(&s, &displays), args)?;
    let error = cmd.exec();
    Err(format!("{}: {error}", cmd.get_program().to_string_lossy()))
}

/// What `den game --json` says, also for agents.
pub fn state() -> Result<Value, String> {
    let (s, now) = (Store::open(), gaming::status());
    let screen = gaming::reference(&s, &now.monitors);
    let problem = now.tools.check(&s, screen).err();
    Ok(json!({
        "enabled": s.get("desktop:gameMode") == true, "game": gaming::playing(&s).ok().flatten(), "profile": gaming::profile(&s), "reference": screen.map(|m| &m.name),
        "hud": s.get("desktop:gameHud"), "limit_fps": launch::cap(&s, screen).ok().flatten(), "hud_file_limit_fps": launch::configured_limit(), "launch_error": problem, "system": now,
    }))
}

pub fn report(doctor: bool, json: bool) -> Result<(), String> {
    let (s, now) = (Store::open(), gaming::status());
    let screen = gaming::reference(&s, &now.monitors);
    let cap = launch::cap(&s, screen).ok().flatten();
    let configured = launch::configured_limit();
    let problem = now.tools.check(&s, screen).err();
    let enabled = s.get("desktop:gameMode") == true;
    let game = gaming::playing(&s).ok().flatten();
    let profile = gaming::profile(&s);
    let hud = s.get("desktop:gameHud");
    let packages = doctor.then(packages::check).transpose();
    if json {
        let mut report = state()?;
        if doctor {
            match packages {
                Ok(list) => report["packages"] = json!(list),
                Err(e) => report["package_error"] = json!(e),
            }
        }
        return crate::show(&report);
    }
    println!("Game mode     {}  ·  {}", if enabled { "automatic" } else { "off" }, game.as_deref().unwrap_or("no game detected"));
    println!("Power         {} now  ·  {profile} in game mode", now.power.current.as_deref().unwrap_or("unknown"));
    if now.monitors.is_empty() {
        println!("Display       No active Hyprland output");
    }
    for m in &now.monitors {
        let mark = if screen.is_some_and(|r| r.name == m.name) { "*" } else { " " };
        println!("{mark} {:<12}{} × {}  ·  {:.3} Hz  ·  VRR {}", m.name, m.width, m.height, m.hz, if m.vrr { "on" } else { "off" });
    }
    println!("HUD           {}  ·  {}", hud.as_str().unwrap_or("off"), cap.map_or("no limit".into(), |v| format!("{v} FPS target")));
    if let Some(limit) = configured
        && Some(limit) != cap
    {
        println!("MangoHud      {limit} FPS in Den’s current config");
    }
    if let Some(c) = now.cpu_c {
        println!("CPU           {c:.0} °C");
    }
    for f in now.cooling.fans {
        println!("{:<14}{} RPM", f.name, f.rpm);
    }
    println!(
        "Cooling       {} PWM channels  ·  CoolerControl {}",
        now.cooling.pwm_channels,
        if now.cooling.editor { "found" } else { "unavailable" }
    );
    if let Some(error) = problem {
        println!("Launch        {error}");
    }
    match packages {
        Ok(Some(list)) => {
            println!("\nInstalled gaming packages and updates in the local pacman database");
            for p in list {
                println!("{:<30}{}{}", p.name, p.version, p.update.map_or(String::new(), |v| format!(" → {v}")));
            }
        }
        Err(e) => println!("{e}"),
        _ => {}
    }
    Ok(())
}
