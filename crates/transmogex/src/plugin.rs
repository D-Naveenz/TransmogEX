//! Register the framework's existing native script methods during RED4ext load.

use red4ext_rs::{Plugin, SdkEnv, SemVer, U16CStr, internal, wcstr};

use crate::save_source::{self, SaveSourceCallbacks};

#[path = "../../support/archive.rs"]
mod archive;
#[path = "../../support/loader.rs"]
mod loader;

struct Framework;

impl Plugin for Framework {
    const NAME: &'static U16CStr = wcstr!("TransmogEX");
    const AUTHOR: &'static U16CStr = wcstr!("Naveen Dharmathunga and TransmogEX contributors");
    const VERSION: SemVer = loader::VERSION;

    fn on_load(env: &SdkEnv) {
        env.info("TransmogEX Rust plugin loading");
    }
}

unsafe extern "C" {
    fn txex_register_framework(
        handle: internal::PluginHandle,
        sdk: *const internal::Sdk,
        save_source: *const SaveSourceCallbacks,
    );
}

#[unsafe(no_mangle)]
unsafe extern "C" fn Query(info: *mut internal::PluginInfo) {
    unsafe { loader::query::<Framework>(info) };
}

#[unsafe(no_mangle)]
unsafe extern "C" fn Main(
    handle: internal::PluginHandle,
    reason: internal::EMainReason::Type,
    sdk: *const internal::Sdk,
) -> bool {
    // The SDK pointer and handle come from RED4ext. The adapter installs the
    // stock receiver's RTTI callbacks before script compilation.
    unsafe {
        loader::main::<Framework>(handle, reason, sdk, |api| {
            txex_register_framework(handle, api, save_source::callbacks());
            archive::queue::<Framework>(handle);
        })
    }
}

#[unsafe(no_mangle)]
extern "C" fn Supports() -> u32 {
    internal::plugin_supports::<Framework>()
}
