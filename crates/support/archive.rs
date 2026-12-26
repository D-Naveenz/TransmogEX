//! Optional ArchiveXL registration for a DLL's own adjacent archive.
//!
//! ArchiveXL 1.29.4 accepts registrations before depot initialization.
//! Register the explicit file once the ArchiveXL RTTI facade is present.
//! Conventional `archive/pc/mod` deployment goes through the game loader.

use std::{
    ffi::OsString,
    os::windows::ffi::OsStringExt,
    path::PathBuf,
    sync::{
        OnceLock,
        atomic::{AtomicBool, Ordering},
    },
};

use red4ext_rs::{
    PluginOps, RttiRegistrator, RttiSystem,
    internal::PluginHandle,
    types::{CName, Function, RedString},
};

static ARCHIVE: OnceLock<String> = OnceLock::new();
static RETRIED: AtomicBool = AtomicBool::new(false);
static ATTEMPTED: AtomicBool = AtomicBool::new(false);

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetModuleFileNameW(module: PluginHandle, filename: *mut u16, capacity: u32) -> u32;
}

pub fn queue<P: PluginOps>(handle: PluginHandle) {
    let mut filename = vec![0_u16; 32_768];
    // RED4ext passes the module handle for the current DLL. The buffer is
    // writable for the advertised length and remains live for the Win32 call.
    let length = unsafe { GetModuleFileNameW(handle, filename.as_mut_ptr(), filename.len() as u32) }
        as usize;
    if length == 0 || length >= filename.len() {
        P::env().warn("Could not resolve the plugin path for adjacent archive registration");
        return;
    }
    let path = PathBuf::from(OsString::from_wide(&filename[..length])).with_extension("archive");
    if !path.is_file() {
        return;
    }
    let Some(path) = path.to_str() else {
        P::env().error("The adjacent archive path cannot be passed to ArchiveXL as UTF-8");
        return;
    };
    if ARCHIVE.set(path.to_owned()).is_ok() {
        RttiRegistrator::add(None, Some(register::<P>));
    }
}

extern "C" fn register<P: PluginOps>() {
    let Some(path) = ARCHIVE.get() else {
        return;
    };
    let method = {
        let rtti = RttiSystem::get();
        rtti.get_class(CName::new("ArchiveXL")).and_then(|facade| {
            facade
                .static_methods()
                .iter()
                .map(|method| method.as_function())
                .find(|method| method.short_name() == CName::new("RegisterArchive"))
                .map(std::ptr::from_ref)
        })
    };
    let Some(method) = method else {
        if !RETRIED.swap(true, Ordering::Relaxed) {
            P::env().warn("Waiting for the ArchiveXL registration facade");
            RttiRegistrator::add(None, Some(register::<P>));
        } else {
            P::env().error("Adjacent archive registration requires compatible ArchiveXL");
        }
        return;
    };
    if ATTEMPTED.swap(true, Ordering::Relaxed) {
        return;
    }

    // The ArchiveXL facade is native RTTI and survives the registration pass.
    // The loader has populated its metadata by this point. Drop the RTTI read
    // guard before executing because argument construction also reads RTTI.
    let method: &Function = unsafe { &*method };
    match method.execute::<_, bool>(None, (RedString::from(path.as_str()),)) {
        Ok(true) => P::env().info(format_args!("Registered adjacent archive {path}")),
        Ok(false) => P::env().error(format_args!("ArchiveXL declined adjacent archive {path}")),
        Err(error) => P::env().error(format_args!(
            "Cannot register adjacent archive {path}: {error}"
        )),
    }
}
