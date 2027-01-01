//! TransmogEX owns the shared clothing, location, and wardrobe services.
//!
//! Engine-independent policy is kept separate from its RED4ext and redscript
//! callers so save and apartment transitions can be exercised without the game.

#![allow(
    non_snake_case,
    reason = "Use the deployed DLL name as the Cargo target"
)]

pub mod apartments;
#[cfg(any(all(windows, feature = "game"), test))]
mod locations;
#[cfg(any(all(windows, feature = "game"), test))]
mod presets;
pub mod save_source;
#[cfg(any(all(windows, feature = "native-session-probe"), test))]
mod session_lifecycle;

#[cfg(all(windows, feature = "game", not(test)))]
#[path = "../../support/bindings.rs"]
mod bindings;
#[cfg(all(windows, feature = "game", not(test)))]
mod location_bindings;
#[cfg(all(windows, feature = "game", not(test)))]
mod names;
#[cfg(all(windows, feature = "game", not(test)))]
mod plugin;
#[cfg(all(windows, any(feature = "game", test)))]
mod preset_backup;
#[cfg(all(windows, feature = "game", not(test)))]
mod preset_bindings;
#[cfg(all(
    windows,
    any(feature = "save-stream-probe", feature = "native-session-probe"),
    not(test)
))]
mod runtime_memory;
#[cfg(all(windows, feature = "save-stream-probe", not(test)))]
mod save_runtime;
#[cfg(all(windows, any(feature = "save-stream-probe", test)))]
mod saved_games;
#[cfg(all(windows, feature = "native-session-probe", not(test)))]
mod session_runtime;
