//! Pawprint: pictures and films of the screen. What needs no window is done by
//! `paw_core::call`; here is the rest: to choose, to mark, to film, and the start window.

mod files;
mod film;
mod home;
mod look;
mod paw;
mod sheet;
mod still;

use paw_core::call::{Call, Next};
use std::process::{Command, ExitCode, Stdio};

fn sorry(e: &str) -> ExitCode {
    eprintln!("pawprint: {e}");
    let _ = Command::new("notify-send").args(["-a", "Pawprint", "That did not work", "--", e]).stdin(Stdio::null()).status();
    ExitCode::FAILURE
}

fn main() -> ExitCode {
    let began = std::time::Instant::now();
    let words: Vec<String> = std::env::args().skip(1).collect();
    // What there is on the screens, for scripts and agents.
    if words == ["things"] {
        return match paw_core::call::things() {
            Ok(all) => {
                println!("{all}");
                ExitCode::SUCCESS
            }
            Err(e) => sorry(&e),
        };
    }
    // First of all what needs no window: one that holds a film must not touch the graphics card.
    let next = Call::read(&words).and_then(|call| Ok((call.clone(), call.go()?)));
    let (call, next) = match next {
        Ok((_, Next::Done(said))) => {
            if !said.is_empty() {
                println!("{said}");
            }
            return ExitCode::SUCCESS;
        }
        Ok(n) => n,
        Err(e) => return sorry(&e),
    };
    den_core::light::begin();
    match paw::Paw::new(call) {
        Ok(p) => paw::run(p, next, began),
        Err(e) => sorry(&e),
    }
}
