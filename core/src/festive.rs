//! Christmas: when it is, where its decorations hang and stand, and Santa's flights. None of it carries snow or takes clicks.

use crate::geometry::Rect;
use crate::simulation::Random;

/// How the screen is decorated.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Festive {
    #[default]
    Off,
    /// For less motion: the lights shine steadily and Santa only flies when sent.
    Still,
    /// The lights twinkle and Santa flies by now and then.
    Lively,
}

impl Festive {
    pub fn on(self) -> bool {
        self != Festive::Off
    }
}

/// From the first of December through the seventh of January, so both Christmases and the New Year are in it.
pub fn in_season(month: u16, day: u16) -> bool {
    month == 12 || (month == 1 && day <= 7)
}

/// How far down from the top edge the Lights and their glow reach.
const LIGHTS_DEPTH: f32 = 54.0;
const TREE_WIDTH: f32 = 180.0;
const TREE_HEIGHT: f32 = 214.0;
/// From the Tree's trunk to the right edge.
const TREE_INSET: f32 = 130.0;

/// Where the Lights hang: along the whole top edge.
pub fn lights_area(width: f32, height: f32) -> Rect {
    Rect { x: 0.0, y: height - LIGHTS_DEPTH, width, height: LIGHTS_DEPTH }
}

/// Where the Tree stands on the Ground, its glow and presents included.
pub fn tree_area(width: f32) -> Rect {
    Rect { x: width - TREE_INSET - TREE_WIDTH / 2.0, y: 0.0, width: TREE_WIDTH, height: TREE_HEIGHT }
}

/// Windows snapped side by side leave a seam no wider than this between them.
const SEAM: f32 = 2.0;

/// The windows in front of a decoration in `area`, as `[left, bottom, right, top]`, or `None` when they hide it all, one
/// of them or several side by side, so there is nothing to draw. Decorations belong to the desktop: windows are always
/// in front.
pub fn cover(area: Rect, windows: &[Rect]) -> Option<Vec<[f32; 4]>> {
    let mut tall: Vec<&Rect> = windows.iter().filter(|w| w.min_y() <= area.min_y() + SEAM && w.max_y() >= area.max_y() - SEAM).collect();
    tall.sort_by(|a, b| a.min_x().total_cmp(&b.min_x()));
    let mut hidden_to = area.min_x();
    for window in tall {
        if window.min_x() > hidden_to + SEAM {
            break;
        }
        hidden_to = hidden_to.max(window.max_x());
    }
    if hidden_to >= area.max_x() - SEAM {
        return None;
    }
    let reaches = |w: &&Rect| w.min_x() < area.max_x() && w.max_x() > area.min_x() && w.min_y() < area.max_y() && w.max_y() > area.min_y();
    Some(windows.iter().filter(reaches).map(|w| [w.min_x(), w.min_y(), w.max_x(), w.max_y()]).collect())
}

const SPEED: f32 = 165.0;
/// Far enough past the edges for the lead reindeer in front and the trail of sparkles behind.
const MARGIN: f32 = 210.0;
const COOLDOWN: f64 = 12.0 * 60.0;
// With the cooldown, about one flight in half an hour.
const MEAN_WAIT: f64 = 18.0 * 60.0;

/// Santa's sleigh, crossing the sky once.
#[derive(Clone, Copy, Debug)]
pub struct Santa {
    /// The sleigh's runners, in points.
    pub x: f32,
    pub y: f32,
    pub direction: f32,
    /// How far the nose points up, in radians.
    pub climb: f32,
    pub elapsed: f32,
    altitude: f32,
}

impl Santa {
    fn enter(direction: f32, width: f32, height: f32, altitude: f32) -> Santa {
        let mut santa = Santa { x: if direction > 0.0 { -MARGIN } else { width + MARGIN }, y: 0.0, direction, climb: 0.0, elapsed: 0.0, altitude };
        santa.glide(height);
        santa
    }

    /// Rides long, shallow waves, and points along them.
    fn glide(&mut self, height: f32) {
        let phase = self.elapsed * 0.9;
        self.y = height * self.altitude + 16.0 * phase.sin();
        self.climb = (16.0 * 0.9 * phase.cos() / SPEED).atan();
    }

    /// Returns whether it has flown off the far side.
    fn advance(&mut self, width: f32, height: f32, dt: f32) -> bool {
        self.elapsed += dt;
        self.x += self.direction * SPEED * dt;
        self.glide(height);
        if self.direction > 0.0 { self.x > width + MARGIN } else { self.x < -MARGIN }
    }
}

pub(crate) struct Flights {
    pub running: Option<Santa>,
    cooldown: f64,
    wait: Option<f64>,
    /// Flights must not change the snow's own sequence of random choices.
    random: Random,
}

impl Flights {
    pub fn new(random: Random) -> Flights {
        Flights { running: None, cooldown: 0.0, wait: None, random }
    }

    #[cfg(test)]
    pub fn seed_random(&mut self, seed: u64) {
        self.random = Random::seeded(seed);
        self.wait = None;
    }

    /// Sends one at once, unless one is already flying.
    pub fn send(&mut self, width: f32, height: f32) {
        if self.running.is_some() {
            return;
        }
        let direction = if self.random.next() < 0.5 { 1.0 } else { -1.0 };
        let altitude = self.random.range(0.66, 0.8);
        self.running = Some(Santa::enter(direction, width, height, altitude));
        self.cooldown = COOLDOWN;
        self.wait = None;
    }

    /// Waits for the next flight of its own, for a random time after the last one.
    pub fn wait(&mut self, width: f32, height: f32, dt: f32) {
        if self.running.is_some() {
            return;
        }
        let available = (dt as f64 - self.cooldown).max(0.0);
        self.cooldown = (self.cooldown - dt as f64).max(0.0);
        let wait = self.wait.get_or_insert_with(|| -(self.random.next() as f64).max(1.0 / (1u32 << 24) as f64).ln() * MEAN_WAIT);
        *wait -= available;
        if *wait <= 0.0 {
            self.send(width, height);
        }
    }

    pub fn advance(&mut self, width: f32, height: f32, dt: f32) {
        if self.running.as_mut().is_some_and(|santa| santa.advance(width, height, dt)) {
            self.running = None;
        }
    }
}
