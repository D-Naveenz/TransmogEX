//! Optional 2.51 save-stream probe. Only the checked container vtable may be
//! hooked, and only the checked load-stream vtable may supply a save name.
//! See docs/evidence/2.51-save-stream.md for the executable and MSVC ABI.

use std::{
    ffi::{OsString, c_void},
    mem::{MaybeUninit, size_of},
    os::windows::ffi::OsStringExt,
    path::PathBuf,
    ptr::{self, null_mut},
    slice,
    sync::{
        Mutex,
        atomic::{AtomicPtr, AtomicUsize, Ordering},
    },
};

use red4ext_rs::{
    PluginOps,
    internal::{PluginHandle, Sdk},
    types::RedString,
};

use crate::{
    plugin::Framework,
    preset_backup,
    save_source::{SaveSource, parse_save_slot},
};

const CONTAINER_VTABLE: usize = 0x47B22B0;
const LOAD: usize = 0x21228A0;
const LOAD_SLOT: usize = 0x148 / size_of::<usize>();
const STREAM_VTABLE: usize = 0x49F1F30;
const GET_NAME: usize = 0x39BD550;
const GET_NAME_SLOT: usize = 0x58 / size_of::<usize>();

type Load = unsafe extern "C" fn(*mut c_void, *const c_void, *mut bool, *mut c_void);
type GetName = unsafe extern "C" fn(*const c_void, *mut RedString) -> *mut RedString;

static IMAGE: AtomicUsize = AtomicUsize::new(0);
static ORIGINAL: AtomicPtr<c_void> = AtomicPtr::new(null_mut());
static SOURCE: Mutex<SaveSource> = Mutex::new(SaveSource::new());

#[repr(C)]
struct Page {
    base: *mut c_void,
    allocation_base: *mut c_void,
    allocation_protect: u32,
    partition: u16,
    size: usize,
    state: u32,
    protect: u32,
    kind: u32,
}

#[repr(C)]
struct Guid(u32, u16, u16, [u8; 8]);
const SAVED_GAMES: Guid = Guid(
    0x4C5C32FF,
    0xBB9D,
    0x43B0,
    [0xBF, 0x7D, 0x6A, 0x32, 0x27, 0xF5, 0x0A, 0x40],
);

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetModuleHandleW(name: *const u16) -> *mut c_void;
    fn VirtualQuery(address: *const c_void, page: *mut Page, length: usize) -> usize;
}

#[link(name = "shell32")]
unsafe extern "system" {
    fn SHGetKnownFolderPath(
        folder: *const Guid,
        flags: u32,
        token: *mut c_void,
        path: *mut *mut u16,
    ) -> i32;
}

#[link(name = "ole32")]
unsafe extern "system" {
    fn CoTaskMemFree(pointer: *mut c_void);
}

pub(crate) fn install(handle: PluginHandle, sdk: &Sdk) {
    let env = Framework::env();
    env.info(format_args!(
        "preset_source phase=probe recovery={}",
        u8::from(cfg!(feature = "save-recovery"))
    ));
    let image = unsafe { GetModuleHandleW(ptr::null()) } as usize;
    let entry = (image + CONTAINER_VTABLE + LOAD_SLOT * size_of::<usize>()) as *const usize;
    let mut page = MaybeUninit::<Page>::uninit();
    if image == 0
        || unsafe { VirtualQuery(entry.cast(), page.as_mut_ptr(), size_of::<Page>()) }
            != size_of::<Page>()
    {
        env.error("preset_source phase=hook installed=0 reason=unverified_container");
        return;
    }
    let page = unsafe { page.assume_init() };
    if page.allocation_base as usize != image
        || page.state != 0x1000
        || page.protect & 0x101 != 0
        || unsafe { entry.read() } != image + LOAD
    {
        env.error("preset_source phase=hook installed=0 reason=unverified_container");
        return;
    }
    let Some(attach) = (unsafe { sdk.hooking.as_ref() }).and_then(|hooking| hooking.Attach) else {
        env.error("preset_source phase=hook installed=0 reason=hooking_api_unavailable");
        return;
    };
    // Installation occurs during DLL load, before gameplay can invoke this vtable.
    IMAGE.store(image, Ordering::Release);
    let mut original = null_mut();
    let installed = unsafe {
        attach(
            handle,
            (image + LOAD) as *mut c_void,
            on_load as *mut c_void,
            &mut original,
        )
    };
    if installed && !original.is_null() {
        ORIGINAL.store(original, Ordering::Release);
        env.info(format_args!(
            "preset_source phase=hook installed=1 target_rva=0x{LOAD:X}"
        ));
    } else {
        if installed
            && let Some(detach) =
                (unsafe { sdk.hooking.as_ref() }).and_then(|hooking| hooking.Detach)
        {
            unsafe { detach(handle, (image + LOAD) as *mut c_void) };
        }
        env.error("preset_source phase=hook installed=0 reason=attach_failed");
    }
}

