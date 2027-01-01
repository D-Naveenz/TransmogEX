//! RED4ext entry-point support for the two Rust DLLs.
//!
//! The pinned Rust binding exposes the loader's raw API v1 types. Script
//! registration stays here because registration failure must reach the
//! loader before any callbacks are installed.

use red4ext_rs::internal::{self, EMainReason, PluginHandle, PluginInfo, Sdk};
use red4ext_rs::{PluginOps, SdkEnv, SemVer, wcstr};

pub const VERSION: SemVer = {
    let major = number(env!("CARGO_PKG_VERSION_MAJOR").as_bytes(), 0);
    let minor = number(env!("CARGO_PKG_VERSION_MINOR").as_bytes(), 0);
    let patch = number(env!("CARGO_PKG_VERSION_PATCH").as_bytes(), 0);
    assert!(major <= u8::MAX as u32 && minor <= u16::MAX as u32);

    let prerelease = env!("CARGO_PKG_VERSION_PRE").as_bytes();
    let alpha = match prerelease {
        [] => 0,
        [b'a', b'l', b'p', b'h', b'a', b'.', ..] => {
            let alpha = number(prerelease, 6);
            assert!(alpha > 0, "An alpha build needs a positive sequence number");
            alpha
        }
        _ => panic!("Expected a stable or alpha TransmogEX release version"),
    };
    SemVer::exact(major as u8, minor as u16, patch, (alpha > 0) as u32, alpha)
};

const fn number(bytes: &[u8], start: usize) -> u32 {
    assert!(start < bytes.len());
    let mut value = 0_u32;
    let mut i = start;
    while i < bytes.len() {
        let digit = bytes[i];
        assert!(digit.is_ascii_digit());
        value = value * 10 + (digit - b'0') as u32;
        i += 1;
    }
    value
}

/// Publishes plugin metadata, including the executable version verified for
/// the native bindings. See `docs/evidence/2.51-save-stream.md`.
///
/// # Safety
/// `out` is null or writable RED4ext API v1 metadata storage.
pub unsafe fn query<P: PluginOps>(out: *mut PluginInfo) {
    unsafe { internal::plugin_query::<P>(out) };
    if let Some(info) = unsafe { out.as_mut() } {
        info.runtime.major = 3;
        info.runtime.minor = 0;
        info.runtime.build = 88;
        info.runtime.revision = 65_183;
    }
}

/// Loads a plugin and its adjacent `Scripts/` tree in the RED4ext load phase.
///
/// # Safety
/// `sdk` must be null or supplied by RED4ext for this invocation. A load
/// callback can register engine bindings for the lifetime of this DLL.
pub unsafe fn main<P: PluginOps>(
    handle: PluginHandle,
    reason: EMainReason::Type,
    sdk: *const Sdk,
    register: impl FnOnce(&Sdk),
) -> bool {
    let Some(api) = (unsafe { sdk.as_ref() }) else {
        return false;
    };
    if api.logger.is_null() {
        return false;
    }
    if reason == EMainReason::Load {
        let registered = unsafe { api.scripts.as_ref() }
            .and_then(|scripts| scripts.Add)
            .is_some_and(|add| unsafe { add(handle, wcstr!("Scripts").as_ptr()) });
        if !registered {
            SdkEnv::new(handle, *api)
                .error("Could not register the Scripts directory beside the DLL.");
            return false;
        }
    }
    unsafe { internal::plugin_main::<P>(handle, reason, sdk, || register(api)) }
}
