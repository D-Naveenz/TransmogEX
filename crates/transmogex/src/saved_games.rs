//! Resolve the current Windows user's Saved Games folder independently of REDengine.

use std::{
    ffi::{OsString, c_void},
    os::windows::ffi::OsStringExt,
    path::PathBuf,
    ptr::null_mut,
    slice,
};

#[repr(C)]
struct Guid(u32, u16, u16, [u8; 8]);

// FOLDERID_SavedGames from Windows SDK KnownFolders.h.
const SAVED_GAMES: Guid = Guid(
    0x4C5C32FF,
    0xBB9D,
    0x43B0,
    [0xB5, 0xB4, 0x2D, 0x72, 0xE5, 0x4E, 0xAA, 0xA4],
);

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

/// Resolve the redirected folder without creating it or guessing a path. The
/// save observer separately checks that the selected save actually exists.
pub(crate) fn saved_games() -> Option<PathBuf> {
    const KF_FLAG_DONT_VERIFY: u32 = 0x4000;
    let mut directory = null_mut();
    let status = unsafe {
        SHGetKnownFolderPath(
            &SAVED_GAMES,
            KF_FLAG_DONT_VERIFY,
            null_mut(),
            &mut directory,
        )
    };
    let path = if status >= 0 && !directory.is_null() {
        // The shell returns a NUL-terminated UTF-16 buffer allocated with CoTaskMemAlloc.
        let mut length = 0;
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

#[cfg(test)]
mod tests {
    use super::saved_games;

    #[test]
    fn windows_recognizes_saved_games_known_folder() {
        // The folder itself may be missing on a build worker with no game installed.
        assert!(
            saved_games()
                .expect("Windows recognizes FOLDERID_SavedGames")
                .is_absolute()
        );
    }
}
