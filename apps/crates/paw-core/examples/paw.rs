//! The engine without a window, for its tests: `paw all --no-window`.

use paw_core::{Call, Next};

fn main() -> std::process::ExitCode {
    let words: Vec<String> = std::env::args().skip(1).collect();
    if words == ["things"] {
        println!("{}", paw_core::call::things().expect("Hyprland answers"));
        return std::process::ExitCode::SUCCESS;
    }
    // How long the picture takes that choosing begins with.
    if words == ["time"] {
        for _ in 0..10 {
            let began = std::time::Instant::now();
            let shot = paw_core::take::take(&paw_core::What::Everything, &paw_core::How::default()).expect("a picture");
            println!("{}x{} {} ms", shot.image.width(), shot.image.height(), began.elapsed().as_millis());
        }
        return std::process::ExitCode::SUCCESS;
    }
    match Call::read(&words).and_then(Call::go) {
        Ok(Next::Done(said)) => {
            if !said.is_empty() { println!("{said}") }
            std::process::ExitCode::SUCCESS
        }
        Ok(_) => {
            eprintln!("that needs a window");
            std::process::ExitCode::from(2)
        }
        Err(e) => {
            eprintln!("pawprint: {e}");
            std::process::ExitCode::FAILURE
        }
    }
}
