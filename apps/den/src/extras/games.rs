//! Live display and cooling readings around the shared Gaming settings.

use super::{Den, M, Message, card, item, send, small, title};
use crate::rows::sections_where;
use den_core::gaming::{self, Status, launch, packages::Package};
use fur_ui::Skin;
use fur_ui::gauge::Trace;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, label, press, thin};
use iced::widget::{Column, column, container, row};
use iced::{Center, Fill};
use std::collections::VecDeque;

#[derive(Default)]
pub(super) struct State {
    now: Option<Status>,
    pub chosen: usize,
    // One minute at two seconds per sample while this page has focus.
    past: VecDeque<(Option<f64>, Option<u32>)>,
    pub packages: Option<Vec<Package>>,
}

impl State {
    pub fn sample(&mut self, now: Status) {
        if self.past.len() == 30 {
            self.past.pop_front();
        }
        self.past.push_back((now.cpu_c, now.cooling.fans.iter().map(|f| f.rpm).max()));
        self.now = Some(now);
    }
}

/// Steam may not inherit the desktop's PATH. Use the running Den executable.
pub(super) fn steam_line() -> String {
    static LINE: std::sync::OnceLock<String> = std::sync::OnceLock::new();
    LINE.get_or_init(|| {
        let den = std::env::current_exe()
            .ok()
            .and_then(|p| p.to_str().map(|s| format!("'{}'", s.replace('\'', "'\\''"))))
            .unwrap_or_else(|| "den".into());
        format!("{den} game run -- %command%")
    })
    .clone()
}

fn reading<'a>(k: Skin, name: &'static str, value: String, detail: String) -> El<'a, M> {
    column![caps(name, k.second), thin(value, 21.0, k.fg), small(detail, k)].spacing(6).width(Fill).into()
}

fn overview<'a>(den: &'a Den, k: Skin) -> El<'a, M> {
    let Some(now) = &den.extras.games.now else { return card(k, small("Reading displays and sensors…", k)) };
    let s = &den.store;
    let monitor = gaming::reference(s, &now.monitors);
    let (hz, display) = monitor.map_or_else(
        || ("—".to_owned(), "No active display".to_owned()),
        |m| (format!("{:.2} Hz", m.hz), format!("{}  {}×{}  ·  VRR {}", m.name, m.width, m.height, if m.vrr { "on" } else { "off" })),
    );
    let cap = match launch::cap(s, monitor) {
        Ok(Some(n)) => format!("{n} FPS"),
        Ok(None) => "Off".into(),
        Err(_) => "—".into(),
    };
    let hud = match s.get("desktop:gameHud").as_str() {
        Some("fps") => "FPS counter",
        Some("detail") => "Detailed HUD",
        _ => "Counter off",
    };
    let power = now.power.current.as_deref().unwrap_or("Unavailable");
    let firmware = now.cooling.platform.as_ref().map_or("System profile".into(), |v| format!("Firmware · {v}"));
    let mut data = column![
        row![
            reading(k, "Display", hz, display),
            reading(k, "Target cap", cap, hud.into()),
            reading(k, "Power now", power.into(), firmware),
        ]
        .spacing(14)
    ]
    .spacing(14);
    let desired = s.get("desktop:gameMonitor");
    let desired = desired.as_str().unwrap_or("").trim();
    if now.monitors.len() > 1 || !desired.is_empty() {
        let choice = |key: &str, name: &str| {
            press(
                k,
                if desired == key { Tone::Main } else { Tone::Quiet },
                "",
                name,
                Some(M::Set("desktop:gameMonitor".into(), key.into())),
            )
        };
        let mut choices = row![choice("", "Follow focus")].spacing(4);
        for m in &now.monitors {
            choices = choices.push(choice(&m.name, &format!("{} · {:.2} Hz", m.name, m.hz)));
        }
        data = data.push(choices.wrap());
        if !desired.is_empty() && !now.monitors.iter().any(|m| m.name == desired) {
            data = data.push(small(format!("{desired} disconnected. Following the active display."), k));
        }
    }
    let profile = s.get("desktop:gameProfile");
    let profile = match profile.as_str() {
        Some("quiet") => "power-saver",
        Some(p) => p,
        None => "system",
    };
    if profile != "system" && !now.power.available.iter().any(|p| p == profile) {
        data = data.push(label(format!("The system does not offer {profile}. Other game settings still apply."), 12.0, k.danger));
    }
    card(k, data)
}

