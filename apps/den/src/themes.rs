//! Every theme as a card, and the wallpapers of the one being worn.

use crate::app::{Den, Message, NAV};
use crate::studio;
use den_core::packs::Pack;
use fur_ui::holo::{self, Panel};
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, label, press, scroll, thin};
use fur_ui::{Skin, fade, hex, mix};
use iced::widget::{column, container, image, mouse_area, row, space, stack, text};
use iced::{Border, Center, Color, ContentFit, Fill, Padding, Shadow, Vector, mouse};

pub fn emblem<'a>(path: &str, size: f32, opacity: f32, skin: Skin) -> El<'a, Message> {
    static DEFAULT: std::sync::LazyLock<image::Handle> = std::sync::LazyLock::new(|| {
        image::Handle::from_bytes(include_bytes!("../icon.png").as_slice())
    });
    let handle = if path.is_empty() { DEFAULT.clone() } else { image::Handle::from_path(path) };
    // Use the same frame as the rest of Den, including the preview in Studio.
    let framed = holo::on() && size >= 24.0;
    let side = if framed { size - 6.0 } else { size };
    let art = image(handle).width(side).height(side).content_fit(ContentFit::Contain).opacity(opacity);
    if framed { container(art).center(size).panel(skin, 8.0) } else { art.into() }
}

/// A wallpaper, or a dark space until it is loaded.
pub fn picture<'a>(den: &Den, path: &str, height: f32, radius: f32, zoom: f32, a: f32) -> El<'a, Message> {
    match den.thumbs.get(path) {
        Some(h) => container(image(h.clone()).width(Fill).height(height).content_fit(ContentFit::Cover).border_radius(radius).scale(zoom).opacity(a)).clip(true).into(),
        None => container(space()).width(Fill).height(height).into(),
    }
}

fn dot<'a>(c: Color) -> El<'a, Message> {
    container(space()).width(11).height(11).style(move |_| container::Style { background: Some(c.into()), border: Border { radius: fur_ui::round(6.0).into(), ..Default::default() }, ..Default::default() }).into()
}

fn card<'a>(den: &'a Den, p: &'a Pack, a: f32, k: Skin) -> El<'a, Message> {
    let on = p.name == den.look.theme;
    let hot = den.hover.get(&p.name).map_or(0.0, |s| s.value.clamp(0.0, 1.0));
    let own = |key: &str| fade(hex(p.colors.get(key).map_or("", String::as_str)), a);
    let accent = own("accent");

    let effect = if p.effect == "none" { "still" } else { p.effect.as_str() };
    let details = match p.wallpapers.len() {
        0 => "Palette only".to_string(),
        1 => format!("{effect}  ·  1 wallpaper"),
        n => format!("{effect}  ·  {n} wallpapers"),
    };
    let names = column![caps(&p.title, own("foreground")), label(details, 10.0, own("dark_foreground"))].spacing(3);
    let dots = row(["accent", "blue", "magenta", "red"].map(|c| dot(own(c)))).spacing(6);
    let foot = container(row![emblem(&p.logo, 32.0, a, Skin { accent, bg: own("darker_background"), ..k }), names, space().width(Fill), dots].spacing(8).align_y(Center)).padding([12, 12]);
    let preview: El<'_, Message> = if p.wallpaper.is_empty() {
        let swatches = row(["accent", "blue", "magenta", "red", "orange"].map(|key| {
            let color = own(key);
            container(space()).width(Fill).height(126).style(move |_| container::Style { background: Some(color.into()), ..Default::default() }).into()
        }));
        swatches.into()
    } else {
        picture(den, &p.wallpaper, 126.0, 18.0, 1.0 + 0.07 * hot, a)
    };
    let face = column![preview, foot];

    let mut tools = row![].spacing(2);
    if hot > 0.05 {
        let t = Skin { dim: fade(k.fg, hot), accent: fade(accent, hot), danger: fade(k.danger, hot), ..k };
        let edit = |copy| Message::Studio(studio::Message::Open(p.name.clone(), copy));
        if p.mine {
            tools = tools.push(press(t, Tone::Quiet, icon::PENCIL, "", Some(edit(false))));
        }
        tools = tools.push(press(t, Tone::Quiet, icon::COPY, "", Some(edit(true))));
        if p.mine && !on {
            tools = tools.push(press(t, Tone::Danger, icon::TRASH, "", Some(Message::Doom(Some(p.name.clone())))));
        }
    }
    let tools = container(tools).style(move |_| container::Style { background: Some(fade(k.ink, 0.72 * hot).into()), border: Border { radius: fur_ui::round(99.0).into(), ..Default::default() }, ..Default::default() });
    let worn = on.then(|| {
        container(text(icon::CHECK).size(15).font(fur_ui::MONO).color(own("darker_background")))
            .center(26)
            .style(move |_| container::Style { background: Some(accent.into()), border: Border { radius: fur_ui::round(99.0).into(), ..Default::default() }, ..Default::default() })
    });
    let top = container(row![worn, space().width(Fill), tools]).padding(11);

    let (bg, line) = (own("background"), mix(fade(k.line, 0.5), accent, if on { 1.0 } else { hot }));
    let contents = stack![face, top];
    let body: El<'_, Message> = if holo::on() {
        let edge = if on { accent } else { mix(k.line, accent, 0.38 + 0.62 * hot) };
        container(contents).padding(5).panel(Skin { accent: edge, bg, ..k }, 12.0)
    } else {
        container(contents).padding(2).style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border { color: line, width: if on { 2.0 } else { 1.0 }, radius: fur_ui::round(20.0).into() },
            shadow: Shadow { color: fade(accent, if on { 0.28 } else { 0.38 * hot }), offset: Vector::new(0.0, 4.0 * hot), blur_radius: 14.0 + 22.0 * hot },
            ..Default::default()
        }).into()
    };
    // It rises a little when pointed at.
    let lift = Padding { top: 5.0 - 5.0 * hot, bottom: 5.0 * hot, ..Padding::ZERO };
    mouse_area(container(body).padding(lift))
        .on_enter(Message::Hover(p.name.clone(), true))
        .on_exit(Message::Hover(p.name.clone(), false))
        .on_press(Message::Wear(p.name.clone()))
        .interaction(mouse::Interaction::Pointer)
        .into()
}

