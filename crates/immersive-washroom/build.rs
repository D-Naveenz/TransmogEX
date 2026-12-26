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
                "native/Camera/InteractionCamera.cpp",
            ],
        )
        .define("TRANSMOGEX_RUST_WASHROOM", None)
        .compile("immersive_washroom_engine_adapter");

        native_build::symbols("ImmersiveWashroom.pdb");
    }
}
