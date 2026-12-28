//! Shared panel timing for Den and its interactive Hologram preview.

use crate::app::{Den, Message, Page};
use den_core::settings::Store;
use fur_ui::holo::{Panel, Reveal};
use fur_ui::motion::progress;
use fur_ui::widgets::{El, Tone, arrive, caps, icon, label, press};
use iced::widget::{column, container, row};
use iced::{Center, Fill};
use std::time::{Duration, Instant};

pub fn configure(store: &Store, reveal: Reveal) {
    let strength = |id| store.get(id).as_f64().unwrap_or(1.0) as f32;
    fur_ui::holo::choose(store.get("desktop:hologram") == true);
    fur_ui::holo::effects(reveal, strength("desktop:holoGlow"), store.get("desktop:holoDots") == true);
    fur_ui::holo::frame(store.get("desktop:holoFrame") == "heavy", strength("desktop:holoLine"));
}

/// As fast as the screen.
pub const EVERY_FRAME: f32 = 240.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Motion {
    pub on: bool,
    pub speed: f32,
    pub fps: f32,
    pub duration: Duration,
    pub reveal: Reveal,
}

impl Motion {
    pub fn read(store: &Store) -> Self {
        let live = den_core::tuner::levels();
        let fps = den_core::tuner::app_fps(store, &live);
        let number = |name, fallback| store.get(name).as_f64().unwrap_or(fallback) as f32;
        let speed = number("desktop:motionSpeed", 1.0).clamp(0.25, 3.0);
        let ms = number("desktop:holoDuration", 520.0).clamp(120.0, 1200.0);
        Self {
            on: store.get("desktop:motion") != false && fps > 0.0,
            speed,
            fps,
            duration: Duration::from_millis(ms.round() as u64),
            reveal: if store.get("desktop:hologram") == true {
                Reveal::from(store.get("desktop:holoReveal").as_str().unwrap_or_default())
            } else {
                Reveal::Fade
            },
        }
    }

    pub fn arrival(self, since: Instant, now: Instant, i: usize) -> f32 {
        if !self.on {
            return 1.0;
        }
        // Keep the last card within the first half-second of the first card.
        let delay = self.duration.mul_f32(0.055).min(Duration::from_millis(32));
        progress(since + delay * i.min(14) as u32, now, self.duration)
    }

    pub fn interval(self, focused: bool, page: Page) -> Option<Duration> {
        // Settings pages need no scene clock once the controls have settled.
        (self.on && focused && matches!(page, Page::Home | Page::Animations)).then(|| self.period())
    }

    pub fn period(self) -> Duration {
        Duration::from_secs_f64(1.0 / f64::from(self.fps.max(1.0)))
    }
}

/// Replay closes from the visible position first. A click during closing
/// reverses immediately. Progress advances twice as fast when closing.
#[derive(Clone, Copy)]
pub struct Preview {
    start: Instant,
    from: f32,
    closing: bool,
}

impl Preview {
    pub fn replay(last: Option<Self>, now: Instant, motion: Motion) -> Self {
        let (from, closing) = last.map_or((1.0, false), |p| p.position(now, motion));
        Self { start: now, from, closing: !closing }
    }

    pub fn position(self, now: Instant, motion: Motion) -> (f32, bool) {
        if !motion.on {
            return (1.0, false);
        }
        let t = now.saturating_duration_since(self.start).as_secs_f32() / motion.duration.as_secs_f32();
        if self.closing {
            let left = self.from - 2.0 * t;
            if left > 0.0 { (left, true) } else { ((-left * 0.5).min(1.0), false) }
        } else {
            ((self.from + t).min(1.0), false)
        }
    }
}

pub fn preview(den: &Den) -> El<'_, Message> {
    let (arriving, k) = den.arriving(1);
    let open = den.preview.map_or(arriving, |p| p.position(den.now, den.motion).0);
    let ink = den.skin().faded(den.motion.reveal.opacity(open));
    let style = match den.motion.reveal {
        Reveal::Unfold => "Centre out",
        Reveal::Scan => "Top down",
        Reveal::Sweep => "Left to right",
        Reveal::Fade => "Fade",
    };
    let theme = den.worn().map_or(den.look.theme.as_str(), |p| p.title.as_str());
    let title = format!("{style}   ·   {theme}");
    let timing = if den.motion.on {
        let ms = den.motion.duration.as_millis();
        format!("Open {ms} ms   ·   Close {} ms", ms / 2)
    } else {
        "Motion is off".to_owned()
    };
    let sample = container(column![caps("Panel preview", ink.second), label(title, 15.0, ink.fg), label(timing, 11.0, ink.dim)].spacing(5))
        .padding([13, 18])
        .width(Fill)
        .panel(ink, 18.0);
    let replay = press(k, Tone::Main, icon::REDO, "Replay", den.motion.on.then_some(Message::Replay));
    let effects = press(k, Tone::Quiet, "", "Window effects", Some(Message::Go(Page::Animations)));
    let rates = press(k, Tone::Quiet, "", "Frame rates", Some(Message::Go(Page::Performance)));
    row![arrive(ink, open, sample), column![replay, effects, rates].align_x(Center).spacing(3)].spacing(14).align_y(Center).into()
}