fn cooling<'a>(state: &'a State, k: Skin) -> El<'a, M> {
    let Some(now) = &state.now else { return card(k, small("Checking cooling…", k)) };
    let c = &now.cooling;
    let mut data = column![].spacing(15);
    let top = c.fans.iter().map(|fan| fan.rpm).max();
    let mut plots = row![].spacing(24);
    let chart = |name: String, past, second| {
        column![
            label(name, 13.0, if second { k.second } else { k.accent }),
            Trace { past, slide: 1.0, room: 31, skin: k, second }.view(54.0)
        ]
        .spacing(4)
        .width(Fill)
    };
    if let Some(c) = now.cpu_c {
        plots = plots.push(chart(
            format!("CPU  {c:.0} °C"),
            state.past.iter().filter_map(|(v, _)| v.map(|t| t as f32 / 110.0)).collect(),
            false,
        ));
    }
    if let Some(rpm) = top {
        let scale = state.past.iter().filter_map(|p| p.1).max().unwrap_or(0).max(6000) as f32;
        plots = plots.push(chart(
            format!("Fastest fan  {rpm} RPM"),
            state.past.iter().filter_map(|(_, v)| v.map(|r| r as f32 / scale)).collect(),
            true,
        ));
    }
    if now.cpu_c.is_some() || top.is_some() {
        data = data.push(plots);
    }
    let fans = c.fans.iter().map(|f| format!("{}   {} RPM", f.name, f.rpm)).collect::<Vec<_>>();
    data = data.push(small(if fans.is_empty() { "No readable fan sensors".into() } else { fans.join("     ") }, k));
    let channels = if c.pwm_channels == 0 {
        "No PWM duty channels detected. Fan speeds remain under firmware control.".into()
    } else {
        format!("{} PWM channels detected. Check device support in CoolerControl.", c.pwm_channels)
    };
    let editor = if c.editor {
        press(k, Tone::Main, "", "CoolerControl", Some(send(Message::Cooling)))
    } else {
        small("CoolerControl unavailable", k)
    };
    data = data.push(item(k, "Fan curves", channels, editor));
    if c.editor || c.pwm_channels > 0 {
        data = data.push(small("In CoolerControl 5, create a Graph profile. Under Modes, map each system power plan to a saved curve, including your desktop plan.", k));
    }
    card(k, data)
}

fn thermal<'a>(den: &'a Den, state: &State, k: Skin) -> El<'a, M> {
    use den_core::gaming::thermal;
    let s = &den.store;
    if s.get("desktop:gameThermal") != true && !den.pulse.as_ref().is_some_and(|(id, _)| id == "desktop:gameCurve") {
        return gap(0);
    }
    let points = thermal::curve(s);
    let chosen = state.chosen.min(points.len() - 1);
    let (x, y) = points[chosen];
    let now = state.now.as_ref();
    let temp = now.and_then(|n| n.cpu_c);
    let monitor = now.and_then(|n| gaming::reference(s, &n.monitors));
    let preview = match (launch::cap(s, monitor), temp) {
        _ if s.get("desktop:gameScope") == true => "Disable Gamescope to use live thermal limits.".to_owned(),
        (Ok(Some(base)), Some(t)) => {
            format!("At {t:.0} °C the curve targets {} of {base} FPS before smoothing.", thermal::target(&points, t, base))
        }
        (_, None) => "No CPU temperature reading. The regular frame limit applies.".to_owned(),
        _ => "Choose a frame limit to use this curve.".to_owned(),
    };
    let graph = fur_ui::fan::Fan {
        points,
        chosen,
        steps: false,
        now: temp.map(|t| (t as f32, t as f32)),
        locked: false,
        most: den_core::tuner::MOST_POINTS,
        skin: k,
        names: ("CPU °C", "% of cap"),
        on_edit: |edit| send(Message::Thermal(edit)),
    };
    let note = "Click to add, drag to adjust or right-click to remove. The minimum is 10 FPS or your cap if lower. Fans stay under their existing controller.";
    let info = item(
        k,
        format!("CPU {x:.0} °C   ·   {y:.0}% of cap"),
        preview,
        press(k, Tone::Quiet, icon::RESET, "Reset", Some(M::Reset("desktop:gameCurve".into()))),
    );
    container(column![gap(12), card(k, column![info, graph.view(175.0), small(note, k)].spacing(6))])
        .id("row-desktop:gameCurve")
        .into()
}

