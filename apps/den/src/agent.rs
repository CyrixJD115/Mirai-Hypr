//! `den agent`: give agents tasks, and the desktop's tools.

use den_core::runner::{self, ENGINES, Engine, How, Told};
use std::io::{Read, Write};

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
        ["connect", name] => {
            let e = Engine::named(name)?;
            runner::connect(e, true)?;
            println!("{name} has the desktop's tools from its next start");
            if e == Engine::Hermes {
                println!("So does every Hermes chat, also by messenger. What it may do: Den → Agents, as \"Hermes\"");
            }
            Ok(())
        }
        ["disconnect", name] => runner::connect(Engine::named(name)?, false),
        ["runs"] => {
            let all = runner::runs(30);
            if json {
                return crate::show(&all);
            }
            all.iter().for_each(|r| println!("{:<7} {:<16} {}\n        {}", r.how.engine.id(), r.by, first(&r.task), if r.ok { first(&r.words) } else { format!("failed: {}", first(&r.words)) }));
            Ok(())
        }
        ["run", ref rest @ ..] => run(rest, json),
        _ => Err("usage: den agent list | connect NAME | disconnect NAME | runs | run [--with NAME] [--model M] [--trust safe|ask|trust] [--minutes N] [--resume CHAT] [--in FOLDER] TASK".into()),
    }
}

fn first(s: &str) -> String {
    s.lines().next().unwrap_or_default().chars().take(100).collect()
}

fn run(words: &[&str], json: bool) -> Result<(), String> {
    let (mut how, mut by, mut session, mut dir, mut rest) = (How::default(), None, None, None, words);
    while let [flag, more @ ..] = rest && flag.starts_with("--") {
        rest = more;
        if *flag == "--" {
            break;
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
        Ok(words) => {
            println!("{words}");
            Ok(())
        }
        Err(e) => Err(e),
    }
}
