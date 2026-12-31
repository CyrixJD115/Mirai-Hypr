//! Times at which something is to happen, as people write them:
//! `14:30`, `mon-fri 9:00`, `sat,sun 10:00`, `every 2h`, `2026-12-30 9:00`.
//!
//! All counts in minutes on the clock on the wall, so that nine o'clock stays
//! nine o'clock when summer time begins or ends.

const DAY: i64 = 24 * 60;
const DAYS: [&str; 7] = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];

#[derive(Clone, PartialEq, Eq, Debug)]
pub enum When {
    /// Which days, from Monday, and the minute of the day.
    Daily([bool; 7], i64),
    /// Every so many minutes, counted from midnight.
    Every(i64),
    Once(i64),
}

/// Days since 1970, after Howard Hinnant's `days_from_civil`.
fn day_of(y: i64, m: i64, d: i64) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let of_era = y - era * 400;
    let of_year = (153 * ((m + 9) % 12) + 2) / 5 + d - 1;
    era * 146_097 + of_era * 365 + of_era / 4 - of_era / 100 + of_year - 719_468
}

fn date_of(day: i64) -> (i64, i64, i64) {
    let z = day + 719_468;
    let era = z.div_euclid(146_097);
    let of_era = z - era * 146_097;
    let y = (of_era - of_era / 1460 + of_era / 36_524 - of_era / 146_096) / 365;
    let of_year = of_era - (365 * y + y / 4 - y / 100);
    let mp = (5 * of_year + 2) / 153;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    (y + era * 400 + i64::from(m <= 2), m, of_year - (153 * mp + 2) / 5 + 1)
}

/// From Monday. The first of January 1970 was a Thursday.
fn weekday(day: i64) -> usize {
    usize::try_from((day + 3).rem_euclid(7)).unwrap_or(0)
}

/// Now, as minutes on the wall since 1970.
pub fn now() -> i64 {
    // SAFETY: both calls only write into the values given to them.
    let t = unsafe {
        let mut t: libc::tm = std::mem::zeroed();
        let secs = libc::time(std::ptr::null_mut());
        libc::localtime_r(&raw const secs, &raw mut t);
        t
    };
    day_of(i64::from(t.tm_year) + 1900, i64::from(t.tm_mon) + 1, i64::from(t.tm_mday)) * DAY + i64::from(t.tm_hour) * 60 + i64::from(t.tm_min)
}

pub fn clock(at: i64) -> String {
    let m = at.rem_euclid(DAY);
    format!("{:02}:{:02}", m / 60, m % 60)
}

const NAMES: [&str; 7] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

/// What was, for people: `Yesterday 14:30`, `Friday 09:00`, `3 December, 09:00`.
pub fn was(at: i64, now: i64) -> String {
    const MONTHS: [&str; 12] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
    let (day, today) = (at.div_euclid(DAY), now.div_euclid(DAY));
    let clock = clock(at);
    match today - day {
        0 => format!("Today {clock}"),
        1 => format!("Yesterday {clock}"),
        2..=6 => format!("{} {clock}", NAMES[weekday(day)]),
        _ => {
            let (y, m, d) = date_of(day);
            let month = MONTHS[usize::try_from(m - 1).unwrap_or(0) % 12];
            if y == date_of(today).0 { format!("{d} {month}, {clock}") } else { format!("{d} {month} {y}, {clock}") }
        }
    }
}

/// For people: `today 14:30`, `tomorrow 9:00`, `Fri 9:00`, `2027-01-30 09:00`.
pub fn said(at: i64, now: i64) -> String {
    let (day, today) = (at.div_euclid(DAY), now.div_euclid(DAY));
    let name = match day - today {
        0 => "today".into(),
        1 => "tomorrow".into(),
        -1 => "yesterday".into(),
        2..=6 => NAMES[weekday(day)].into(),
        _ => {
            let (y, m, d) = date_of(day);
            format!("{y:04}-{m:02}-{d:02}")
        }
    };
    format!("{name} {}", clock(at))
}

/// The minute of the day in `18:30`.
pub fn clock_of(s: &str) -> Option<i64> {
    time(s)
}

fn time(s: &str) -> Option<i64> {
    let (h, m) = s.split_once(':')?;
    let part = |s: &str, most: i64| s.parse::<i64>().ok().filter(|n| s.len() <= 2 && (0..=most).contains(n));
    Some(part(h, 23)? * 60 + part(m, 59)?)
}

fn date(s: &str) -> Option<i64> {
    let p: Vec<i64> = s.split('-').map(|p| p.parse().ok()).collect::<Option<_>>()?;
    let [y, m, d] = p[..] else { return None };
    if !(1970..=9999).contains(&y) {
        return None;
    }
    let day = day_of(y, m, d);
    ((1..=12).contains(&m) && date_of(day) == (y, m, d)).then_some(day)
}

fn days(s: &str) -> Option<[bool; 7]> {
    let one = |s: &str| DAYS.iter().position(|d| s.len() >= 3 && s.starts_with(d));
    let mut all = [false; 7];
    for part in s.split(',').map(str::trim).filter(|p| !p.is_empty()) {
        match part {
            "daily" | "day" => all = [true; 7],
            "weekdays" => all[..5].fill(true),
            "weekend" | "weekends" => all[5..].fill(true),
            _ => {
                let (a, b) = part.split_once('-').unwrap_or((part, part));
                let (mut i, end) = (one(a)?, one(b)?);
                all[i] = true;
                while i != end {
                    i = (i + 1) % 7;
                    all[i] = true;
                }
            }
        }
    }
    all.contains(&true).then_some(all)
}

