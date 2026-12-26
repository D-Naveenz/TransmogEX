//! TransmogEX owns the shared clothing, location, and wardrobe services.
//!
//! Engine-independent policy is kept separate from its RED4ext and redscript
//! callers so save and apartment transitions can be exercised without the game.

#![allow(
    non_snake_case,
    reason = "Use the deployed DLL name as the Cargo target"
)]

pub mod apartments;
pub mod save_source;

#[cfg(all(windows, feature = "game", not(test)))]
mod plugin;
