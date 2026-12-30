//! Process-local session generations. This state owns no engine objects and
//! accepts events only from the native callback source.

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Event {
    BeforeStart(usize),
    Start,
    BeforeEnd(usize),
    End(usize),
}

impl Event {
    pub(crate) fn name(self) -> &'static str {
        match self {
            Self::BeforeStart(_) => "BeforeStart",
            Self::Start => "Start",
            Self::BeforeEnd(_) => "BeforeEnd",
            Self::End(_) => "End",
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Session {
    pub(crate) generation: u64,
    started: bool,
    ending: bool,
    // Identities are only compared during callback delivery. They are never dereferenced.
    system: usize,
    scene: usize,
}

#[derive(Default)]
pub(crate) struct Lifecycle {
    generation: u64,
    current: Option<Session>,
}

impl Lifecycle {
    /// Advance the playable world observed by a single quest system. The caller
    /// supplies BeforeStart only for a classified gameplay world.
    /// A duplicate event or a late callback from another world is ignored.
    pub(crate) fn observe(&mut self, system: usize, event: Event) -> Option<Session> {
        if let Event::BeforeStart(scene) = event {
            if scene == 0
                || self.current.is_some_and(|session| {
                    !session.ending || (session.system == system && session.scene == scene)
                })
            {
                return None;
            }
            self.generation += 1;
            self.current = Some(Session {
                generation: self.generation,
                started: false,
                ending: false,
                system,
                scene,
            });
            return self.current;
        }

        let session = self.current.as_mut()?;
        if session.system != system {
            return None;
        }
        match event {
            Event::Start if !session.started && !session.ending => session.started = true,
            Event::BeforeEnd(scene) if session.scene == scene && !session.ending => {
                session.ending = true;
            }
            Event::End(scene) if session.scene == scene && session.ending => {
                return self.current.take();
            }
            _ => return None,
        }
        self.current
    }
}

#[cfg(test)]
mod tests {
    use super::{Event::*, Lifecycle};

    #[test]
    fn snapshots_deliver_each_milestone_once() {
        let mut lifecycle = Lifecycle::default();
        for (event, name) in [
            (BeforeStart(7), "BeforeStart"),
            (Start, "Start"),
            (BeforeEnd(7), "BeforeEnd"),
            (End(7), "End"),
        ] {
            assert_eq!(event.name(), name);
            assert_eq!(lifecycle.observe(1, event).unwrap().generation, 1);
            assert_eq!(lifecycle.observe(1, event), None);
        }
        assert!(lifecycle.current.is_none());
    }

    #[test]
    fn aborted_and_stale_world_callbacks_cannot_clear_the_next_generation() {
        let mut lifecycle = Lifecycle::default();
        assert_eq!(lifecycle.observe(1, Start), None);
        lifecycle.observe(1, BeforeStart(7)).unwrap();
        assert!(lifecycle.observe(1, BeforeEnd(7)).unwrap().ending);
        assert_eq!(lifecycle.observe(1, BeforeStart(7)), None);
        assert_eq!(lifecycle.observe(1, BeforeStart(8)).unwrap().generation, 2);
        assert_eq!(lifecycle.observe(1, End(7)), None);
        assert_eq!(lifecycle.observe(2, Start), None);
        assert_eq!(lifecycle.observe(1, BeforeEnd(7)), None);
        let current = lifecycle.observe(1, Start).unwrap();
        assert_eq!(current.generation, 2);
        assert!(current.started);
    }
}