fn span(s: &str) -> Option<i64> {
    let s: String = s.split_whitespace().collect();
    let end = s.find(|c: char| !c.is_ascii_digit())?;
    let n: i64 = if end == 0 { 1 } else { s[..end].parse().ok()? };
    let unit = match &s[end..] {
        "m" | "min" | "mins" | "minute" | "minutes" => 1,
        "h" | "hour" | "hours" => 60,
        _ => return None,
    };
    n.checked_mul(unit)
}

impl When {
    pub fn read(words: &str) -> Result<Self, String> {
        let w = words.trim().to_lowercase();
        if let Some(rest) = w.strip_prefix("every ") {
            if let Some(n) = span(rest) {
                return if (5..=DAY).contains(&n) { Ok(Self::Every(n)) } else { Err("at least 5 minutes and at most 24 hours lie between two times".into()) };
            }
            return Self::read(rest);
        }
        let found = match w.rsplit_once(char::is_whitespace) {
            None => time(&w).map(|t| Self::Daily([true; 7], t)),
            Some((d, t)) => time(t).and_then(|t| date(d.trim()).map(|d| Self::Once(d * DAY + t)).or_else(|| days(d).map(|d| Self::Daily(d, t)))),
        };
        found.ok_or_else(|| format!("'{}' is no time; write it like 14:30, mon-fri 9:00, every 2h or 2026-12-30 9:00", words.trim()))
    }

    fn near(&self, now: i64, back: bool) -> Option<i64> {
        match self {
            Self::Once(at) => ((*at <= now) == back).then_some(*at),
            Self::Every(n) => {
                let midnight = now.div_euclid(DAY) * DAY;
                let last = midnight + (now - midnight) / n * n;
                Some(if back { last } else { (last + n).min(midnight + DAY) })
            }
            Self::Daily(days, t) => {
                let today = now.div_euclid(DAY);
                (0..=7).map(|i| if back { today - i } else { today + i }).filter(|d| days[weekday(*d)]).map(|d| d * DAY + t).find(|at| (*at <= now) == back)
            }
        }
    }

    /// The latest time that has come, now included.
    pub fn last(&self, now: i64) -> Option<i64> {
        self.near(now, true)
    }

    /// The first time that is still to come.
    pub fn next(&self, now: i64) -> Option<i64> {
        self.near(now, false)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(d: &str, t: &str) -> i64 {
        date(d).unwrap() * DAY + time(t).unwrap()
    }

    #[test]
    fn dates() {
        assert_eq!((day_of(1970, 1, 1), weekday(0)), (0, 3));
        assert!((-800_000..800_000).step_by(17).all(|d| { let (y, m, dd) = date_of(d); day_of(y, m, dd) == d }));
        assert_eq!(weekday(date("2026-12-28").unwrap()), 0, "a Monday");
        assert!(date("2027-02-29").is_none() && date("2028-02-29").is_some() && date("2026-13-01").is_none());
    }

    #[test]
    fn reads_what_people_write() {
        let week = [true, true, true, true, true, false, false];
        assert_eq!(When::read(" 7:30 ").unwrap(), When::Daily([true; 7], 450));
        for w in ["mon-fri 9:00", "Weekdays 09:00", "every weekdays 9:00", "monday,tue-thu,fri 9:00"] {
            assert_eq!(When::read(w).unwrap(), When::Daily(week, 540), "{w}");
        }
        assert_eq!(When::read("sat-mon 0:00").unwrap(), When::Daily([true, false, false, false, false, true, true], 0));
        assert_eq!((When::read("every 2h").unwrap(), When::read("every 30 minutes").unwrap(), When::read("every hour").unwrap()), (When::Every(120), When::Every(30), When::Every(60)));
        assert_eq!(When::read("2026-12-30 9:00").unwrap(), When::Once(at("2026-12-30", "9:00")));
        for w in ["", "9", "25:00", "9:60", "mon", "someday 9:00", "every 1m", "every 9999999999999999999h", "every", "2026-02-30 9:00", "9:000", "é 9:00", "every é"] {
            assert!(When::read(w).is_err(), "{w}");
        }
    }

    #[test]
    fn says_what_was() {
        let now = at("2027-01-04", "12:10"); // a Monday
        let said = |d: &str| was(at(d, "9:05"), now);
        assert_eq!([said("2027-01-04"), said("2027-01-03"), said("2027-01-02"), said("2026-12-29"), said("2026-12-28"), said("2027-01-05")], ["Today 09:05", "Yesterday 09:05", "Saturday 09:05", "Tuesday 09:05", "28 December 2026, 09:05", "5 January, 09:05"]);
    }

    #[test]
    fn finds_the_times_around() {
        let now = at("2026-12-28", "12:10"); // a Monday
        let near = |w: &str| { let w = When::read(w).unwrap(); (w.last(now).map(|t| said(t, now)), w.next(now).map(|t| said(t, now))) };
        let s = |a: &str, b: &str| (Some(a.to_owned()), Some(b.to_owned()));
        assert_eq!(near("12:10"), s("today 12:10", "tomorrow 12:10"));
        assert_eq!(near("fri 9:00"), s("2026-12-25 09:00", "Friday 09:00"));
        assert_eq!(near("mon 13:00"), s("2026-12-21 13:00", "today 13:00"));
        assert_eq!(near("every 30m"), s("today 12:00", "today 12:30"));
        assert_eq!(near("every 7h"), s("today 07:00", "today 14:00"));
        assert_eq!(near("2026-12-30 9:00"), (None, Some("Wednesday 09:00".into())));
        assert_eq!(near("2026-12-28 12:10"), (Some("today 12:10".into()), None));
    }
}
