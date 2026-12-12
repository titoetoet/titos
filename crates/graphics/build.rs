use std::env;

// Titos only links two C libraries, FreeType and HarfBuzz (see `font/freetype_sys.rs`
// and `font/harfbuzz_sys.rs`). Images are decoded in Rust.
fn main() {
    let target = env::var("TARGET").unwrap();

    // Cross-compiling for the Kindle: use the prebuilt armhf libraries from the repository's
    // `libs/`. Cargo passes this search path on to every binary that depends on this crate
    // (Titos and all the apps), so they need no build script of their own.
    if target.starts_with("arm-unknown-linux-gnueabihf") {
        let libs = std::path::Path::new(&env::var("CARGO_MANIFEST_DIR").unwrap()).join("../../libs");
        println!("cargo:rustc-link-search={}", libs.display());
    }
    // On the host (tests, emulator), the system libraries are used.

    println!("cargo:rerun-if-changed=build.rs");
}
