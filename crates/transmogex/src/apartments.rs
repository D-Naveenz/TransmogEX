//! Apartment presence for the controllable player.
//!
//! The engine adapter is responsible for mapping verified 3D area observations
//! to apartment keys and reconciling the initial position after load or travel.
//! This module owns transition ordering. It does not infer occupancy from
//! distance to a wardrobe, camera, or toilet.

/// Keys already exposed by the framework's location API.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Apartment {
    H10,
    Northside,
    Japantown,
    Glen,
    CorpoPlaza,
}

impl Apartment {
    /// Stable key for script and CET callers.
    pub fn key(self) -> &'static str {
        match self {
            Self::H10 => "H10",
            Self::Northside => "Northside",
            Self::Japantown => "Japantown",
            Self::Glen => "Glen",
            Self::CorpoPlaza => "CorpoPlaza",
        }
    }
}

/// Identifies the session an engine observation was captured in.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Session(u64);

/// Changes emitted after the current apartment has been updated.
///
/// For direct travel between apartments, deliver `exited` before `entered`.
/// A late subscriber can read the current apartment without replaying old events.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct Transition {
    pub exited: Option<Apartment>,
    pub entered: Option<Apartment>,
}

/// Holds the current apartment and ignores notifications from expired sessions.
///
/// Run this service on the game thread. Dispatch returned transitions after
/// updating this state so subscribers can query the new value safely.
#[derive(Default)]
pub struct Presence {
    generation: u64,
    session: Option<Session>,
    current: Option<Apartment>,
}

impl Presence {
    /// Begins gameplay after the controllable player is ready. Pass the initial
    /// apartment from that same session, if known.
    pub fn begin(&mut self, initial: Option<Apartment>) -> (Session, Transition) {
        self.generation += 1;
        let session = Session(self.generation);
        self.session = Some(session);
        (session, self.change(initial))
    }

    /// Gives subscribers a snapshot after registration and between events.
    pub fn current(&self) -> Option<Apartment> {
        self.current
    }

    /// Accepts a confirmed observation within the current session.
    ///
    /// `None` represents a confirmed exit. An unavailable player or trigger
    /// does not supply an observation by itself.
    pub fn observe(&mut self, session: Session, apartment: Option<Apartment>) -> Transition {
        if self.session != Some(session) {
            return Transition::default();
        }
        self.change(apartment)
    }

    /// Drops session-owned presence and emits at most one exit.
    pub fn end(&mut self, session: Session) -> Transition {
        if self.session != Some(session) {
            return Transition::default();
        }
        self.session = None;
        self.change(None)
    }

    fn change(&mut self, current: Option<Apartment>) -> Transition {
        if self.current == current {
            return Transition::default();
        }
        Transition {
            exited: std::mem::replace(&mut self.current, current),
            entered: current,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn restores_inside_then_delivers_only_actual_transitions() {
        let mut presence = Presence::default();
        let (session, entered) = presence.begin(Some(Apartment::H10));
        assert_eq!(entered.entered, Some(Apartment::H10));
        assert_eq!(presence.current(), Some(Apartment::H10));
        assert_eq!(
            presence.observe(session, Some(Apartment::H10)),
            Transition::default()
        );
        assert_eq!(
            presence.observe(session, Some(Apartment::Glen)),
            Transition {
                exited: Some(Apartment::H10),
                entered: Some(Apartment::Glen),
            }
        );
        assert_eq!(presence.end(session).exited, Some(Apartment::Glen));
        assert_eq!(presence.current(), None);
        assert_eq!(presence.end(session), Transition::default());
    }

    #[test]
    fn old_session_cannot_clear_the_new_apartment() {
        let mut presence = Presence::default();
        let (old, _) = presence.begin(Some(Apartment::H10));
        presence.end(old);
        let (session, _) = presence.begin(Some(Apartment::Northside));
        assert_eq!(presence.observe(old, None), Transition::default());
        assert_eq!(presence.end(old), Transition::default());
        assert_eq!(presence.current(), Some(Apartment::Northside));
        assert_eq!(
            presence.observe(session, None).exited,
            Some(Apartment::Northside)
        );
    }
}
