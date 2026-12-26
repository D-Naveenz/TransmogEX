//! Build the transitional C++ registration adapter against the Rust binding's SDK.

use std::path::{Path, PathBuf};

pub fn build(root: &Path, sources: &[&str]) -> cc::Build {
    let sdk = root.join("vendor/red4ext-rs/deps/RED4ext.SDK");
    let mut build = cc::Build::new();
    build
        .cpp(true)
        .std("c++23")
        .static_crt(true)
        .flag("/EHsc")
        .define("RED4EXT_STATIC_LIB", None)
        .define("WIN32_LEAN_AND_MEAN", None)
        .include(sdk.join("include"))
        .include(sdk.join("vendor/D3D12MemAlloc"))
        .include(root.join("native"));
    for source in sources {
        let path = root.join(source);
        println!("cargo:rerun-if-changed={}", path.display());
        build.file(path);
    }
    for folder in [
        "native/Camera",
        "native/Locations",
        "native/Utilities",
        "native/Wardrobe",
    ] {
        println!("cargo:rerun-if-changed={}", root.join(folder).display());
    }
    build
}

pub fn repository() -> PathBuf {
    let manifest =
        PathBuf::from(std::env::var_os("CARGO_MANIFEST_DIR").expect("Cargo manifest path"));
    manifest.join("../..")
}

pub fn symbols(pdb_name: &str) {
    if std::env::var("PROFILE").as_deref() == Ok("release") {
        println!("cargo:rustc-link-arg-cdylib=/PDBALTPATH:{pdb_name}");
    }
}
