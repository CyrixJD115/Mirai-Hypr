//! `den watch`: runs beside the shell and does what the user's reactions say.

use den_core::extras::{Playing, Playtime};
use den_core::board::{self, Diary};
use den_core::{agents, gaming, runner, when};
use den_core::events::{Brake, Event, Events, Reaction, Step};
use den_core::settings::Store;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::{Duration, Instant};

/// Agents that reactions started and that still work.
static BUSY: AtomicUsize = AtomicUsize::new(0);

struct Seat;

impl Seat {
    const ALL: usize = 2;

    fn take() -> Option<Self> {
        let seat = Self; // gives its place back when there was none
        (BUSY.fetch_add(1, Ordering::AcqRel) < Self::ALL).then_some(seat)
    }
}

impl Drop for Seat {
    fn drop(&mut self) {
        BUSY.fetch_sub(1, Ordering::AcqRel);
    }
}

fn say(title: &str, words: &str) {
    let _ = agents::notify(title, words, &[], false, Duration::ZERO);
}

fn step(r: &Reaction, s: &Step, e: &Event) -> Result<(), String> {
    match s {
        Step::Set { id, value } => {
            let mut store = Store::open();
            store.by.clone_from(&r.name);
            if value.is_null() { store.reset(id) } else { store.set(id, value.clone()) }
        }
        Step::Theme { name } => crate::theme(name, &r.name),
        Step::Notify { words } => {
            say(&r.name, words);
            Ok(())
        }
        Step::Run { command } => {
            // The event goes in as variables, never into the command's text.
            let mut c = Command::new("sh");
            c.args(["-c", command]).env("DEN_EVENT", e.kind).env("DEN_WHAT", &e.what).env("DEN_TITLE", &e.title).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
            let mut child = c.spawn().map_err(|e| e.to_string())?;
            std::thread::spawn(move || child.wait());
            Ok(())
        }
        Step::Agent { task, how } => {
            let seat = Seat::take().ok_or("two agents are at work already; this one was left out")?;
            let task = format!("{task}\n\n(You were started by a reaction on the user's desktop. The event, as data: {})", serde_json::to_string(e).map_err(|e| e.to_string())?);
            let (name, how) = (r.name.clone(), how.clone());
            std::thread::spawn(move || {
                let end = runner::run(&how, &name, &task, None, None, &mut |_| {});
                drop(seat);
                say(&name, &end.unwrap_or_else(|e| e));
            });
            Ok(())
        }
    }
}

fn react(r: &Reaction, e: &Event) {
    for s in &r.steps {
        if let Err(why) = step(r, s, e) {
            say(&r.name, &why);
            break;
        }
    }
}

/// One backup a day, once the computer has been on for a while.
fn daily() {
    use den_core::system::{back_up, backup_dir, backups};
    if Store::open().get("desktop:dailyBackup") != true {
        return;
    }
    let dir = backup_dir();
    let young = |n: &str| dir.join(format!("{n}.tar.zst")).metadata().and_then(|m| m.modified()).is_ok_and(|t| t.elapsed().is_ok_and(|e| e < Duration::from_secs(20 * 3600)));
    if !backups(&dir).iter().any(|(n, _)| n.ends_with("-daily") && young(n)) && let Err(e) = back_up(&den_core::config_dir(), &dir, "daily") {
        say("Backup", &e);
    }
}

/// Keep game settings separate from the clock. A profile, cap or exclusion
/// can change while the window is still focused (for example, via Super+G).
#[derive(Default)]
struct Games {
    power: gaming::power::Power,
    thermal: gaming::thermal::Thermal,
    effects: Option<bool>,
    told: Option<bool>,
    last: Option<Instant>,
    problem: Option<String>,
}

impl Games {
    fn sync(&mut self, s: &mut Store, clock: &mut Played, event: Option<&Event>) {
        let changed = s.is_stale();
        let relevant = event.is_some_and(|e| matches!(e.kind,
            "fullscreen" | "window-focus" | "window-close" | "workspace" | "power" | "monitor-add" | "monitor-remove" | "display-change"));
        // Recheck occasionally for games that only set their Wayland content
        // type after launch and for missed focus/display events.
        if !changed && !relevant && self.last.is_some_and(|t| t.elapsed() < Duration::from_secs(5)) {
            return;
        }
        let first = self.last.is_none();
        self.last = Some(Instant::now());
        if changed { s.read_again(); }
        if event.is_some_and(|e| e.kind == "display-change" && e.what == "configreloaded") {
            self.effects = None;
        }
        let mut problems = Vec::new();
        let game = match gaming::playing(s) {
            Ok(g) => g,
            Err(e) => {
                problems.push(e);
                None
            }
        };
        let found = game.is_some();
        clock.front(game);
        // Motion and sound also have independent game preferences.
        if self.told != Some(found) && crate::tell_shell(&["live", "game", if found { "true" } else { "false" }]).is_ok() {
            self.told = Some(found);
        }
        let active = found && s.get("desktop:gameMode") == true;
        let reduce = active && s.get("desktop:gameEffects") == true;
        if self.effects != Some(reduce) {
            match gaming::effects(reduce) {
                Ok(()) => self.effects = Some(reduce),
                Err(e) => problems.push(e),
            }
        }
        let request = active.then(|| gaming::profile(s));
        if let Err(e) = self.power.sync(request.as_deref()) { problems.push(e); }

        // A monitor-relative cap follows focus and mode changes. A fixed cap
        // needs no display query. Never touch the user's global MangoHud file.
        let relative = matches!(s.get("desktop:gameCap").as_str(), Some("refresh" | "vrr" | "half"));
        let dynamic = s.get("desktop:gameThermal") == true;
        if first || changed || relative || dynamic {
            let temp = self.thermal.temperature(s, found);
            let monitors = if relative { gaming::monitors() } else { Vec::new() };
            if let Err(e) = gaming::launch::sync(s, gaming::reference(s, &monitors), temp) {
                problems.push(e);
            }
        }
        let problem = (!problems.is_empty()).then(|| problems.join("\n"));
        if problem != self.problem {
            if let Some(e) = &problem {
                eprintln!("den: game mode: {e}");
                say("Game mode", e);
            }
            self.problem = problem;
        }
    }
}

