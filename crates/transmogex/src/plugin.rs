//! Register the framework's existing native script methods during RED4ext load.

use red4ext_rs::{Plugin, RttiRegistrator, SdkEnv, SemVer, U16CStr, internal, wcstr};

#[path = "../../support/loader.rs"]
mod loader;

pub(crate) struct Framework;

impl Plugin for Framework {
    const NAME: &'static U16CStr = wcstr!("TransmogEX");
    const AUTHOR: &'static U16CStr = wcstr!("Naveen Dharmathunga and TransmogEX contributors");
    const VERSION: SemVer = loader::VERSION;

    fn on_load(env: &SdkEnv) {
        env.info("TransmogEX Rust plugin loading");
    }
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
    // The SDK pointer and handle come from RED4ext. Install the stock receiver
    // callbacks during post-registration, before script compilation.
    unsafe {
        loader::main::<Framework>(handle, reason, sdk, |api| {
            RttiRegistrator::add(None, Some(crate::preset_bindings::register));
            RttiRegistrator::add(None, Some(crate::location_bindings::register));
            #[cfg(feature = "save-stream-probe")]
            crate::save_runtime::install(handle, api);
            #[cfg(feature = "native-session-probe")]
            crate::session_runtime::install(handle, api);
            #[cfg(not(any(feature = "save-stream-probe", feature = "native-session-probe")))]
            let _ = api;
        })
    }
}

#[unsafe(no_mangle)]
extern "C" fn Supports() -> u32 {
    internal::plugin_supports::<Framework>()
}
