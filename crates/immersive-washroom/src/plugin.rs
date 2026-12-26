//! Register the Washroom camera on the existing REDengine script-system receiver.

use red4ext_rs::{Plugin, SdkEnv, SemVer, U16CStr, internal, wcstr};

#[path = "../../support/archive.rs"]
mod archive;
#[path = "../../support/loader.rs"]
mod loader;

struct Washroom;

impl Plugin for Washroom {
    const NAME: &'static U16CStr = wcstr!("Immersive Washroom");
    const AUTHOR: &'static U16CStr = wcstr!("Naveen Dharmathunga and TransmogEX contributors");
    const VERSION: SemVer = loader::VERSION;

    fn on_load(env: &SdkEnv) {
        env.info("Immersive Washroom Rust plugin loading");
    }
}

unsafe extern "C" {
    fn txex_register_washroom(
        handle: internal::PluginHandle,
        sdk: *const internal::Sdk,
        step: extern "C" fn(i32, f32, f32, f32) -> f32,
    );
}

#[unsafe(no_mangle)]
unsafe extern "C" fn Query(info: *mut internal::PluginInfo) {
    unsafe { loader::query::<Washroom>(info) };
}

#[unsafe(no_mangle)]
unsafe extern "C" fn Main(
    handle: internal::PluginHandle,
    reason: internal::EMainReason::Type,
    sdk: *const internal::Sdk,
) -> bool {
    unsafe {
        loader::main::<Washroom>(handle, reason, sdk, |api| {
            txex_register_washroom(handle, api, advance_camera);
            archive::queue::<Washroom>(handle);
        })
    }
}

#[unsafe(no_mangle)]
extern "C" fn Supports() -> u32 {
    internal::plugin_supports::<Washroom>()
}

// The C++ VM adapter owns the stack and passes only scalar arguments. Keeping
// that ABI boundary here allows the camera stepping rules to run in Rust tests.
extern "C" fn advance_camera(axis: i32, current: f32, direction: f32, elapsed: f32) -> f32 {
    crate::camera::advance(axis, current, direction, elapsed)
}