fn steam<'a>(den: &'a Den, k: Skin) -> El<'a, M> {
    let s = &den.store;
    let mut content = column![small(
        "Paste this once into the game’s Launch Options in native Steam. These options work independently of automatic game mode.",
        k
    )]
    .spacing(12);
    let mut ready = false;
    if let Some(now) = &den.extras.games.now {
        let t = &now.tools;
        let installed = [
            (t.mangohud, "MangoHud"),
            (t.mangoapp, "MangoApp"),
            (t.gamemoderun, "GameMode"),
            (t.gamescope, "Gamescope"),
            (t.prime_run, "PRIME"),
        ]
        .into_iter()
        .filter_map(|(yes, name)| yes.then_some(name))
        .collect::<Vec<_>>();
        if !installed.is_empty() {
            content = content.push(small(format!("Available   {}", installed.join("  ·  ")), k));
        }
        match t.check(s, gaming::reference(s, &now.monitors)) {
            Ok(()) => ready = true,
            Err(msg) => content = content.push(label(msg, 12.0, k.danger)),
        }
    }
    let hint = if s.get("desktop:gameScope") == true {
        "Restart the game to change the Gamescope cap. The game's VSync must be on."
    } else {
        "Start with a counter or limit enabled for live Super+G adjustments. Changing launch tools requires a restart."
    };
    card(
        k,
        content
            .push(
                row![
                    container(label(steam_line(), 12.0, k.accent)).width(Fill),
                    press(k, Tone::Main, icon::COPY, "Copy", ready.then(|| send(Message::Line)))
                ]
                .spacing(12)
                .align_y(Center),
            )
            .push(small(hint, k)),
    )
}

pub(super) fn view<'a>(den: &'a Den, out: Column<'a, M>) -> Column<'a, M> {
    let state = &den.extras.games;
    let (a, k) = den.arriving(1);
    let (b, j) = den.arriving(4);
    let (c, h) = den.arriving(7);
    let group = |name, at| sections_where(den, "gaming", at, |s| s.section == name && s.id != "desktop:gameCurve");
    let pending = den.extras.busy == "packages";
    let mut updates = column![item(
        h,
        "Gaming packages",
        "Check versions and pending upgrades in the local pacman database. Run den game doctor for the full list.",
        press(h, Tone::Quiet, "", if pending { "Checking…" } else { "Check" }, (!pending).then(|| send(Message::Packages)))
    )]
    .spacing(10);
    if let Some(all) = &state.packages {
        let changes =
            all.iter().filter_map(|p| p.update.as_ref().map(|v| format!("{}   {} → {v}", p.name, p.version))).collect::<Vec<_>>();
        updates = updates.push(small(format!("{} installed   ·   {} upgrades in cache", all.len(), changes.len()), h));
        if !changes.is_empty() {
            updates = updates.push(small(changes.join("\n"), h));
        }
    }
    out.push(arrive(k, a, overview(den, k)))
        .push(gap(20))
        .push(group("Game mode", 2))
        .push(gap(20))
        .push(arrive(j, b, column![title("Cooling history", j), gap(9), cooling(state, j)]))
        .push(gap(20))
        .push(group("Frame pacing", 5))
        .push(thermal(den, state, j))
        .push(gap(20))
        .push(group("Launch tools", 6))
        .push(gap(20))
        .push(arrive(h, c, column![title("Steam launch options", h), gap(9), steam(den, h)]))
        .push(gap(20))
        .push(group("Game bar", 8))
        .push(gap(14))
        .push(card(
            h,
            item(
                h,
                "Super+G",
                "Change profiles, check temperatures and tune the counter over a game.",
                press(h, Tone::Main, "", "Open", Some(send(Message::Overlay))),
            ),
        ))
        .push(gap(20))
        .push(card(h, updates))
}
