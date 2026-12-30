//! REDengine 2.51 lifecycle observations at the quest system's IGameSystem
//! virtual methods. See docs/evidence/rust-cutover-probe.md for the upstream
//! phase mapping, the executable evidence, and the remaining live checks.

use std::{
    ffi::c_void,
    mem::size_of,
    ptr::null_mut,
    sync::{
        LazyLock, Mutex,
        atomic::{AtomicBool, AtomicPtr, AtomicUsize, Ordering},
    },
};

use red4ext_rs::{
    PluginOps,
    internal::{PluginHandle, Sdk},
    types::{CName, IScriptable, WeakRef},
};

use crate::{
    plugin::Framework,
    runtime_memory::{executable_base, readable_in_image},
    session_lifecycle::{Event, Lifecycle},
};

const IMAGE_SIZE: usize = 0x6BBF000;
const IMAGE_TIMESTAMP: u32 = 0x6B0DCF48;
const QUESTS_VTABLE: usize = 0x48DC458;
const INK_SINGLETON: usize = 0x55A4648;
const INK_REQUESTS_HANDLER: usize = 0x370;

type WorldCallback = unsafe extern "C" fn(*mut c_void, *mut c_void);
type StartCallback = unsafe extern "C" fn(*mut c_void);

static INSTALLED: AtomicBool = AtomicBool::new(false);
static IMAGE: AtomicUsize = AtomicUsize::new(0);
static LIFECYCLE: LazyLock<Mutex<Lifecycle>> = LazyLock::new(|| Mutex::new(Lifecycle::default()));
static WORLD_ATTACHED: AtomicPtr<c_void> = AtomicPtr::new(null_mut());
static GAME_PREPARED: AtomicPtr<c_void> = AtomicPtr::new(null_mut());
static BEFORE_WORLD_DETACH: AtomicPtr<c_void> = AtomicPtr::new(null_mut());
static WORLD_DETACHED: AtomicPtr<c_void> = AtomicPtr::new(null_mut());

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetCurrentThreadId() -> u32;
}

fn verified_image() -> Option<usize> {
    let image = executable_base();
    if image == 0 || !readable_in_image(image, image, 0x40) {
        return None;
    }
    let dos = image as *const u8;
    if unsafe { dos.cast::<u16>().read_unaligned() } != 0x5A4D {
        return None;
    }
    let pe_offset = unsafe { dos.add(0x3C).cast::<u32>().read_unaligned() } as usize;
    let header = image.checked_add(pe_offset)?;
    if !readable_in_image(image, header, 0x54) {
        return None;
    }
    let pe = header as *const u8;
    let u16_at = |offset| unsafe { pe.add(offset).cast::<u16>().read_unaligned() };
    let u32_at = |offset| unsafe { pe.add(offset).cast::<u32>().read_unaligned() };
    (u32_at(0) == 0x4550
        && u16_at(4) == 0x8664
        && u32_at(8) == IMAGE_TIMESTAMP
        && u16_at(0x18) == 0x20B
        && u32_at(0x50) as usize == IMAGE_SIZE
        && readable_in_image(image, image + INK_SINGLETON, size_of::<usize>()))
    .then_some(image)
}

struct Hook {
    slot: usize,
    rva: usize,
    prologue: &'static [u8],
    detour: *mut c_void,
    trampoline: &'static AtomicPtr<c_void>,
}

impl Hook {
    fn matches(&self, image: usize) -> bool {
        let table_entry = image + QUESTS_VTABLE + self.slot;
        let target = image + self.rva;
        readable_in_image(image, table_entry, size_of::<usize>())
            && readable_in_image(image, target, self.prologue.len())
            && unsafe { (table_entry as *const usize).read() } == target
            && unsafe { std::slice::from_raw_parts(target as *const u8, self.prologue.len()) }
                == self.prologue
    }
}

