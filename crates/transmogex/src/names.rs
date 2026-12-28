//! Intern and resolve REDengine names at the script boundary.

use red4ext_rs::types::{CName, CNamePool};
use std::ffi::CString;

pub fn intern(text: &str) -> CName {
    if text.is_empty() {
        return CName::undefined();
    }
    CString::new(text)
        .ok()
        .map_or_else(CName::undefined, |name| CNamePool::add_cstr(&name))
}

pub fn name(value: CName) -> &'static str {
    if value == CName::undefined() {
        ""
    } else {
        value.try_as_str().unwrap_or_default()
    }
}
