fn main() {
    // SDL2 functions we interpose (the gamepad reads in src/input.rs) resolve
    // at load time against the SDL2.framework the game already loads, so we do
    // not link it here.
    println!("cargo:rustc-cdylib-link-arg=-Wl,-undefined,dynamic_lookup");
}
