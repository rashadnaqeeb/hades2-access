fn main() {
    // The workspace also builds on Windows, where this crate compiles to
    // nothing (see src/lib.rs).
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("macos") {
        return;
    }
    // SDL2 functions we interpose (the gamepad reads in src/input.rs) resolve
    // at load time against the SDL2.framework the game already loads, so we do
    // not link it here.
    println!("cargo:rustc-cdylib-link-arg=-Wl,-undefined,dynamic_lookup");
}
