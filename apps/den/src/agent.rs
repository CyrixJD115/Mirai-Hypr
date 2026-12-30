//! `den agent`: give agents tasks, and the desktop's tools.

use den_core::runner::{self, ENGINES, Engine, How, Told};
use den_core::board::{self, Diary};
use den_core::events::{Reaction, Step};
use den_core::settings::Store;
use den_core::when;
use std::io::{Read, Write};
use std::time::Duration;

pub fn act(words: &[&str], json: bool) -> Result<(), String> {
    match *words {
        ["list"] => {
            let all: Vec<_> = std::thread::scope(|s| {
                let each: Vec<_> = ENGINES.iter().map(|e| s.spawn(|| runner::status(e.0))).collect();
                each.into_iter().filter_map(|t| t.join().ok()).collect()
            });
            if json {
                return crate::show(&all);
            }
            for a in all {
                let state = match (a.installed, a.connected) {
                    (false, _) => "not installed".into(),
                    (_, Some(true)) => "connected".into(),
                    (_, Some(false)) => format!("not connected; try: den agent connect {}", a.id),
                    (_, None) if a.models.is_empty() => "no model that can use tools, or not running".into(),
                    (_, None) => a.models.join(", "),
                };
                println!("{:<8} {:<12} {state}", a.id, a.title);
            }
            Ok(())
        }
        ["connect"] => {
            // Hermes also answers in messengers: that is for the user to say.
            let all: Vec<_> = ENGINES.iter().map(|e| e.0).filter(|e| !matches!(e, Engine::Hermes | Engine::Ollama) && runner::installed(*e)).collect();
            if all.is_empty() {
                return Err("none is installed that Den knows; see den agent list".into());
            }
            let bad: Vec<_> = all.into_iter().filter_map(|e| connect(e).map_err(|w| format!("{}: {w}", e.id())).err()).collect();
            if runner::installed(Engine::Hermes) && runner::status(Engine::Hermes).connected == Some(false) {
                println!("Hermes can have them, too, and then also in its messengers: den agent connect hermes");
            }
            if bad.is_empty() { Ok(()) } else { Err(bad.join("\n")) }
        }
        ["connect", ref names @ ..] => {
            let all = names.iter().map(|n| Engine::named(n)).collect::<Result<Vec<_>, _>>()?;
            all.into_iter().try_for_each(connect)
        }
        ["disconnect", name] => runner::connect(Engine::named(name)?, false).map(|_| ()),
        ["runs"] => {
            let all = runner::runs(30);
            if json {
                return crate::show(&all);
            }
            all.iter().for_each(|r| println!("{:<7} {:<16} {}\n        {}", r.how.engine.id(), r.by, first(&r.task), if r.ok { first(&r.words) } else { format!("failed: {}", first(&r.words)) }));
            Ok(())
        }
        ["run", ref rest @ ..] => run(rest, json),
        ["plan", when, ref rest @ ..] => {
            let t = read(rest)?;
            if t.session.is_some() || t.dir.is_some() || t.by.is_some() {
                return Err("a planned task has only --with, --model, --trust and --minutes".into());
            }
            let mut s = Store::open();
            let mut all = s.reactions().to_vec();
            let r = board::plan(&all, when, &t.task, t.how)?;
            runner::possible(&t_how(&r))?;
            let (id, name) = (r.id.clone(), r.name.clone());
            all.push(r);
            s.set_reactions(&format!("Plan {name}"), &all)?;
            let plan = board::plans(&all, &Diary::default(), when::now()).into_iter().find(|p| p.id == id).ok_or("it is not there")?;
            if json { crate::show(&plan) } else { println!("{id}: {}", plan.next); Ok(()) }
        }
        ["plans"] => {
            let all = board::plans(Store::open().reactions(), &Diary::open(), when::now());
            if json {
                return crate::show(&all);
            }
            all.iter().for_each(|p| println!("{:<4} {:<18} {:<20} {:<7} {}", p.id, p.when, if p.off { "off" } else if p.next.is_empty() { "over" } else { &p.next }, p.how.engine.id(), first(&p.task)));
            Ok(())
        }
        [word @ ("on" | "off" | "forget"), id] => {
            let mut s = Store::open();
            let mut all = s.reactions().to_vec();
            let i = planned(&all, id)?;
            let name = if word == "forget" { format!("Removing {}", all.remove(i).name) } else { all[i].off = word == "off"; format!("{} {word}", all[i].name) };
            s.set_reactions(&name, &all)
        }
        ["now", id] => {
            let all = Store::open().reactions().to_vec();
            let r = &all[planned(&all, id)?];
            if board::working().iter().any(|w| w.1.by == r.name) {
                return Err("it is at work already".into());
            }
            for s in &r.steps {
                if let Step::Agent { task, how } = s {
                    finish(&r.name, runner::run(how, &r.name, task, None, None, &mut |_| {}), true)?;
                }
            }
            Ok(())
        }
        ["stop", id] => board::stop(id),
        ["answer", id, word] => board::answer(id, word),
        ["back", id, at] => Store::open().take_back(id, at.parse().map_err(|_| "that is no time")?).map(|n| println!("undone: {n}")),
        ["board"] => crate::show(&board::look()),
        ["board", "follow"] => follow(),
        _ => Err("usage: den agent list | connect [NAME…] | disconnect NAME | runs | run [--with NAME] [--model M] [--trust safe|ask|trust] [--minutes N] [--resume CHAT] [--in FOLDER] TASK | plan WHEN [--with …] TASK | plans | on ID | off ID | now ID | forget ID | board | stop ID".into()),
    }
}

