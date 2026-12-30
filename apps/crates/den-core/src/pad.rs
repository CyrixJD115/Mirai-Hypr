//! A controller's buttons, for the game bar: `den pad` says `left`, `right` and
//! `back`; `den pad all` says every button that goes through panels. While it runs
//! the game does not get them.

use std::io::Read;
use std::os::fd::AsRawFd;

const EVENT: usize = 24; // struct input_event on 64 bits

/// The event files of all controllers, from the kernel's list.
fn found(list: &str) -> Vec<String> {
    let of = |block: &str| {
        let names: Vec<&str> = block.lines().find_map(|l| l.strip_prefix("H: Handlers="))?.split_whitespace().collect();
        names.iter().any(|n| n.starts_with("js")).then(|| names.iter().find(|n| n.starts_with("event")).map(|n| format!("/dev/input/{n}")))?
    };
    list.split("\n\n").filter_map(of).collect()
}

/// LB, RB, the cross to the left and right, and B.
fn means(raw: &[u8]) -> Option<&'static str> {
    let kind = u16::from_ne_bytes([raw[16], raw[17]]);
    let code = u16::from_ne_bytes([raw[18], raw[19]]);
    let value = i32::from_ne_bytes([raw[20], raw[21], raw[22], raw[23]]);
    match (kind, code, value) {
        (1, 310 | 546, 1) | (3, 16, -1) => Some("left"),
        (1, 311 | 547, 1) | (3, 16, 1) => Some("right"),
        (1, 305, 1) => Some("back"),
        _ => None,
    }
}

/// The whole pad: the cross, the four buttons, both shoulders and Start.
fn all(raw: &[u8]) -> Option<&'static str> {
    let kind = u16::from_ne_bytes([raw[16], raw[17]]);
    let code = u16::from_ne_bytes([raw[18], raw[19]]);
    let value = i32::from_ne_bytes([raw[20], raw[21], raw[22], raw[23]]);
    match (kind, code, value) {
        (3, 16, -1) | (1, 546, 1) => Some("left"),
        (3, 16, 1) | (1, 547, 1) => Some("right"),
        (3, 17, -1) | (1, 544, 1) => Some("up"),
        (3, 17, 1) | (1, 545, 1) => Some("down"),
        (1, 304, 1) => Some("take"),
        (1, 305, 1) => Some("back"),
        (1, 307, 1) => Some("copy"),
        (1, 308, 1) => Some("remove"),
        (1, 310, 1) => Some("previous"),
        (1, 311, 1) => Some("next"),
        (1, 314, 1) => Some("edit"),
        (1, 315, 1) => Some("menu"),
        _ => None,
    }
}

fn follow(path: &str, means: fn(&[u8]) -> Option<&'static str>) {
    let Ok(mut f) = std::fs::File::open(path) else { return };
    const GRAB: libc::c_ulong = 0x4004_4590; // EVIOCGRAB; ends when the file is closed
    // SAFETY: the descriptor is open, and this request takes a plain number.
    unsafe { libc::ioctl(f.as_raw_fd(), GRAB as _, 1) };
    let mut raw = [0; EVENT];
    while f.read_exact(&mut raw).is_ok() {
        if let Some(what) = means(&raw) {
            println!("{what}");
        }
    }
}

pub fn run(every: bool) -> ! {
    let means = if every { all } else { means };
    let mut known: Vec<(String, std::thread::JoinHandle<()>)> = vec![];
    loop {
        known.retain(|(_, t)| !t.is_finished());
        for path in found(&std::fs::read_to_string("/proc/bus/input/devices").unwrap_or_default()) {
            if !known.iter().any(|(p, _)| *p == path) {
                let p = path.clone();
                known.push((path, std::thread::spawn(move || follow(&p, means))));
            }
        }
        std::thread::sleep(std::time::Duration::from_secs(2));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn controllers_and_their_buttons() {
        let list = "N: Name=\"Keyboard\"\nH: Handlers=sysrq kbd event3 \n\nN: Name=\"Pad\"\nH: Handlers=event21 js0 \n";
        assert_eq!(found(list), ["/dev/input/event21"]);
        let event = |kind: u16, code: u16, value: i32| [vec![0; 16], kind.to_ne_bytes().to_vec(), code.to_ne_bytes().to_vec(), value.to_ne_bytes().to_vec()].concat();
        assert_eq!([means(&event(1, 310, 1)), means(&event(1, 310, 0)), means(&event(3, 16, 1)), means(&event(1, 305, 1))], [Some("left"), None, Some("right"), Some("back")]);
        assert_eq!([all(&event(3, 17, -1)), all(&event(3, 17, 0)), all(&event(1, 304, 1)), all(&event(1, 546, 1))], [Some("up"), None, Some("take"), Some("left")]);
    }
}
