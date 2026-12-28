//! Fyzen is optional. Its defaults live in Den even before it is installed.

use crate::app::{Den, Message};
use fur_ui::holo::Panel;
use fur_ui::widgets::{El, Tone, arrive, label, press};
use iced::widget::{column, container, row};
use iced::{Center, Fill};
use std::env;
use std::os::unix::fs::PermissionsExt;
use std::path::PathBuf;
use std::process::{Command, Stdio};

pub const ICON: &str = "\u{F024B}";

#[derive(Clone, Debug, Default)]
pub enum Status {
    #[default]
    Checking,
    Missing,
    Installed {
        path: PathBuf,
        title: String,
    },
}

pub fn detect() -> Status {
    let path = env::var_os("PATH").unwrap_or_default();
    let local = env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/bin"));
    // Never probe a program in the current folder via a relative PATH entry.
    let binary = env::split_paths(&path)
        .chain(local)
        .filter(|dir| dir.is_absolute())
        .map(|dir| dir.join("fyzen-explorer"))
        .find(|file| {
            file.metadata()
                .is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
        });
    let Some(path) = binary else {
        return Status::Missing;
    };
    let title = Command::new(&path)
        .arg("--version")
        .output()
        .ok()
        .filter(|out| out.status.success())
        .and_then(|out| String::from_utf8(out.stdout).ok())
        .map(|s| s.trim().to_owned())
        .filter(|s| s.starts_with("Fyzen Explorer ") && s.lines().count() == 1 && s.len() <= 48)
        .unwrap_or_else(|| "Fyzen Explorer installed".to_owned());
    Status::Installed { path, title }
}

impl Status {
    pub fn launch(&self, args: &[&str]) -> Result<(), String> {
        let Self::Installed { path, .. } = self else {
            return Err("Fyzen Explorer is unavailable".into());
        };
        let mut child = Command::new(path)
            .args(args)
            .stdin(Stdio::null())
            .spawn()
            .map_err(|e| format!("Could not open Fyzen Explorer. {e}"))?;
        // Reap the process without keeping Den's event loop alive until it closes.
        std::thread::spawn(move || {
            let _ = child.wait();
        });
        Ok(())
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
        Status::Installed { title, .. } => (
            title.as_str(),
            "Fyzen’s own settings take priority. Choose “Follow Den” in Fyzen to use these defaults.",
        ),
    };
    let ready = matches!(den.fyzen, Status::Installed { .. });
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