pub fn view(den: &Den) -> El<'_, Message> {
    let room = den.size.width - NAV - 92.0;
    let (a, k) = den.arriving(0);
    let pack = den.worn();
    let active = pack.map_or("Themes", |p| p.title.as_str());
    let send = |m| Message::Studio(m);
    let title = mouse_area(container(row![
        emblem(pack.map_or("", |p| &p.logo), 52.0, a, k),
        column![caps("Global theme", k.second), gap(4), thin(active, 28.0, k.fg)],
    ].spacing(16).align_y(Center)).width(Fill)).on_press(Message::Drag);
    let edit = pack.map(|p| press(k, Tone::Quiet, icon::PENCIL, if p.mine { "Edit" } else { "Edit a copy" }, Some(send(studio::Message::Open(p.name.clone(), !p.mine)))));
    let export = press(k, Tone::Quiet, icon::UP, "Export", pack.map(|_| send(studio::Message::Export)));
    let actions = row![
        press(k, Tone::Main, icon::PLUS, "New theme", Some(send(studio::Message::Fresh))),
        press(k, Tone::Quiet, "\u{F024B}", "Import JSON", Some(send(studio::Message::Import))),
        press(k, Tone::Quiet, icon::COPY, "Copy AI prompt", Some(send(studio::Message::Prompt))),
        press(k, Tone::Quiet, icon::DOWN, "Paste JSON", Some(send(studio::Message::Paste))),
    ].spacing(5).wrap();
    let mut page = column![
        arrive(k, a, row![title, edit, export].spacing(6).align_y(Center)),
        gap(16), actions, gap(18),
    ];

    let across = ((room / 262.0) as usize).max(1);
    let mut grid = column![].spacing(14);
    let offered: Vec<&Pack> = den.packs.iter().filter(|p| !p.auto).collect();
    for (r, line) in offered.chunks(across).enumerate() {
        let mut cells = row![].spacing(18);
        for (c, p) in line.iter().enumerate() {
            let (a, k) = den.arriving(1 + r * across + c);
            cells = cells.push(container(card(den, p, a, k)).padding(Padding { top: (1.0 - a) * 36.0, ..Padding::ZERO }).width(Fill));
        }
        for _ in line.len()..across {
            cells = cells.push(space().width(Fill));
        }
        grid = grid.push(cells);
    }


    let (a, k) = den.arriving(1);
    let more = press(k, Tone::Quiet, icon::IMAGE, "All wallpapers", Some(Message::Go(crate::app::Page::Walls)));
    page = page.push(arrive(k, a, row![caps("Wallpapers", k.second), space().width(Fill), more].align_y(Center))).push(gap(12));
    let shown = if den.look.wallpaper.is_empty() { pack.map_or("", |p| &p.wallpaper) } else { &den.look.wallpaper };
    let walls: Vec<&str> = pack.iter().flat_map(|p| p.wallpapers.iter().map(String::as_str)).collect();
    let across = ((room / 196.0) as usize).max(1);
    for line in walls.chunks(across) {
        let cells = line.iter().map(|w| {
            let hot = den.hover.get(*w).map_or(0.0, |s| s.value.clamp(0.0, 1.0));
            let edge = if *w == shown { k.accent } else { fade(k.dim, 0.7 * hot) };
            let frame = container(picture(den, w, 100.0, 14.0, 1.0 + 0.06 * hot, a)).padding(2).width(182).style(move |_| container::Style {
                border: Border { color: edge, width: 2.0, radius: fur_ui::round(16.0).into() },
                ..Default::default()
            });
            mouse_area(frame)
                .on_enter(Message::Hover((*w).to_owned(), true))
                .on_exit(Message::Hover((*w).to_owned(), false))
                .on_press(Message::Wallpaper((*w).to_owned()))
                .interaction(mouse::Interaction::Pointer)
                .into()
        });
        page = page.push(row(cells).spacing(14)).push(gap(14));
    }
    page = page.push(gap(12)).push(caps("Themes", k.second)).push(gap(12)).push(grid).push(gap(26)).push(crate::rows::sections(den, "themes", offered.len() + 2));
    scroll(den.skin(), container(page).padding(Padding { top: 38.0, bottom: 60.0, left: 46.0, right: 46.0 }))
}
