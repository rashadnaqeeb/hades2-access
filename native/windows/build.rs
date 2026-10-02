//! Forwards every export of the real winmm.dll, so the game, SDL and anything
//! else that imports WINMM.dll gets the system's functions through us.
//!
//! Each forwarder names the real DLL by its full path, which the loader
//! accepts. The path is the build machine's System32; installers will need a
//! runtime answer for players whose Windows lives elsewhere.

fn main() {
    println!("cargo:rerun-if-changed=winmm.exports");
    println!("cargo:rerun-if-env-changed=SystemRoot");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    let system_root = std::env::var("SystemRoot").unwrap_or_else(|_| r"C:\Windows".to_owned());
    let real = format!(r"{system_root}\System32\winmm");
    let exports = std::fs::read_to_string("winmm.exports").expect("winmm.exports is missing");
    for name in exports.lines().map(str::trim).filter(|line| !line.is_empty() && !line.starts_with('#')) {
        println!("cargo:rustc-cdylib-link-arg=/EXPORT:{name}={real}.{name}");
    }
}
