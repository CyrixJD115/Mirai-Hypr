//! Small tools for movement. Everything is a function of time, so a dropped
//! frame never changes where things end up.

use std::time::{Duration, Instant};

pub fn ease_out(t: f32) -> f32 {
    1.0 - (1.0 - t.clamp(0.0, 1.0)).powi(4)
}

pub fn ease_in_out(t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    if t < 0.5 { 4.0 * t * t * t } else { 1.0 - (-2.0 * t + 2.0).powi(3) / 2.0 }
}

/// How far something that began at `from` is, 0 to 1, not eased.
pub fn progress(from: Instant, now: Instant, length: Duration) -> f32 {
    (now.saturating_duration_since(from).as_secs_f32() / length.as_secs_f32()).clamp(0.0, 1.0)
}

/// Items of a page arrive one after another: the state of number `i`.
pub fn stagger(since: Instant, now: Instant, i: usize) -> f32 {
    let delay = Duration::from_millis(40 * i.min(14) as u64);
    ease_out(progress(since + delay, now, Duration::from_millis(520)))
}

/// A value that is pulled to its target like by a spring, and may be sent
/// elsewhere at any moment without a jump.
#[derive(Clone, Copy, Debug)]
pub struct Spring {
    pub value: f32,
    speed: f32,
    pub target: f32,
    stiffness: f32,
    damping: f32,
}

impl Spring {
    /// Arrives quickly, with a hint of overshoot.
    pub fn lively(value: f32) -> Self {
        Self { value, speed: 0.0, target: value, stiffness: 260.0, damping: 24.0 }
    }

    /// Glides, without overshoot.
    pub fn calm(value: f32) -> Self {
        Self { value, speed: 0.0, target: value, stiffness: 60.0, damping: 15.5 }
    }

    pub fn finish(&mut self) {
        (self.value, self.speed) = (self.target, 0.0);
    }

    pub fn step(&mut self, dt: f32) {
        // Small steps keep it stable after a pause.
        let mut left = dt.min(0.25);
        while left > 0.0 {
            let h = left.min(1.0 / 240.0);
            self.speed += ((self.target - self.value) * self.stiffness - self.speed * self.damping) * h;
            self.value += self.speed * h;
            left -= h;
        }
        if self.resting() {
            self.finish();
        }
    }

    pub fn resting(&self) -> bool {
        (self.target - self.value).abs() < 0.0005 * self.target.abs().max(1.0) && self.speed.abs() < 0.01
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn springs_arrive_and_stay() {
        for mut s in [Spring::lively(0.0), Spring::calm(0.0)] {
            s.target = 100.0;
            for _ in 0..400 {
                s.step(1.0 / 60.0);
                assert!((-1.0..115.0).contains(&s.value), "{s:?}");
            }
            assert!(s.resting() && s.value == 100.0, "{s:?}");
            s.target = 0.0;
            s.step(30.0); // the window was hidden for a while
            assert!(s.value.is_finite());
        }
    }

    #[test]
    fn items_arrive_in_order() {
        let t = Instant::now();
        let at = t + Duration::from_millis(200);
        assert!(stagger(t, at, 0) > stagger(t, at, 3));
        assert_eq!(stagger(t, t + Duration::from_secs(3), 50), 1.0);
    }
}
