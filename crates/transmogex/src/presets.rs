//! Engine-independent wardrobe catalog conversion. Stored names, timestamps,
//! aliases and instance identifiers are part of the existing save contract.

use std::collections::BTreeSet;

#[derive(Clone, Debug, Default, Eq, PartialEq)]
#[repr(C)]
pub(crate) struct Item {
    pub record: u64,
    pub seed: u32,
    pub counter: u16,
    pub structure: u8,
    pub flags: u8,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub(crate) struct Part {
    pub item: Item,
    pub slot: u64,
}

pub(crate) fn valid_id(value: u64) -> bool {
    value as u32 != 0 && ((value >> 32) as u8) != 0
}

impl Part {
    pub fn valid(&self) -> bool {
        self.item.seed != 0 && valid_id(self.item.record) && valid_id(self.slot)
    }
}

#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub(crate) struct Outfit {
    pub name: String,
    pub title: String,
    pub owner: String,
    pub credential: u64,
    pub aliases: Vec<String>,
    pub parts: Vec<Part>,
    pub timestamp: u32,
}

#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub(crate) struct Snapshot {
    pub outfits: Vec<Outfit>,
    pub active: bool,
    pub active_name: String,
    pub active_parts: Vec<Part>,
    pub id: String,
    pub save_version: u32,
    pub game_version: u32,
    pub source_key: String,
}

pub(crate) fn valid_owner(bytes: &[u8]) -> bool {
    !bytes.is_empty()
        && bytes.len() <= 12
        && bytes
            .iter()
            .all(|byte| byte.is_ascii_uppercase() || byte.is_ascii_digit())
}

pub(crate) fn valid_catalog_id(id: &str) -> bool {
    id.len() <= 80
        && id.strip_prefix("TXEX-").is_some_and(|tail| {
            !tail.is_empty()
                && tail
                    .bytes()
                    .all(|byte| byte.is_ascii_digit() || byte == b'-')
        })
}

fn valid_title(title: &str) -> bool {
    title.bytes().any(|byte| byte != b' ')
        && title
            .bytes()
            .all(|byte| byte != b'.' && !byte.is_ascii_control())
}

pub(crate) fn preset_name(title: &str, owner: &str) -> Option<String> {
    if !valid_title(title) || (!owner.is_empty() && !valid_owner(owner.as_bytes())) {
        return None;
    }
    Some(if owner.is_empty() {
        title.into()
    } else {
        format!("{owner}.{title}")
    })
}

pub(crate) fn migrate(original: &Snapshot) -> Option<Snapshot> {
    let mut old_names = BTreeSet::new();
    let mut claimed = BTreeSet::new();
    for entry in &original.outfits {
        if entry.name.is_empty()
            || !f32::from_bits(entry.timestamp).is_finite()
            || !old_names.insert(entry.name.as_str())
        {
            return None;
        }
        if entry.owner.is_empty() && valid_title(&entry.name) {
            claimed.insert(entry.name.clone());
        }
    }
    let mut result = original.clone();
    for outfit in &mut result.outfits {
        let old_name = outfit.name.clone();
        let reserved = !outfit.owner.is_empty();
        if !reserved {
            outfit.title.clone_from(&old_name);
        } else if outfit.credential == 0 {
            return None;
        }
        let base = outfit.title.replace('.', "_");
        let renamed = base != outfit.title;
        outfit.title = base.clone();
        outfit.name = preset_name(&base, &outfit.owner)?;
        if reserved || renamed {
            let mut suffix = 2;
            while (outfit.name != old_name && old_names.contains(outfit.name.as_str()))
                || !claimed.insert(outfit.name.clone())
            {
                outfit.title = format!("{base} ({suffix})");
                outfit.name = preset_name(&outfit.title, &outfit.owner)?;
                suffix += 1;
            }
        }
        if old_name != outfit.name {
            if original.active_name == old_name {
                result.active_name.clone_from(&outfit.name);
            }
            if reserved && !outfit.aliases.contains(&old_name) {
                outfit.aliases.push(old_name);
            }
        }
    }
    Some(result)
}