fn saved_games() -> Option<PathBuf> {
    let mut directory = null_mut();
    let status = unsafe { SHGetKnownFolderPath(&SAVED_GAMES, 0, null_mut(), &mut directory) };
    let path = if status >= 0 && !directory.is_null() {
        let mut length = 0;
        // SHGetKnownFolderPath owns this NUL-terminated buffer until CoTaskMemFree.
        unsafe {
            while directory.add(length).read() != 0 {
                length += 1;
            }
            Some(PathBuf::from(OsString::from_wide(slice::from_raw_parts(
                directory, length,
            ))))
        }
    } else {
        None
    };
    unsafe { CoTaskMemFree(directory.cast()) };
    path
}

/// # Safety
/// Non-null stream pointers are engine-owned for the duration of the load hook.
unsafe fn read_source(stream: *const c_void, attempt: u64) -> Result<String, &'static str> {
    if stream.is_null() {
        return Err("null_stream");
    }
    let base = IMAGE.load(Ordering::Acquire);
    let vtable = unsafe { stream.cast::<*const usize>().read() };
    if vtable as usize != base + STREAM_VTABLE
        || unsafe { vtable.add(GET_NAME_SLOT).read() } != base + GET_NAME
    {
        return Err("unverified_stream");
    }
    // The checked MSVC method takes the stream in RCX and an uninitialized
    // CString return slot in RDX. RedString owns and destroys the engine result.
    let get_name: GetName = unsafe { std::mem::transmute(base + GET_NAME) };
    let mut storage = MaybeUninit::<RedString>::uninit();
    if unsafe { get_name(stream, storage.as_mut_ptr()) } != storage.as_mut_ptr() {
        return Err("unexpected_string_result");
    }
    let engine_name = unsafe { storage.assume_init() };
    let text = std::str::from_utf8(engine_name.as_bytes()).map_err(|_| "unrecognized_slot")?;
    let slot = parse_save_slot(text).ok_or("unrecognized_slot")?;
    let root = saved_games()
        .ok_or("saved_games_unavailable")?
        .join("CD Projekt Red/Cyberpunk 2077");
    let root = root.canonicalize().map_err(|_| "save_root_unavailable")?;
    let path = root.join(slot).join("sav.dat");
    let selected = path.canonicalize().map_err(|_| "save_path_unavailable")?;
    if selected != path {
        return Err("save_path_unavailable");
    }
    let fingerprint = preset_backup::fingerprint(&selected).ok_or("fingerprint_unavailable")?;
    Framework::env().info(format_args!(
        "preset_source phase=stream attempt={attempt} slot={slot} fingerprint={fingerprint}"
    ));
    Ok(fingerprint)
}

/// # Safety
/// The runtime calls this detour with the verified container vtable signature.
unsafe extern "C" fn on_load(
    system: *mut c_void,
    jobs: *const c_void,
    success: *mut bool,
    stream: *mut c_void,
) {
    let attempt = SOURCE
        .lock()
        .unwrap_or_else(|error| error.into_inner())
        .begin();
    let id = attempt.id();
    let env = Framework::env();
    env.info(format_args!("preset_source phase=load_begin attempt={id}"));
    let fingerprint = match unsafe { read_source(stream, id) } {
        Ok(value) => Some(value),
        Err(error) => {
            env.warn(format_args!(
                "preset_source phase=stream attempt={id} result={error}"
            ));
            None
        }
    };
    let original: Load = unsafe { std::mem::transmute(ORIGINAL.load(Ordering::Acquire)) };
    unsafe { original(system, jobs, success, stream) };
    let succeeded = unsafe { success.as_ref() }.copied().unwrap_or(false);
    let observed = fingerprint.is_some();
    let current = SOURCE
        .lock()
        .unwrap_or_else(|error| error.into_inner())
        .complete(attempt, succeeded, fingerprint);
    env.info(format_args!(
        "preset_source phase=load_return attempt={id} local_success={} pending={} current={}",
        u8::from(succeeded),
        u8::from(succeeded && observed && current),
        u8::from(current)
    ));
}

pub(crate) fn session(ready: bool, restored: bool) -> Option<String> {
    let mut source = SOURCE.lock().unwrap_or_else(|error| error.into_inner());
    let observation = if ready {
        source.ready(restored)
    } else {
        source.end()
    };
    let attempt = observation.as_ref().map_or(0, |value| value.attempt.id());
    let fingerprint = observation.and_then(|value| value.fingerprint);
    if ready {
        Framework::env().info(format_args!(
            "preset_source phase=session_ready restored={} attempt={attempt} fingerprint={}",
            u8::from(restored),
            fingerprint.as_deref().unwrap_or("none")
        ));
    } else {
        Framework::env().info(format_args!(
            "preset_source phase=session_ending cleared_attempt={attempt}"
        ));
    }
    if cfg!(feature = "save-recovery") && ready {
        fingerprint
    } else {
        None
    }
}
