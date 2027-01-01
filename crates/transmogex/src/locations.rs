//! Process-local fixture registry. Built-in locations and calibration defaults
//! retain the coordinates and identifiers used by existing script consumers.

use std::{collections::BTreeMap, sync::LazyLock};

const IDENTITY: [f32; 4] = [0., 0., 0., 1.];

#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct Anchor {
    pub source: i32,
    pub position: [f32; 3],
    pub orientation: [f32; 4],
}

#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Location {
    pub owner: String,
    pub group: String,
    pub key: String,
    pub kind: i32,
    pub position: [f32; 3],
    pub orientation: [f32; 4],
    pub node: String,
    pub prompt: Anchor,
    pub animation: Anchor,
}

impl Location {
    pub fn new(
        owner: &str,
        group: &str,
        key: &str,
        kind: i32,
        position: [f32; 3],
        orientation: [f32; 4],
        node: &str,
    ) -> Self {
        let unspecified = Anchor {
            source: 0,
            position: [0.; 3],
            orientation: IDENTITY,
        };
        Self {
            owner: owner.into(),
            group: group.into(),
            key: key.into(),
            kind,
            position,
            orientation,
            node: node.into(),
            prompt: unspecified,
            animation: unspecified,
        }
    }

    fn matches(&self, owner: &str, group: &str, key: &str) -> bool {
        self.owner == owner && self.group == group && self.key == key
    }
}

#[derive(Default)]
pub(crate) struct Registry {
    credentials: BTreeMap<String, u64>,
    custom: Vec<Location>,
    calibrated: BTreeMap<(String, String), Location>,
}

impl Registry {
    pub fn find(&self, owner: &str, group: &str, key: &str) -> Option<&Location> {
        if owner == "TXEX" {
            return self
                .calibrated
                .get(&(group.into(), key.into()))
                .or_else(|| {
                    BUILT_IN
                        .iter()
                        .find(|entry| entry.matches(owner, group, key))
                });
        }
        self.custom
            .iter()
            .find(|entry| entry.matches(owner, group, key))
    }

    pub fn keys(&self, owner: &str, group: &str) -> Vec<&str> {
        BUILT_IN
            .iter()
            .chain(&self.custom)
            .filter(|entry| entry.owner == owner && (group.is_empty() || entry.group == group))
            .map(|entry| entry.key.as_str())
            .collect()
    }

    /// A missing anchor restores that anchor's built-in default. A supplied
    /// anchor must be within three meters and have a unit-length rotation.
    /// If only one supplied anchor is valid, apply that anchor and return false.
    pub fn calibrate(
        &mut self,
        group: &str,
        key: &str,
        prompt: Option<Anchor>,
        animation: Option<Anchor>,
    ) -> bool {
        let Some(original) = BUILT_IN
            .iter()
            .find(|value| value.group == group && value.key == key && matches!(value.kind, 3 | 4))
        else {
            return false;
        };
        let mut fixture = original.clone();
        let mut valid = true;
        for (requested, anchor) in [
            (prompt, &mut fixture.prompt),
            (animation, &mut fixture.animation),
        ] {
            if let Some(requested) = requested {
                let distance: f32 = requested
                    .position
                    .iter()
                    .zip(original.position)
                    .map(|(point, center)| (point - center).powi(2))
                    .sum();
                if distance <= 9. && unit(requested.orientation) {
                    *anchor = requested;
                } else {
                    valid = false;
                }
            }
        }
        let identity = (group.into(), key.into());
        if fixture == *original {
            self.calibrated.remove(&identity);
        } else {
            self.calibrated.insert(identity, fixture);
        }
        valid
    }