pub(crate) fn uninstall(original: &Snapshot) -> Option<Snapshot> {
    let mut result = original.clone();
    let active = original
        .outfits
        .iter()
        .find(|outfit| outfit.name == original.active_name)
        .or_else(|| {
            original
                .outfits
                .iter()
                .find(|outfit| outfit.aliases.contains(&original.active_name))
        });
    if let Some(active) = active {
        if active.owner.is_empty() {
            result.active_name.clone_from(&active.title);
        } else {
            result.active = false;
            result.active_name.clear();
            result.active_parts.clear();
        }
    }
    result.outfits.retain(|outfit| outfit.owner.is_empty());
    let mut names = BTreeSet::new();
    for outfit in &mut result.outfits {
        outfit.name.clone_from(&outfit.title);
        outfit.aliases.clear();
        outfit.credential = 0;
        if !valid_title(&outfit.name) || !names.insert(outfit.name.clone()) {
            return None;
        }
    }
    Some(result)
}

/// Stable REDscript load action values (defer, migrate, attach, hydrate, recover).
pub(crate) fn classify(stock: i32, saved: i32, matching: bool) -> i32 {
    match (stock, saved, matching) {
        (0 | 1, 0, _) => 1,
        (0, 1, _) => 3,
        (1, 1, true) => 2,
        (1 | 2, 1 | 2, _) => 4,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn migration_preserves_collisions_aliases_and_active_name() {
        let ordinary = |name: &str| Outfit {
            name: name.into(),
            ..Outfit::default()
        };
        let original = Snapshot {
            active: true,
            active_name: "TXEX.NUDE".into(),
            outfits: vec![
                ordinary("A.B"),
                ordinary("A_B"),
                ordinary("A_B (2)"),
                ordinary("Nude"),
                Outfit {
                    name: "TXEX.NUDE".into(),
                    title: "Nude".into(),
                    owner: "TXEX".into(),
                    credential: 5,
                    ..Outfit::default()
                },
            ],
            ..Snapshot::default()
        };
        let migrated = migrate(&original).unwrap();
        let names: Vec<_> = migrated
            .outfits
            .iter()
            .map(|outfit| outfit.name.as_str())
            .collect();
        assert_eq!(names, ["A_B (3)", "A_B", "A_B (2)", "Nude", "TXEX.Nude"]);
        assert_eq!(migrated.outfits[4].aliases, ["TXEX.NUDE"]);
        assert_eq!(migrated.active_name, "TXEX.Nude");
        let uninstalled = uninstall(&migrated).unwrap();
        assert!(!uninstalled.active);
        assert!(uninstalled.active_name.is_empty());
        assert_eq!(uninstalled.outfits.len(), 4);
    }

    #[test]
    fn validates_names_and_classifies_every_catalog_pair() {
        assert!(valid_owner(b"TXEX9"));
        assert!(!valid_owner(b"txex"));
        assert!(!valid_owner(b"ABCDEFGHIJKLM"));
        assert_eq!(
            preset_name("Rain Coat", "TX9").as_deref(),
            Some("TX9.Rain Coat")
        );
        assert!(preset_name("A.B", "").is_none());
        assert!(preset_name("   ", "").is_none());
        assert!(preset_name("Rain Coat", "Wrong").is_none());
        assert!(valid_id(0x01ab_cdef_1234));
        assert!(!valid_id(0x1234));
        assert!(valid_catalog_id("TXEX-100-200-1"));
        assert!(!valid_catalog_id("TXEX-../100"));
        assert_eq!(classify(0, 0, false), 1);
        assert_eq!(classify(0, 1, false), 3);
        assert_eq!(classify(0, 2, false), 0);
        assert_eq!(classify(1, 0, false), 1);
        assert_eq!(classify(1, 1, true), 2);
        assert_eq!(classify(1, 1, false), 4);
        assert_eq!(classify(1, 2, true), 4);
        assert_eq!(classify(2, 0, false), 0);
        assert_eq!(classify(2, 1, true), 4);
        assert_eq!(classify(2, 2, true), 4);
    }
}
