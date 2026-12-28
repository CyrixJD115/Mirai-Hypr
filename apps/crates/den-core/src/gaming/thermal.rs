//! An optional load reduction for laptops where firmware owns the fans.
//! This adjusts a MangoHud limit, never the fans or hardware thermal limits.

use crate::{
    settings::Store,
    tuner::{self, Point},
};
use std::time::{Duration, Instant};

pub const DEFAULT: &[Point] = &[(55.0, 100.0), (75.0, 100.0), (85.0, 75.0), (95.0, 50.0)];

pub fn curve(s: &Store) -> Vec<Point> {
    tuner::from_json(&s.get("desktop:gameCurve")).unwrap_or_else(|_| DEFAULT.to_vec())
}

pub fn target(points: &[Point], temp: f64, base: u32) -> u32 {
    let fraction = tuner::at(points, false, temp) / 100.0;
    // MangoHud interprets a zero limit as unlimited.
    ((base as f64 * fraction).round() as u32).max(10).min(base)
}

#[derive(Default)]
pub struct Thermal {
    sample: Option<(Instant, f64)>,
}

impl Thermal {
    pub fn temperature(&mut self, s: &Store, playing: bool) -> Option<f64> {
        if !playing || s.get("desktop:gameThermal") != true || s.get("desktop:gameCap") == "off" || s.get("desktop:gameScope") == true
        {
            self.sample = None;
            return None;
        }
        if let Some((last, temp)) = self.sample
            && last.elapsed() < Duration::from_secs(5)
        {
            return Some(temp);
        }
        let temp = self.step(super::cooling::cpu_c().unwrap_or_default());
        self.sample = temp.map(|t| (Instant::now(), t));
        temp
    }

    // Dampen spikes and recover gradually. Avoid reloading the overlay for
    // every one-degree change when a game is right on a boundary.
    fn step(&self, reading: f64) -> Option<f64> {
        if !reading.is_finite() || reading <= 0.0 {
            return None;
        }
        let Some((_, last)) = self.sample else { return Some(reading) };
        let delta = reading - last;
        Some(if delta.abs() < 2.0 { last } else { last + delta * if delta > 0.0 { 0.7 } else { 0.35 } })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cap_stays_bounded_and_a_missing_sensor_falls_back() {
        assert_eq!(target(DEFAULT, 75.0, 144), 144);
        assert_eq!(target(DEFAULT, 80.0, 144), 126);
        assert_eq!(target(DEFAULT, 99.0, 144), 72);
        assert_eq!(target(&[(90.0, 0.0)], 92.0, 120), 10);
        assert_eq!(target(DEFAULT, 92.0, 8), 8);
        let t = Thermal { sample: Some((Instant::now(), 75.0)) };
        assert_eq!(t.step(76.0), Some(75.0));
        assert_eq!(t.step(85.0), Some(82.0));
        assert_eq!(t.step(65.0), Some(71.5));
        assert_eq!(t.step(0.0), None);
    }
}
