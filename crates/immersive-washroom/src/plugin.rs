//! Register the Washroom camera on the existing REDengine script-system receiver.

use red4ext_rs::{
    Plugin, PluginOps, RttiRegistrator, SdkEnv, SemVer, U16CStr, VoidPtr, internal,
    types::{ScriptableSystem, StackFrame},
    wcstr,
};

#[path = "../../support/bindings.rs"]
mod bindings;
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
    if !bindings::register(
        c"TXEX_AdvanceInteractionCamera",
        advance_camera,
        Some("Float"),
        &[
            ("Int32", c"axis", false),
            ("Float", c"current", false),
            ("Float", c"direction", false),
            ("Float", c"elapsed", false),
        ],
    ) {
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

/// # Safety
/// REDengine supplies the registered frame signature and Float return storage.
unsafe extern "C" fn advance_camera(
    _: *mut ScriptableSystem,
    frame: &mut StackFrame,
    result: VoidPtr,
    _: i64,
) {
    let (axis, current, direction, elapsed) = unsafe {
        let args = (
            frame.get_arg(),
            frame.get_arg(),
            frame.get_arg(),
            frame.get_arg(),
        );
        frame.step();
        args
    };
    if let Some(result) = unsafe { result.cast::<f32>().as_mut() } {
        *result = crate::camera::advance(axis, current, direction, elapsed);
    }
}
