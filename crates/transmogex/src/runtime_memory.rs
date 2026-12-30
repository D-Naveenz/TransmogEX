//! Inspect mapped executable memory before reading a version-specific hook target.

use std::{
    ffi::c_void,
    mem::{MaybeUninit, size_of},
    ptr,
};

#[repr(C)]
struct Page {
    base: usize,
    allocation_base: usize,
    allocation_protect: u32,
    partition: u16,
    size: usize,
    state: u32,
    protect: u32,
    kind: u32,
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetModuleHandleW(name: *const u16) -> *mut c_void;
    fn VirtualQuery(address: *const c_void, page: *mut Page, length: usize) -> usize;
}

pub(crate) fn executable_base() -> usize {
    unsafe { GetModuleHandleW(ptr::null()) as usize }
}

/// Test the complete range against a committed, readable region of the main
/// executable. Callers still verify the contents and expected engine ABI.
pub(crate) fn readable_in_image(image: usize, address: usize, length: usize) -> bool {
    let mut page = MaybeUninit::<Page>::uninit();
    if unsafe {
        VirtualQuery(
            address as *const c_void,
            page.as_mut_ptr(),
            size_of::<Page>(),
        )
    } != size_of::<Page>()
    {
        return false;
    }
    let page = unsafe { page.assume_init() };
    page.allocation_base == image
        && page.state == 0x1000 // MEM_COMMIT
        && page.protect & 0x100 == 0 // PAGE_GUARD
        && matches!(page.protect & 0xFF, 0x02 | 0x04 | 0x08 | 0x20 | 0x40 | 0x80)
        && address >= page.base
        && length <= page.size.saturating_sub(address - page.base)
}
