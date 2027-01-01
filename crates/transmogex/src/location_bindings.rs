//! REDscript location methods, preserving the VM's named output parameters.

use std::sync::{LazyLock, Mutex, MutexGuard};

use red4ext_rs::{
    NativeRepr, PluginOps,
    types::{CName, RedArray, RedString},
};

use crate::{
    bindings::method,
    locations::{Anchor, Location, Registry},
    names::{intern, name},
    plugin::Framework,
};

/// Both engine value types are four contiguous Float fields in the 2.51 SDK.
#[repr(C)]
#[derive(Clone, Copy)]
struct Vector4([f32; 4]);
unsafe impl NativeRepr for Vector4 {
    const NAME: &'static str = "Vector4";
}

#[repr(C)]
#[derive(Clone, Copy)]
struct Quaternion([f32; 4]);
unsafe impl NativeRepr for Quaternion {
    const NAME: &'static str = "Quaternion";
}

static REGISTRY: LazyLock<Mutex<Registry>> = LazyLock::new(|| Mutex::new(Registry::default()));

fn registry() -> MutexGuard<'static, Registry> {
    REGISTRY.lock().unwrap_or_else(|error| error.into_inner())
}

fn position(value: Vector4) -> [f32; 3] {
    let [x, y, z, _] = value.0;
    [x, y, z]
}

fn vector([x, y, z]: [f32; 3]) -> Vector4 {
    Vector4([x, y, z, 1.])
}

pub(crate) extern "C" fn register() {
    let results = [
        method!(c"TXEX_ReadLocation", Some("Bool"), bool, (
            input owner: CName => "CName", c"owner"; input group: CName => "CName", c"group";
            input key: CName => "CName", c"key"; out kind: i32 => "Int32", c"kind";
            out point: Vector4 => "Vector4", c"position"; out orientation: Quaternion => "Quaternion", c"orientation";
            out node: CName => "CName", c"node"; out prompt_source: i32 => "Int32", c"promptSource";
            out prompt: Vector4 => "Vector4", c"promptPosition"; out prompt_rotation: Quaternion => "Quaternion", c"promptOrientation";
            out animation_source: i32 => "Int32", c"animationSource"; out animation: Vector4 => "Vector4", c"animationPosition";
            out animation_rotation: Quaternion => "Quaternion", c"animationOrientation";
        ), {
            let Some(entry) = registry().find(name(owner), name(group), name(key)).cloned() else {
                return false;
            };
            if kind.is_null() || point.is_null() || orientation.is_null() || node.is_null()
                || prompt_source.is_null() || prompt.is_null() || prompt_rotation.is_null()
                || animation_source.is_null() || animation.is_null() || animation_rotation.is_null() {
                return false;
            }
            // Write sequentially because REDscript may pass the same output more than once.
            unsafe {
                kind.write(entry.kind);
                point.write(vector(entry.position));
                orientation.write(Quaternion(entry.orientation));
                node.write(intern(&entry.node));
                prompt_source.write(entry.prompt.source);
                prompt.write(vector(entry.prompt.position));
                prompt_rotation.write(Quaternion(entry.prompt.orientation));
                animation_source.write(entry.animation.source);
                animation.write(vector(entry.animation.position));
                animation_rotation.write(Quaternion(entry.animation.orientation));
            }
            true
        }),
        method!(c"TXEX_CalibrateLocation", Some("Bool"), bool, (
            input group: CName => "CName", c"group"; input key: CName => "CName", c"key";
            input has_prompt: bool => "Bool", c"hasPrompt"; input prompt: Vector4 => "Vector4", c"promptPosition";
            input prompt_rotation: Quaternion => "Quaternion", c"promptOrientation";
            input has_animation: bool => "Bool", c"hasAnimation"; input animation: Vector4 => "Vector4", c"animationPosition";
            input rotation: Quaternion => "Quaternion", c"animationOrientation";
        ), {
            registry().calibrate(name(group), name(key),
                has_prompt.then_some(Anchor { source: 2, position: position(prompt), orientation: prompt_rotation.0 }),
                has_animation.then_some(Anchor { source: 2, position: position(animation), orientation: rotation.0 }),
            )
        }),
        method!(c"TXEX_LocationKeys", Some("array:CName"), RedArray<CName>, (
            input owner: CName => "CName", c"owner"; input group: CName => "CName", c"group";
        ), {
            if group == CName::undefined() { return RedArray::default(); }
            registry().keys(name(owner), name(group)).into_iter().map(intern).collect()
        }),
        method!(c"TXEX_RegisterLocation", Some("Int32"), i32, (
            input owner: CName => "CName", c"owner"; input group: CName => "CName", c"group";
            input key: CName => "CName", c"key"; input kind: i32 => "Int32", c"kind";
            input point: Vector4 => "Vector4", c"position"; input rotation: Quaternion => "Quaternion", c"orientation";
            input node: CName => "CName", c"node"; input credential: CName => "CName", c"credential";
        ), {
            registry().register(Location::new(name(owner), name(group), name(key), kind, position(point),
                rotation.0, name(node)), credential.into())
        }),
        method!(c"TXEX_LogToiletTrace", None, (), (input trace: RedString => "String", c"trace"), {
            Framework::env().info(format_args!("[Toilet] {trace}"));
        }),
    ];
    if results.contains(&false) {
        Framework::env().error("Could not register all location bindings.");
    }
}
