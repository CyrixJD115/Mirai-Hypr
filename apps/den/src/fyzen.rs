//! Fyzen Explorer's card above its settings.

use crate::app::{Den, Message};
use den_core::fyzen::Fyzen;
use fur_ui::holo::Panel;
use fur_ui::widgets::{El, Tone, arrive, label, press};
use iced::widget::{column, container, row};
use iced::{Center, Fill};
use std::process::Command;

pub const ICON: &str = "\u{F024B}";

#[derive(Clone, Debug, Default)]
pub enum Status {
    #[default]
    Checking,
    Missing,
    Installed(Fyzen),
}

pub fn detect() -> Status {
    den_core::fyzen::find().map_or(Status::Missing, Status::Installed)
}

impl Status {
    pub fn launch(&self, args: &[&str]) -> Result<(), String> {
        let Self::Installed(f) = self else {
            return Err("Fyzen Explorer is unavailable".into());
        };
        f.launch(args, |path| Command::new(path))
    }
}

pub fn card(den: &Den) -> El<'_, Message> {
    let (a, k) = den.arriving(1);
    let (title, hint) = match &den.fyzen {
        Status::Checking => ("Checking for Fyzen Explorer…", ""),
        Status::Missing => (
            "Fyzen Explorer isn't installed",
            "You can set defaults here before installing it.",
        ),
        Status::Installed(f) => (
            f.title.as_str(),
            "Fyzen’s own settings take priority. Choose “Follow Den” in Fyzen to use these defaults.",
        ),
    };
    let ready = matches!(den.fyzen, Status::Installed(_));
    let settings = press(
        k,
        Tone::Quiet,
        "\u{F0493}",
        "Fyzen settings",
        ready.then_some(Message::OpenFyzen(&["--settings"])),
    );
    let open = press(
        k,
        Tone::Main,
        ICON,
        "Open Fyzen",
        ready.then_some(Message::OpenFyzen(&[])),
    );
    let info = column![label(title, 15.0, k.fg), label(hint, 12.0, k.dim)]
        .spacing(5)
        .width(Fill);
    let actions = row![settings, open].spacing(6).align_y(Center);
    let content: El<'_, Message> = if den.size.width < 990.0 {
        column![info, actions].spacing(12).into()
    } else {
        row![info, actions].spacing(14).align_y(Center).into()
    };
    arrive(
        k,
        a,
        container(content)
            .padding([16, 24])
            .width(Fill)
            .panel(k, 22.0),
    )
}
