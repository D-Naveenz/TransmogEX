#[cfg(all(windows, feature = "game"))]
#[path = "../support/native_build.rs"]
mod native_build;

fn main() {
    #[cfg(all(windows, feature = "game"))]
    {
        let root = native_build::repository();
        native_build::build(
            &root,
            &[
                "native/RustBridge.cpp",
                "native/Locations/LocationRegistry.cpp",
                "native/Locations/LocationNative.cpp",
                "native/Wardrobe/PresetCatalog.cpp",
                "native/Wardrobe/PresetBackup.cpp",
                "native/Wardrobe/PresetNative.cpp",
                "native/Wardrobe/SaveSource.cpp",
            ],
        )
        .define("TRANSMOGEX_RUST_FRAMEWORK", None)
        .define(
            "TRANSMOGEX_SAVE_STREAM_PROBE",
            if cfg!(feature = "save-stream-probe") {
                "1"
            } else {
                "0"
            },
        )
        .define(
            "TRANSMOGEX_ENABLE_SAVE_RECOVERY",
            if cfg!(feature = "save-recovery") {
                "1"
            } else {
                "0"
            },
        )
        .compile("transmogex_engine_adapter");

        println!("cargo:rustc-link-lib=bcrypt");
        if cfg!(feature = "save-stream-probe") {
            println!("cargo:rustc-link-lib=shell32");
            println!("cargo:rustc-link-lib=ole32");
        }
        native_build::symbols("TransmogEX.pdb");
    }
}
