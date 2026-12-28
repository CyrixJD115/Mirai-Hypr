//! Who and what this computer is, and how it is doing.

use fur_ui::holo::Panel;
use crate::app::{Den, HISTORY, Message, SAMPLE};
use fur_ui::gauge::{Ring, Trace};
use fur_ui::motion::progress;
use fur_ui::widgets::{El, arrive, caps, gap, label, rule, scroll, thin};
use fur_ui::{Skin, fade, hex};
use iced::widget::{column, container, mouse_area, row, space, stack};
use iced::{Border, Center, Fill, Padding};

fn bytes(n: u64) -> String {
    let n = n as f64 / (1u64 << 30) as f64;
    if n >= 1024.0 { format!("{:.1} TiB", n / 1024.0) } else if n >= 64.0 { format!("{n:.0} GiB") } else { format!("{n:.1} GiB") }
}

fn rate(n: f64) -> String {
    if n >= 1e6 { format!("{:.1} MB/s", n / 1e6) } else { format!("{:.0} kB/s", n / 1e3) }
}

fn span(s: u64) -> String {
    let (d, h, m) = (s / 86400, s / 3600 % 24, s / 60 % 60);
    if d > 0 { format!("{d}d {h}h {m}m") } else if h > 0 { format!("{h}h {m}m") } else { format!("{m}m") }
}

/// Without the maker's marketing.
fn plain(cpu: &str) -> String {
    let words = cpu.replace("(R)", "").replace("(TM)", "");
    let skip = |w: &&str| !["Gen", "CPU", "Processor"].contains(w) && !(w.ends_with("th") && w.starts_with(|c: char| c.is_ascii_digit()));
    words.split('@').next().unwrap_or_default().split_whitespace().filter(skip).collect::<Vec<_>>().join(" ")
}

fn gauge<'a>(k: Skin, name: &str, shown: f32, small: String, danger: bool) -> El<'a, Message> {
    let ring = Ring { value: shown, size: 116.0, width: 3.6, segments: 32, skin: k, danger };
    let number = column![thin(format!("{:.0}", shown * 100.0), 27.0, if danger { k.danger } else { k.fg }), label(small, 10.0, k.dim)].align_x(Center);
    column![stack![ring.view(), container(number).center(116)], caps(name, k.dim)].spacing(9).align_x(Center).into()
}

pub fn view(den: &Den) -> El<'_, Message> {
    let facts = den.facts.as_ref();
    let mut n = 0;
    let mut next = || {
        n += 1;
        den.arriving(n - 1)
    };
    let mut page = column![].max_width(572);

    let (a, k) = next();
    let (user, host) = facts.map_or(("", ""), |f| (&f.user, &f.host));
    let name = column![caps("Profile", k.second), gap(10), thin(user.to_owned(), 54.0, k.fg), label(format!("@{host}"), 15.0, k.accent)];
    page = page.push(mouse_area(arrive(k, a, container(name).width(Fill))).on_press(Message::Drag)).push(gap(28));

    if let Some(l) = &den.live {
        let [cpu, memory, disk, battery] = den.gauges.map(|g| g.value.clamp(0.0, 1.0));
        let (a, k) = next();
        let heat = if l.heat > 0.0 { format!("{:.0} °C", l.heat) } else { "%".into() };
        let mut rings = row![
            gauge(k, "Processor", cpu, heat, l.heat > 92.0),
            gauge(k, "Memory", memory, bytes(l.memory_used), memory > 0.9),
            gauge(k, "Disk", disk, format!("{} free", bytes(l.disk_free)), disk > 0.9),
        ]
        .spacing(22);
        if let Some(charge) = l.battery {
            rings = rings.push(gauge(k, "Battery", battery, if l.charging { "plugged in" } else { "on battery" }.into(), charge < 0.2 && !l.charging));
        }
        page = page.push(arrive(k, a, rings)).push(gap(26));

        let (a, k) = next();
        let slide = progress(den.sampled, den.now, SAMPLE);
        let graph = |name: &str, value: String, past: &Vec<f32>, second: bool| {
            let line = Trace { past: past.clone(), slide, room: HISTORY, skin: k, second };
            container(column![row![caps(name, k.dim), space().width(Fill), label(value, 11.0, k.fg)], gap(10), line.view(58.0)])
                .padding([14, 16])
                .width(Fill)
                .panel(k, 18.0)
        };
        let traffic = format!("↓ {}   ↑ {}", rate(l.down), rate(l.up));
        page = page
            .push(arrive(k, a, row![graph("Load", format!("{:.0} %", cpu * 100.0), &den.cpu_past, false), graph("Network", traffic, &den.net_past, true)].spacing(14)))
            .push(gap(24));
    }

    if let Some(f) = facts {
        let mut rows = vec![
            ("Machine", f.model.clone()),
            ("System", f.system.clone()),
            ("Kernel", f.kernel.clone()),
            ("Desktop", f.desktop.clone()),
            ("Processor", format!("{} · {} threads", plain(&f.cpu), f.cores)),
        ];
        rows.extend(f.gpus.iter().enumerate().map(|(i, g)| (if i == 0 { "Graphics" } else { "" }, g.clone())));
        rows.extend(f.screens.iter().enumerate().map(|(i, s)| (if i == 0 { "Screens" } else { "" }, s.clone())));
        rows.push(("Packages", f.packages.to_string()));
        rows.push(("Up", den.live.as_ref().map(|l| span(l.uptime)).unwrap_or_default()));
        rows.push(("Theme", den.worn().map(|p| p.title.clone()).unwrap_or_default()));
        for (key, value) in rows.into_iter().filter(|(_, v)| !v.is_empty()) {
            let (a, k) = next();
            let line = row![container(caps(key, k.dim)).width(118), container(rule(fade(k.line, 0.4))).width(Fill), label(value, 13.0, k.fg)].spacing(14).align_y(Center);
            page = page.push(arrive(k, a, container(line).padding([5, 0])));
        }
    }

    if let Some(p) = den.worn() {
        let (a, _) = next();
        let keys = ["accent", "blue", "magenta", "red", "orange", "yellow", "green", "foreground", "dark_foreground", "muted"];
        let bits = row(keys.iter().filter_map(|c| p.colors.get(*c)).map(|c| {
            let c = fade(hex(c), a);
            container(space()).width(30).height(9).style(move |_| container::Style { background: Some(c.into()), border: Border { radius: fur_ui::round(5.0).into(), ..Default::default() }, ..Default::default() }).into()
        }))
        .spacing(5);
        page = page.push(gap(22)).push(arrive(k, a, bits));
    }

    scroll(den.skin(), container(page).padding(Padding { top: 38.0, bottom: 38.0, left: 46.0, right: 46.0 }).width(Fill))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn words() {
        assert_eq!(plain("12th Gen Intel(R) Core(TM) i5-12450H"), "Intel Core i5-12450H");
        assert_eq!(plain("AMD Ryzen 9 7940HS w/ Radeon 780M Graphics"), "AMD Ryzen 9 7940HS w/ Radeon 780M Graphics");
        assert_eq!((span(59), span(3700), span(90061)), ("0m".into(), "1h 1m".into(), "1d 1h 1m".into()));
        assert_eq!((bytes(1 << 30), bytes(1 << 41)), ("1.0 GiB".into(), "2.0 TiB".into()));
    }
}
