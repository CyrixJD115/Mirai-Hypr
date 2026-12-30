//! Who and what this computer is, and how it is doing.

use fur_ui::holo::Panel;
use crate::app::{Den, HISTORY, Message, SAMPLE};
use den_core::machine::{bytes, rate, span};
use fur_ui::gauge::{Ring, Trace};
use fur_ui::motion::progress;
use fur_ui::widgets::{El, arrive, caps, gap, label, rule, scroll, thin};
use fur_ui::{Skin, fade, hex};
use iced::widget::{column, container, mouse_area, row, space, stack};
use iced::{Border, Center, Fill, Padding};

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
        let mut rows = f.lines();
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
