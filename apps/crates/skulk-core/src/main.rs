//! skulkd: Skulk's engine and its command line.
use serde_json::{Value, json};
use skulk_core::hub;
use std::{
    io::{self, BufRead, BufReader, Write},
    process::ExitCode,
};

const HELP: &str = "skulkd: what this computer's network does, and the world's
  skulkd now                   Connections right now, the busiest first
  skulkd ports                 Which programs can be reached, and from where
  skulkd tailnet               Machines in the tailnet and where they are
  skulkd trace ADDRESS         The way there, router by router
  skulkd past [TEXT]           Places contacted before
  skulkd feed                  Everything as lines of JSON; takes questions on its input
  skulkd serve [--idle N]      The engine itself; the others start it when needed
Add --json to see the raw answer.";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let raw = args.iter().any(|a| a == "--json");
    let words: Vec<&str> = args.iter().map(String::as_str).filter(|a| *a != "--json").collect();
    if !matches!(words.first(), Some(&("serve" | "feed"))) {
        // As other commands: `skulkd ports | head` ends quietly. Not for the
        // engine, which must outlive a client that hangs up.
        // SAFETY: nothing else has been started yet.
        unsafe { libc::signal(libc::SIGPIPE, libc::SIG_DFL) };
    }
    let result = match words[..] {
        ["serve"] => hub::serve(0),
        ["serve", "--idle", n] => hub::serve(n.parse().unwrap_or(20)),
        ["feed"] => feed(),
        ["now"] => wait_for("net", raw, print_net),
        ["ports"] => wait_for("net", raw, print_ports),
        ["tailnet"] => wait_for("tail", raw, print_tail),
        ["trace", to] => question(json!({"ask": "find", "text": to}), true, |v| {
            let ip = v["list"][0]["ip"].as_str().unwrap_or(to).to_owned();
            let _ = question(json!({"ask": "trace", "ip": ip}), raw, print_way);
        }),
        ["past"] => question(json!({"ask": "history", "text": ""}), raw, print_past),
        ["past", text] => question(json!({"ask": "history", "text": text}), raw, print_past),
        _ => {
            println!("{HELP}");
            return ExitCode::from(if matches!(words[..], ["help" | "--help" | "-h"]) { 0 } else { 2 });
        }
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        // A pipe that was closed is no failure.
        Err(e) if e.kind() == io::ErrorKind::BrokenPipe => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("skulkd: {e}");
            ExitCode::FAILURE
        }
    }
}

fn feed() -> io::Result<()> {
    let s = hub::connect()?;
    let mut to = s.try_clone()?;
    std::thread::spawn(move || {
        for line in io::stdin().lock().lines().map_while(Result::ok) {
            if writeln!(to, "{line}").is_err() {
                break;
            }
        }
        // Whoever read us is gone.
        std::process::exit(0);
    });
    let mut out = io::stdout().lock();
    for line in BufReader::new(s).lines() {
        writeln!(out, "{}", line?)?;
        out.flush()?;
    }
    Err(io::Error::other("the engine stopped"))
}
fn wait_for(topic: &str, raw: bool, print: fn(&Value)) -> io::Result<()> {
    // The second one: the first may be from before the rates were known.
    let mut left = 3;
    for line in BufReader::new(hub::connect()?).lines() {
        let v: Value = serde_json::from_str(&line?)?;
        if v["on"] == topic {
            left -= 1;
            if left == 0 {
                if raw { println!("{v}") } else { print(&v) }
                return Ok(());
            }
        }
    }
    Err(io::Error::other("the engine stopped"))
}
fn question(mut q: Value, raw: bool, print: impl Fn(&Value)) -> io::Result<()> {
    let mut s = hub::connect()?;
    q["id"] = json!(1);
    writeln!(s, "{q}")?;
    for line in BufReader::new(s).lines() {
        let v: Value = serde_json::from_str(&line?)?;
        if v["on"] == "reply" {
            if raw && q["ask"] != "find" { println!("{v}") } else { print(&v) }
            return Ok(());
        }
    }
    Err(io::Error::other("the engine stopped"))
}
fn s(v: &Value) -> &str {
    v.as_str().unwrap_or("")
}
fn speed(v: &Value) -> String {
    let b = v.as_f64().unwrap_or(0.);
    if b < 1e3 { format!("{b:.0} B/s") } else if b < 1e6 { format!("{:.0} kB/s", b / 1e3) } else { format!("{:.1} MB/s", b / 1e6) }
}
fn place(v: &Value) -> String {
    match (s(&v["city"]), s(&v["cc"])) { ("", cc) => cc.to_owned(), (c, "") => c.to_owned(), (c, cc) => format!("{c}, {cc}") }
}
fn print_net(v: &Value) {
    println!("↓ {}   ↑ {}", speed(&v["down"]), speed(&v["up"]));
    for h in v["hosts"].as_array().into_iter().flatten().filter(|h| h["live"] == true) {
        let name = if s(&h["name"]).is_empty() { s(&h["ip"]) } else { s(&h["name"]) };
        let apps: Vec<&str> = h["apps"].as_array().into_iter().flatten().map(s).collect();
        let rate = if h["uncounted"] == true && h["down"] == 0.0 { "UDP".into() } else { format!("↓{} ↑{}", speed(&h["down"]), speed(&h["up"])) };
        let note = if h["bad"] == true { s(&h["flag"]) } else if h["lie"] == true { "nearer than it says" } else { "" };
        println!("{name:<44.44} {:<26.26} {rate:<24} {:<22.22} {note}", place(h), apps.join(", "));
    }
}
fn print_ports(v: &Value) {
    for p in v["ports"].as_array().into_iter().flatten() {
        let reach = match s(&p["reach"]) { "all" => "everyone nearby", "network" => "one network", "tailnet" => "the tailnet", _ => "only this computer" };
        println!("{:>5}/{:<4} {reach:<20} {:<18} {}", p["port"], s(&p["proto"]), p["app"].as_str().unwrap_or("system"), s(&p["service"]));
    }
}
fn print_tail(v: &Value) {
    for p in v["peers"].as_array().into_iter().flatten() {
        let how = match s(&p["by"]) { "address" => "by its address", "here" => "with you", "relay" => "only its relay is known", _ => "" };
        println!("{} {:<24.24} {:<8} {:<30.30} {how}", if p["online"] == true { "●" } else { "○" }, s(&p["name"]), s(&p["os"]), place(p));
    }
}
fn print_way(v: &Value) {
    if let Some(e) = v["error"].as_str() {
        println!("{e}");
    }
    if v["hidden"] == true {
        println!("Your provider lets no router answer: the way is dark past its door.");
    }
    for h in v["hops"].as_array().into_iter().flatten() {
        let ip = h["ip"].as_str().unwrap_or("*");
        println!("{:>2}  {ip:<40} {:>8}  {:<28.28} {}", h["n"], if ip == "*" { String::new() } else { format!("{} ms", h["ms"]) }, if h["lie"] == true { "not where it is listed".into() } else { place(h) }, s(&h["org"]));
        for c in h["cables"].as_array().into_iter().flatten() {
            println!("      could be the cable {}", s(c));
        }
    }
}
fn print_past(v: &Value) {
    for e in v["list"].as_array().into_iter().flatten() {
        let name = if s(&e["name"]).is_empty() { s(&e["ip"]) } else { s(&e["name"]) };
        println!("{name:<48.48} {:<28.28} {:>9.1} MB  {}× {}", place(e), (e["rx"].as_f64().unwrap_or(0.) + e["tx"].as_f64().unwrap_or(0.)) / 1e6, e["visits"], s(&e["remote"]));
    }
}