    /// Return the stable REDscript registration status (0 invalid, 1 added,
    /// 2 already registered, 3 conflict, 4 denied).
    pub fn register(&mut self, location: Location, credential: u64) -> i32 {
        if location.owner == "TXEX" {
            return 4;
        }
        let valid_key = |text: &str| {
            !text.is_empty()
                && text.len() <= 64
                && text
                    .bytes()
                    .all(|byte| byte.is_ascii_alphanumeric() || byte == b'_')
        };
        if credential == 0
            || ![&location.owner, &location.group, &location.key]
                .iter()
                .all(|key| valid_key(key))
            || !(1..=4).contains(&location.kind)
            || !location.position.into_iter().all(f32::is_finite)
            || !unit(location.orientation)
        {
            return 0;
        }
        if self
            .credentials
            .get(&location.owner)
            .is_some_and(|claimed| *claimed != credential)
        {
            return 4;
        }
        if let Some(existing) = self.find(&location.owner, &location.group, &location.key) {
            return if *existing == location { 2 } else { 3 };
        }
        self.credentials.insert(location.owner.clone(), credential);
        self.custom.push(location);
        1
    }
}

fn unit(rotation: [f32; 4]) -> bool {
    (rotation.into_iter().map(|value| value * value).sum::<f32>() - 1.).abs() <= 0.01
}

fn facing(degrees: f32) -> [f32; 4] {
    let (sin, cos) = (degrees * std::f32::consts::PI / 360.).sin_cos();
    [0., 0., sin, cos]
}

#[path = "location_defaults.rs"]
mod defaults;
static BUILT_IN: LazyLock<Vec<Location>> = LazyLock::new(defaults::fixtures);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn retains_shipped_roots_and_validates_calibration() {
        let mut registry = Registry::default();
        assert_eq!(
            registry.keys("TXEX", "Glen"),
            ["Wardrobe", "Shower", "Toilet", "TowelRack"]
        );
        assert!(registry.keys("TXEX", "Missing").is_empty());
        let toilet = registry.find("TXEX", "H10", "Toilet").unwrap().clone();
        let glen = registry.find("TXEX", "Glen", "Toilet").unwrap();
        assert_eq!(
            toilet.animation.position,
            [-1379.708984, 1277.796997, 123.171997]
        );
        assert_eq!(
            glen.animation.position,
            [-1528.545044, -974.101013, 91.176270]
        );
        assert!(toilet.animation.orientation[2] > 0.68 && glen.animation.orientation[2] > 0.);
        let mut prompt = toilet.prompt;
        let mut animation = toilet.animation;
        prompt.position[1] += 0.25;
        animation.position[2] += 0.10;
        assert!(registry.calibrate("H10", "Toilet", Some(prompt), Some(animation)));
        let adjusted = registry.find("TXEX", "H10", "Toilet").unwrap();
        assert_eq!(
            (adjusted.position, adjusted.prompt, adjusted.animation),
            (toilet.position, prompt, animation)
        );
        prompt.position[2] = f32::NAN;
        assert!(!registry.calibrate("H10", "Toilet", Some(prompt), Some(animation)));
        assert_eq!(
            registry.find("TXEX", "H10", "Toilet").unwrap().prompt,
            toilet.prompt
        );
        assert!(!registry.calibrate("H10", "Wardrobe", None, Some(animation)));
        assert!(registry.calibrate("H10", "Toilet", None, None));
        assert_eq!(registry.find("TXEX", "H10", "Toilet"), Some(&toilet));
    }

    #[test]
    fn custom_registration_is_idempotent_and_namespace_owned() {
        let mut registry = Registry::default();
        let mut fixture = Location::new("Example", "Loft", "Toilet", 3, [1., 2., 3.], IDENTITY, "");
        assert_eq!(registry.register(fixture.clone(), 10), 1);
        assert_eq!(registry.register(fixture.clone(), 10), 2);
        assert_eq!(registry.register(fixture.clone(), 11), 4);
        assert_eq!(registry.keys("Example", "Loft"), ["Toilet"]);
        fixture.position[0] = 4.;
        assert_eq!(registry.register(fixture.clone(), 10), 3);
        fixture.position[0] = f32::INFINITY;
        assert_eq!(registry.register(fixture.clone(), 10), 0);
        fixture.owner = "TXEX".into();
        assert_eq!(registry.register(fixture, 10), 4);
    }
}
