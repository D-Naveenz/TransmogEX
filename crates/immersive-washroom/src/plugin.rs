//! Register the Washroom camera on the existing REDengine script-system receiver.

use red4ext_rs::{Plugin, PluginOps, RttiRegistrator, SdkEnv, SemVer, U16CStr, internal, wcstr};

use crate::bindings::method;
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

extern "C" fn register_members() {
    if !method!(c"TXEX_AdvanceInteractionCamera", Some("Float"), f32, (
        input axis: i32 => "Int32", c"axis"; input current: f32 => "Float", c"current";
        input direction: f32 => "Float", c"direction"; input elapsed: f32 => "Float", c"elapsed";
    ), { crate::camera::advance(axis, current, direction, elapsed) })
    {
        Washroom::env().error("Could not register interaction camera bindings.");
    }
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
        loader::main::<Washroom>(handle, reason, sdk, |_| {
            RttiRegistrator::add(None, Some(register_members));
        })
    }
}

#[unsafe(no_mangle)]
extern "C" fn Supports() -> u32 {
    internal::plugin_supports::<Washroom>()
}
