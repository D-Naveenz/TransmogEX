//! Register native methods on REDengine's existing ScriptableSystem receiver.

use std::{ffi::CStr, ptr};

use red4ext_rs::{
    RttiSystem, RttiSystemMut, ScriptClass, VoidPtr,
    types::{CName, FunctionFlags, FunctionHandler, Method, ScriptableSystem},
};

/// A native signature's parameter metadata, in bytecode evaluation order.
pub type Parameter = (&'static str, &'static CStr, bool);

/// Build a callback and registration metadata from one parameter list.
/// Inputs are evaluated before the body, including on calls with no return storage.
macro_rules! method {
    ($name:literal, $return_kind:expr, $return_ty:ty, ($($direction:ident $argument:ident : $ty:ty => $kind:expr, $label:literal);* $(;)?), $body:block) => {{
        unsafe extern "C" fn callback(
            _: *mut red4ext_rs::types::ScriptableSystem,
            frame: &mut red4ext_rs::types::StackFrame,
            result: red4ext_rs::VoidPtr,
            _: *const red4ext_rs::types::Type,
        ) {
            $(let $argument = method!(@arg frame, $direction, $ty);)*
            unsafe { frame.step() };
            if result.is_null() && std::mem::size_of::<$return_ty>() != 0 {
                return;
            }
            let value: $return_ty = (|| $body)();
            if let Some(result) = unsafe { result.cast::<$return_ty>().as_mut() } {
                *result = value;
            }
        }
        $crate::bindings::register(
            $name, callback, $return_kind, &[$(($kind, $label, method!(@out $direction))),*],
        )
    }};
    (@arg $frame:ident, input, $ty:ty) => { unsafe { $frame.get_arg::<$ty>() } };
    (@arg $frame:ident, out, $ty:ty) => { unsafe { $frame.get_out::<$ty>() } };
    (@out input) => { false };
    (@out out) => { true };
}
pub(crate) use method;

/// Attach a method during the post-registration pass, before script loading.
/// Signature construction resolves engine types and must run outside the RTTI
/// write lock. The native receiver class remains alive throughout this pass.
pub fn register(
    name: &'static CStr,
    handler: FunctionHandler<ScriptableSystem, VoidPtr>,
    result: Option<&str>,
    parameters: &[Parameter],
) -> bool {
    let receiver = CName::new(ScriptableSystem::NAME);
    let rtti = RttiSystem::get();
    if parameters
        .iter()
        .any(|(kind, _, _)| rtti.get_type(CName::new(kind)).is_none())
        || result.is_some_and(|kind| rtti.get_type(CName::new(kind)).is_none())
    {
        return false;
    }
    let Some(class) = rtti.get_class(receiver).map(ptr::from_ref) else {
        return false;
    };
    drop(rtti);
    let mut flags = FunctionFlags::default();
    flags.set_is_native(true);
    // The engine owns the stock class for the lifetime of the registration pass.
    let mut method = Method::new(name, name, unsafe { &*class }, handler, flags);
    let signature = method.as_function_mut();
    for &(kind, name, out) in parameters {
        if !signature.add_param(CName::new(kind), name, out, false) {
            return false;
        }
    }
    if result.is_some_and(|kind| !signature.set_return_type(CName::new(kind))) {
        return false;
    }
    let mut rtti = RttiSystemMut::get();
    let Some(receiver) = rtti.get_class(receiver) else {
        return false;
    };
    receiver.add_method(method);
    true
}