/// Install before the engine can dispatch these methods. Check the image,
/// table entries, and code bytes before attaching. If any hook fails, roll
/// back the earlier attachments and leave lifecycle observation disabled.
pub(crate) fn install(handle: PluginHandle, sdk: &Sdk) {
    let env = Framework::env();
    let Some(image) = verified_image() else {
        env.warn("session_lifecycle phase=hook installed=0 reason=unverified_image");
        return;
    };
    let Some((attach, detach)) =
        (unsafe { sdk.hooking.as_ref() }).and_then(|api| api.Attach.zip(api.Detach))
    else {
        env.warn("session_lifecycle phase=hook installed=0 reason=hooking_api_unavailable");
        return;
    };
    let hooks = [
        Hook {
            slot: 0x110,
            rva: 0x2C3FEC0,
            prologue: b"\x48\x8b\xc4\x53\x48\x83\xec\x60\x48\x89\x78\x18",
            detour: on_world_attached as *mut c_void,
            trampoline: &WORLD_ATTACHED,
        },
        Hook {
            slot: 0x158,
            rva: 0x2C421C0,
            prologue: b"\xe9\x1b\x8a\x00\x00\xcc\xcc\xcc",
            detour: on_game_prepared as *mut c_void,
            trampoline: &GAME_PREPARED,
        },
        Hook {
            slot: 0x118,
            rva: 0x2C40130,
            prologue: b"\x40\x53\x48\x83\xec\x20\x48\x8b\x01\xb2\x03\x48",
            detour: on_before_world_detach as *mut c_void,
            trampoline: &BEFORE_WORLD_DETACH,
        },
        Hook {
            slot: 0x120,
            rva: 0x2C40170,
            prologue: b"\x48\x8b\xc4\x57\x41\x56\x41\x57\x48\x83\xec\x60",
            detour: on_world_detached as *mut c_void,
            trampoline: &WORLD_DETACHED,
        },
    ];
    if let Some(hook) = hooks.iter().find(|hook| !hook.matches(image)) {
        env.warn(format_args!(
            "session_lifecycle phase=hook installed=0 reason=unverified_target rva=0x{:X}",
            hook.rva
        ));
        return;
    }
    for (index, hook) in hooks.iter().enumerate() {
        let target = (image + hook.rva) as *mut c_void;
        let mut original = null_mut();
        let attached = unsafe { attach(handle, target, hook.detour, &mut original) };
        if !attached || original.is_null() {
            let count = index + usize::from(attached);
            for earlier in hooks[..count].iter().rev() {
                unsafe { detach(handle, (image + earlier.rva) as *mut c_void) };
            }
            env.warn(format_args!(
                "session_lifecycle phase=hook installed=0 reason=attach_failed rva=0x{:X}",
                hook.rva
            ));
            return;
        }
        hook.trampoline.store(original, Ordering::Release);
    }
    IMAGE.store(image, Ordering::Release);
    INSTALLED.store(true, Ordering::Release);
    env.info("session_lifecycle phase=hook installed=1 source=quests_system");
}

/// Query the stock requests handler exactly at world attach, as Codeware
/// does. Classification failure leaves this world out of the playable trace.
///
/// # Safety
/// Call on the engine's world-attach path after the checked image is published.
/// Ink owns this weak handle and does not replace it while this path borrows it.
unsafe fn is_pregame() -> Option<bool> {
    let image = IMAGE.load(Ordering::Acquire);
    let ink = unsafe { ((image + INK_SINGLETON) as *const *const u8).read() };
    if ink.is_null() {
        return None;
    }
    let weak = unsafe { &*ink.add(INK_REQUESTS_HANDLER).cast::<WeakRef<IScriptable>>() };
    let handler = weak.clone().upgrade()?;
    let receiver = unsafe { handler.instance() }?;
    let method = match receiver.class().get_method(CName::new("IsPreGame")) {
        Ok(method) => method,
        Err(mut candidates) => {
            let method = candidates.next()?;
            if candidates.next().is_some() {
                return None;
            }
            method
        }
    };
    method.as_function().execute(Some(receiver), ()).ok()
}

fn observe(system: *mut c_void, event: Event) {
    if !INSTALLED.load(Ordering::Acquire) {
        return;
    }
    let session = LIFECYCLE
        .lock()
        .unwrap_or_else(|error| error.into_inner())
        .observe(system as usize, event);
    let env = Framework::env();
    let name = event.name();
    let thread = unsafe { GetCurrentThreadId() };
    match session {
        Some(session) => env.info(format_args!(
            "session_lifecycle source=quests_system event={name} generation={} thread={thread}",
            session.generation,
        )),
        None => env.debug(format_args!(
            "session_lifecycle source=quests_system event={name} generation=none thread={thread}"
        )),
    }
}

// RED4ext calls these detours with the checked MSVC signatures from the quest
// system vtable. Each trampoline is initialized during loader startup. Engine
// receivers and scenes are borrowed only for the duration of the original call.
unsafe extern "C" fn on_world_attached(system: *mut c_void, scene: *mut c_void) {
    let original: WorldCallback =
        unsafe { std::mem::transmute(WORLD_ATTACHED.load(Ordering::Acquire)) };
    unsafe { original(system, scene) };
    if INSTALLED.load(Ordering::Acquire) {
        match unsafe { is_pregame() } {
            Some(false) => observe(system, Event::BeforeStart(scene as usize)),
            Some(true) => Framework::env().info("session_lifecycle world=ignored reason=pregame"),
            None => Framework::env().warn("session_lifecycle world=ignored reason=pregame_unknown"),
        }
    }
}

unsafe extern "C" fn on_game_prepared(system: *mut c_void) {
    let original: StartCallback =
        unsafe { std::mem::transmute(GAME_PREPARED.load(Ordering::Acquire)) };
    unsafe { original(system) };
    observe(system, Event::Start);
}

unsafe extern "C" fn on_before_world_detach(system: *mut c_void, scene: *mut c_void) {
    let original: WorldCallback =
        unsafe { std::mem::transmute(BEFORE_WORLD_DETACH.load(Ordering::Acquire)) };
    observe(system, Event::BeforeEnd(scene as usize));
    unsafe { original(system, scene) };
}

unsafe extern "C" fn on_world_detached(system: *mut c_void, scene: *mut c_void) {
    let original: WorldCallback =
        unsafe { std::mem::transmute(WORLD_DETACHED.load(Ordering::Acquire)) };
    unsafe { original(system, scene) };
    observe(system, Event::End(scene as usize));
}