/// Counts how long each game is in front.
struct Played {
    all: Playtime,
    last: Instant,
}

impl Played {
    fn front(&mut self, game: Option<String>) {
        if self.all.now.as_ref().map(|n| &n.name) == game.as_ref() {
            return;
        }
        self.count();
        let since = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
        self.all.now = game.map(|name| Playing { name, since });
        self.save();
    }

    fn count(&mut self) {
        // Asleep for a while is not played for a while.
        let gone = self.last.elapsed().as_secs();
        self.last = Instant::now();
        self.all.add(&day(), gone.min(180));
    }

    fn save(&self) {
        if let Err(e) = self.all.save() {
            eprintln!("den: play time: {e}");
        }
    }
}

fn day() -> String {
    Command::new("date").arg("+%F").output().map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned()).unwrap_or_default()
}

/// The lights follow the theme. Slow hardware must not hold up the rest.
fn lights(seen: &mut Option<String>) {
    let accent = den_core::theme::palette().accent;
    if seen.as_ref() == Some(&accent) || Store::open().get("desktop:lights") != true {
        return;
    }
    *seen = Some(accent.clone());
    std::thread::spawn(move || {
        if let Err(e) = den_core::extras::light(&accent) {
            say("Lights", &e);
        }
    });
}

pub fn run() -> Result<(), String> {
    // Each shell starts one. Those of shells that are gone would do everything a second time.
    if !den_core::job::end_with_parent() {
        return Ok(());
    }
    let mut events = Events::listen()?;
    let _ = Command::new(std::env::current_exe().map_err(|e| e.to_string())?).args(["widget", "adopt"]).status();
    std::thread::spawn(den_core::tuner::run);
    let mut brake = Brake::default();
    let mut store = Store::open();
    let mut all = store.reactions().to_vec();
    let file = den_core::config_dir().join("furarchy/reactions.json");
    let changed = || file.metadata().and_then(|m| m.modified()).ok();
    let mut seen = changed();
    let mut turned = Instant::now();
    let mut kept = Instant::now();
    let (mut games, mut glow, mut looked) = (Games::default(), None, Instant::now());
    let mut clock = Played { all: Playtime::load(), last: Instant::now() };
    let mut minute = 0;
    games.sync(&mut store, &mut clock, None);
    let mut lit = false;
    den_core::screens::never_dark(store.screens(), &mut lit);
    loop {
        let e = events.next(Duration::from_secs(1))?;
        if e.as_ref().is_some_and(|e| matches!(e.kind, "monitor-add" | "monitor-remove")) {
            // Hyprland moves the workspaces first.
            std::thread::sleep(Duration::from_millis(400));
            den_core::screens::never_dark(Store::open().screens(), &mut lit);
        }
        games.sync(&mut store, &mut clock, e.as_ref());
        if looked.elapsed() >= Duration::from_secs(15) {
            looked = Instant::now();
            lights(&mut glow);
        }
        if clock.all.now.is_some() && clock.last.elapsed() >= Duration::from_secs(60) {
            clock.count();
            clock.save();
        }
        if kept.elapsed() >= Duration::from_secs(600) {
            kept = Instant::now();
            daily();
        }
        if turned.elapsed() >= Duration::from_secs(300) {
            let mut s = Store::open();
            let every = s.get("desktop:rotate").as_f64().unwrap_or(0.0);
            // A little early is better than a whole minute late.
            if every > 0.0 && turned.elapsed().as_secs_f64() + 30.0 >= every * 60.0 {
                turned = Instant::now();
                if let Err(e) = den_core::walls::next(&mut s, true) {
                    eprintln!("den: {e}");
                }
            }
        }
        let now = when::now();
        if e.is_none() && now == minute {
            continue;
        }
        if changed() != seen {
            seen = changed();
            all = Store::open().reactions().to_vec();
        }
        // Times go by the calendar and not by the event, which a sleep leaves out.
        if now != minute {
            minute = now;
            let e = Event { kind: "time", what: when::clock(now), title: String::new() };
            let working = board::working();
            let seats = Seat::ALL.saturating_sub(BUSY.load(Ordering::Acquire));
            let taken = std::cell::Cell::new(0);
            let due = Diary::claim(&all, now, |r| {
                let free = taken.get() < seats && !working.iter().any(|w| w.1.by == r.name);
                taken.set(taken.get() + usize::from(free && board::is_task(r)));
                free
            });
            due.into_iter().for_each(|r| react(r, &e));
        }
        let Some(e) = e else { continue };
        for r in all.iter().filter(|r| !r.off && r.on != "time" && r.on == e.kind && e.is(&r.about)) {
            if brake.may(&r.id, Instant::now()) {
                react(r, &e);
            } else {
                eprintln!("den: '{}' sets itself off again and again; left out", r.name);
            }
        }
    }
}