fn connect(e: Engine) -> Result<(), String> {
    if e != Engine::Ollama && !runner::installed(e) {
        return Err(format!("{} is not installed", e.title()));
    }
    let guide = runner::connect(e, true)?;
    println!("{} has the desktop's tools from its next start", e.title());
    match guide {
        Ok(file) => println!("  its guide: {}", file.display()),
        Err(why) => println!("  no guide: {why}"),
    }
    if e == Engine::Hermes {
        println!("  So does every Hermes chat, also by messenger. What it may do: Den → Agents, as \"Hermes\"");
    }
    Ok(())
}

fn first(s: &str) -> String {
    s.lines().next().unwrap_or_default().chars().take(100).collect()
}

fn planned(all: &[Reaction], id: &str) -> Result<usize, String> {
    all.iter().position(|r| r.id == id && r.on == "time" && r.steps.iter().any(|s| matches!(s, Step::Agent { .. }))).ok_or_else(|| format!("there is no plan '{id}'; see den agent plans"))
}

fn t_how(r: &Reaction) -> How {
    r.steps.iter().find_map(|s| if let Step::Agent { how, .. } = s { Some(how.clone()) } else { None }).unwrap_or_default()
}

/// The board as a line whenever something on it is new, until nobody reads.
fn follow() -> Result<(), String> {
    const LOOK: Duration = Duration::from_millis(250);
    let mut last = String::new();
    loop {
        let stamp = board::stamp();
        let now = serde_json::to_string(&board::look()).map_err(|e| e.to_string())?;
        // An empty line finds out that the reader is gone.
        let mut out = std::io::stdout().lock();
        if writeln!(out, "{}", if now == last { "" } else { &now }).and_then(|()| out.flush()).is_err() {
            return Ok(());
        }
        drop(out);
        last = now;
        // Again after a while in any case: the clock goes on, and a program may just be gone.
        for _ in 0..20 {
            std::thread::sleep(LOOK);
            if board::stamp() != stamp {
                break;
            }
        }
    }
}

fn finish(name: &str, end: Result<String, String>, tell: bool) -> Result<(), String> {
    if tell {
        let _ = den_core::agents::notify(name, end.as_ref().unwrap_or_else(|e| e), &[], false, Duration::ZERO);
    }
    end.map(|w| println!("{w}"))
}

/// What stands on the command line.
struct Task<'a> {
    how: How,
    by: Option<String>,
    session: Option<&'a str>,
    dir: Option<std::path::PathBuf>,
    tell: bool,
    task: String,
}

fn read<'a>(words: &[&'a str]) -> Result<Task<'a>, String> {
    let (mut how, mut by, mut session, mut dir, mut tell, mut rest) = (How::default(), None, None, None, false, words);
    while let [flag, more @ ..] = rest && flag.starts_with("--") {
        rest = more;
        if *flag == "--" {
            break;
        }
        if *flag == "--tell" {
            tell = true;
            continue;
        }
        let [value, more @ ..] = rest else { return Err(format!("{flag} needs a value")) };
        rest = more;
        match *flag {
            "--with" => how.engine = Engine::named(value)?,
            "--model" => how.model = (*value).into(),
            "--trust" => how.trust = runner::trust_named(value)?,
            "--minutes" => how.minutes = value.parse().ok().filter(|m| *m > 0).ok_or("say the minutes as a number")?,
            "--resume" => session = Some(*value),
            "--in" => dir = Some(std::path::absolute(value).map_err(|e| e.to_string())?),
            "--as" => by = Some((*value).to_owned()),
            _ => return Err(format!("there is no option {flag}")),
        }
    }
    let mut task = rest.join(" ");
    if task == "-" {
        task.clear();
        std::io::stdin().read_to_string(&mut task).map_err(|e| e.to_string())?;
    }
    Ok(Task { how, by, session, dir, tell, task })
}

fn run(words: &[&str], json: bool) -> Result<(), String> {
    let Task { how, by, session, dir, tell, task } = read(words)?;
    let by = by.unwrap_or_else(|| format!("{} task", how.engine.id()));
    let end = runner::run(&how, &by, &task, session, dir.as_deref(), &mut |t| {
        // Each step at once: the shell reads along.
        let mut out = std::io::stdout().lock();
        let _ = if json {
            writeln!(out, "{}", serde_json::to_string(t).expect("plain data"))
        } else if let Told::Tool { name } = t {
            writeln!(std::io::stderr(), "· {name}")
        } else {
            Ok(())
        };
        let _ = out.flush();
    });
    match end {
        Ok(_) if json => Ok(()),
        end => finish(&by, end, tell),
    }
}
