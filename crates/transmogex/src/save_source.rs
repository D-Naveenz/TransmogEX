//! Correlate save reads with the subsequent restored game session.
//!
//! Cyberpunk 2077 2.51 can finish the scriptable systems' load callback and
//! later reject the world restore. A successful read therefore supplies a
//! candidate fingerprint. Wardrobe can use it only at restored session
//! readiness. See `docs/evidence/2.51-save-stream.md` for the observed ordering
//! and native call boundary.

/// Returns the save slot from an engine stream name, with an optional
/// `sav.dat` suffix. Paths and non-ASCII slot names are rejected.
pub fn parse_save_slot(stream_name: &str) -> Option<&str> {
    let name = stream_name
        .strip_suffix("/sav.dat")
        .or_else(|| stream_name.strip_suffix("\\sav.dat"))
        .unwrap_or(stream_name);
    let (prefix, suffix) = name.rsplit_once('-')?;
    if name.len() > 80
        || prefix.is_empty()
        || suffix.is_empty()
        || !prefix.bytes().all(|c| c.is_ascii_alphabetic())
        || !suffix.bytes().all(|c| c.is_ascii_digit())
    {
        return None;
    }
    Some(name)
}

/// Identity of a load attempt. Only the authority that began an attempt can
/// complete it, and a newer attempt invalidates the previous token.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Attempt(u64);

impl Attempt {
    pub fn id(self) -> u64 {
        self.0
    }
}

/// A pending read and its fingerprint, when the container read succeeded.
#[derive(Debug, Eq, PartialEq)]
pub struct Observation {
    pub attempt: Attempt,
    pub fingerprint: Option<String>,
}

/// State shared by the native save hook and the session callbacks.
///
/// Serialize access in the engine adapter. Keep the potentially blocking
/// file read outside the lock, then use the attempt token to publish its
/// result. An older completion cannot repopulate state after a retry or end.
#[derive(Default)]
pub struct SaveSource {
    sequence: u64,
    pending: Option<Observation>,
}

impl SaveSource {
    pub const fn new() -> Self {
        Self {
            sequence: 0,
            pending: None,
        }
    }

    /// Starts a new load and invalidates any unconsumed observation.
    pub fn begin(&mut self) -> Attempt {
        self.sequence += 1;
        let attempt = Attempt(self.sequence);
        self.pending = Some(Observation {
            attempt,
            fingerprint: None,
        });
        attempt
    }

    /// Publishes the matching read result. A failed read clears its fingerprint.
    pub fn complete(
        &mut self,
        attempt: Attempt,
        succeeded: bool,
        fingerprint: Option<String>,
    ) -> bool {
        let Some(pending) = self
            .pending
            .as_mut()
            .filter(|entry| entry.attempt == attempt)
        else {
            return false;
        };
        pending.fingerprint = if succeeded { fingerprint } else { None };
        true
    }

    /// Removes the pending observation when the session is discarded.
    pub fn end(&mut self) -> Option<Observation> {
        self.pending.take()
    }

    /// Consumes the observation once. New-game readiness never returns a
    /// fingerprint to the Wardrobe migration path.
    pub fn ready(&mut self, restored: bool) -> Option<Observation> {
        let mut observation = self.end()?;
        if !restored {
            observation.fingerprint = None;
        }
        Some(observation)
    }
}

#[cfg(all(windows, feature = "save-stream-probe", not(test)))]
pub(crate) fn session(ready: bool, restored: bool) -> Option<String> {
    crate::save_runtime::session(ready, restored)
}

#[cfg(all(
    windows,
    feature = "game",
    not(feature = "save-stream-probe"),
    not(test)
))]
pub(crate) fn session(_: bool, _: bool) -> Option<String> {
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_slot_names_from_the_stream_but_rejects_paths() {
        for (name, slot) in [
            ("ManualSave-42", "ManualSave-42"),
            ("AutoSave-12/sav.dat", "AutoSave-12"),
            ("QuickSave-0\\sav.dat", "QuickSave-0"),
        ] {
            assert_eq!(parse_save_slot(name), Some(slot));
        }
        for name in [
            "",
            "../ManualSave-42",
            "ManualSave--1",
            "ManualSave-1/other.dat",
            "ManualSave-1\\..\\sav.dat",
            "É-1",
            "ManualSave-",
        ] {
            assert_eq!(parse_save_slot(name), None);
        }
    }

    #[test]
    fn accepts_only_the_current_attempt_and_consumes_it_once() {
        let mut source = SaveSource::default();
        let failed = source.begin();
        let retry = source.begin();
        assert!(!source.complete(failed, true, Some("old save".into())));
        assert!(source.complete(retry, true, Some("current save".into())));
        assert_eq!(
            source.ready(true),
            Some(Observation {
                attempt: retry,
                fingerprint: Some("current save".into()),
            })
        );
        assert_eq!(source.ready(true), None);
    }

    #[test]
    fn discards_load_failure_new_game_and_late_completion_after_end() {
        let mut source = SaveSource::default();
        let failed = source.begin();
        assert!(source.complete(failed, false, Some("failed read".into())));
        assert_eq!(source.ready(true).unwrap().fingerprint, None);

        let abandoned = source.begin();
        assert_eq!(source.end().unwrap().attempt, abandoned);
        assert!(!source.complete(abandoned, true, Some("abandoned".into())));

        let unrelated = source.begin();
        assert!(source.complete(unrelated, true, Some("unrelated".into())));
        assert_eq!(source.ready(false).unwrap().fingerprint, None);
    }
}