/// A real short-lived surface so the compositor renders the actual effects
/// with the current GPU budget, including the closing animation.
struct SampleWindow {
    skin: fur_ui::Skin,
    labels: Vec<(&'static str, String)>,
}

impl SampleWindow {
    fn new() -> Self {
        use den_core::settings::Kind;
        let store = Store::open();
        configure(&store, Reveal::Fade);
        let mut labels = vec![];
        if den_core::hypr::request("vortex").is_ok_and(|s| s.starts_with("vortex: on")) {
            for (title, direction) in [("Open", "open"), ("Close", "close")] {
                let id = format!("hypr:plugin:vortex:{direction}_style");
                let style = store.get(&id);
                let ms = store.get(&format!("hypr:plugin:vortex:{direction}_ms"));
                if let Some(Kind::Choice { of }) = store.setting(&id).map(|s| &s.kind)
                    && let Some((_, name)) = of.iter().find(|(v, _)| *v == style)
                    && let Some(duration) = ms.as_f64()
                {
                    labels.push((title, format!("{name}   ·   {duration:.0} ms")));
                }
            }
        }
        Self { skin: fur_ui::Skin::from(&den_core::theme::palette()), labels }
    }

    fn view(&self) -> El<'_, ()> {
        let k = self.skin;
        let mut body = column![caps("Window preview", k.second)].spacing(14);
        if self.labels.is_empty() {
            body = body.push(label("Hyprland window animations", 16.0, k.fg));
        }
        for (title, style) in &self.labels {
            body = body.push(row![container(caps(title, k.accent)).width(78), label(style.as_str(), 16.0, k.fg)].align_y(Center));
        }
        body = body.push(label("Closes after 3 seconds. Click to close now.", 12.0, k.dim));
        let tile = container(body).padding(24).width(Fill).panel(k, 20.0);
        iced::widget::mouse_area(container(tile).center(Fill).padding(12)).on_press(()).into()
    }
}

pub fn sample_window() -> iced::Result {
    use iced::{Size, window};
    fur_ui::prefer_low_power();
    iced::application(SampleWindow::new, |_: &mut SampleWindow, ()| iced::exit(), SampleWindow::view)
        .title("Den · Window preview")
        .default_font(fur_ui::FONT)
        .style(|w: &SampleWindow, _| iced::theme::Style { background_color: w.skin.ink, text_color: w.skin.fg })
        .window(window::Settings {
            size: Size::new(460.0, 184.0),
            decorations: false,
            platform_specific: window::settings::PlatformSpecific { application_id: "den".into(), ..Default::default() },
            ..Default::default()
        })
        .subscription(|_| iced::time::every(Duration::from_secs(3)).map(|_| ()))
        .run()
}

#[cfg(test)]
mod tests {
    use super::*;

    const MOTION: Motion = Motion { on: true, duration: Duration::from_millis(500), speed: 1.0, fps: 25.0, reveal: Reveal::Scan };

    #[test]
    fn preview_reverses_from_its_current_position() {
        let zero = Instant::now();
        let at = |ms| zero + Duration::from_millis(ms);
        let p = Preview::replay(None, zero, MOTION);
        assert_eq!(p.position(at(125), MOTION), (0.5, true));
        assert_eq!(p.position(at(250), MOTION), (0.0, false));
        assert_eq!(p.position(at(750), MOTION), (1.0, false));
        let r = Preview::replay(Some(p), at(125), MOTION);
        assert_eq!(r.position(at(125), MOTION), (0.5, false));
        assert_eq!(r.position(at(250), MOTION), (0.75, false));
        let back = Preview::replay(Some(r), at(250), MOTION);
        assert_eq!(back.position(at(250), MOTION), (0.75, true));
        assert_eq!(back.position(at(375), MOTION), (0.25, true));
        assert_eq!(back.position(at(375), Motion { on: false, ..MOTION }), (1.0, false));
    }

    #[test]
    fn only_visible_animations_need_ticks_after_arrival() {
        let off = Motion { on: false, ..MOTION };
        let zero = Instant::now();
        assert_eq!(off.arrival(zero, zero, 9), 1.0);
        assert_eq!(MOTION.arrival(zero, zero, 0), 0.0);
        assert_eq!(MOTION.arrival(zero, zero + Duration::from_secs(1), 99), 1.0);
        assert_eq!(MOTION.interval(true, Page::Animations), Some(Duration::from_millis(40)));
        assert_eq!(MOTION.interval(false, Page::Animations), None);
        assert_eq!(MOTION.interval(true, Page::Settings("hologram")), None);
        assert_eq!(off.interval(true, Page::Home), None);
    }
}
