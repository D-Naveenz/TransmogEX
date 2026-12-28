//! Immersive Washroom owns the washroom workspots, animations and camera.
//!
//! Its game scripts consume the in-game TransmogEX interfaces for clothing,
//! apartment presence, and prompts.

#![allow(
    non_snake_case,
    reason = "Use the deployed DLL name as the Cargo target"
)]

pub mod camera;

#[cfg(all(windows, feature = "game", not(test)))]
#[path = "../../support/bindings.rs"]
mod bindings;
#[cfg(all(windows, feature = "game", not(test)))]
mod plugin;
