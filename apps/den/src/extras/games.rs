//! Live display and cooling readings around the shared Gaming settings.

use super::{Den, M, Message, card, item, send, small, title};
use crate::rows::sections_where;
use den_core::gaming::{self, Status, facts, packages::Package};
use fur_ui::Skin;
use fur_ui::gauge::Trace;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, label, press, thin};
use iced::widget::{Column, column, container, row};
use iced::{Center, Fill};

#[derive(Default)]
pub(super) struct State {
    now: Option<Status>,
    pub chosen: usize,
    past: facts::Minute,
    pub packages: Option<Vec<Package>>,
}

impl State {
    pub fn sample(&mut self, now: Status) {
        self.past.push(&now);
        self.now = Some(now);
    }
}

/// Steam may not inherit the desktop's PATH. Use the running Den executable.
pub(super) fn steam_line() -> String {
    static LINE: std::sync::OnceLock<String> = std::sync::OnceLock::new();
    LINE.get_or_init(|| facts::steam_line(&std::env::current_exe().unwrap_or_default()))
    .clone()
}

fn reading<'a>(k: Skin, name: &'static str, value: String, detail: String) -> El<'a, M> {
    column![caps(name, k.second), thin(value, 21.0, k.fg), small(detail, k)].spacing(6).width(Fill).into()
}

fn overview<'a>(den: &'a Den, k: Skin) -> El<'a, M> {
    let Some(now) = &den.extras.games.now else { return card(k, small("Reading displays and sensors…", k)) };
    let s = &den.store;
    let mut data = column![row(facts::readings(s, now).map(|(name, value, detail)| reading(k, name, value, detail))).spacing(14)].spacing(14);
    let desired = s.get("desktop:gameMonitor");
    let desired = desired.as_str().unwrap_or("").trim();
    let choices = facts::screens(s, &now.monitors);
    if !choices.is_empty() {
        let choice = |(key, name): (String, String)| {
            press(k, if desired == key { Tone::Main } else { Tone::Quiet }, "", &name, Some(M::Set("desktop:gameMonitor".into(), key.into())))
        };
        data = data.push(row(choices.into_iter().map(choice)).spacing(4).wrap());
    }
    for (words, bad) in facts::warnings(s, now) {
        data = data.push(if bad { label(words, 12.0, k.danger) } else { small(words, k) });
    }
    card(k, data)
}

fn cooling<'a>(state: &'a State, k: Skin) -> El<'a, M> {
    let Some(now) = &state.now else { return card(k, small("Checking cooling…", k)) };
    let c = &now.cooling;
    let mut data = column![].spacing(15);
    let top = c.fans.iter().map(|fan| fan.rpm).max();
    let mut plots = row![].spacing(24);
    let chart = |name: String, past: Vec<Option<f64>>, second| {
        column![
            label(name, 13.0, if second { k.second } else { k.accent }),
            Trace { past: past.into_iter().flatten().map(|v| v as f32).collect(), slide: 1.0, room: 31, skin: k, second }.view(54.0)
        ]
        .spacing(4)
        .width(Fill)
    };
    if let Some(c) = now.cpu_c {
        plots = plots.push(chart(
            format!("CPU  {c:.0} °C"),
            state.past.heat(),
            false,
        ));
    }
    if let Some(rpm) = top {
        plots = plots.push(chart(
            format!("Fastest fan  {rpm} RPM"),
            state.past.fans(),
            true,
        ));
    }
    if now.cpu_c.is_some() || top.is_some() {
        data = data.push(plots);
    }
    data = data.push(small(facts::fans(now), k));
    let channels = facts::channels(now);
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
    let preview = facts::limit(s, now);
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
        let installed = facts::tools(now);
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
        let (words, new) = facts::packages(all);
        updates = updates.push(small(words, h));
        if !new.is_empty() {
            updates = updates.push(small(new.join("\n"), h));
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
