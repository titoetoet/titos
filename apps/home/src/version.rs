//! Titos' version, set at build time by apps/home/dist.sh (docs/titos/UPDATE.md §3).
//!
//! `VERSION` is the crate's version, for people. `BUILD` (the commit count) is what updates
//! compare: a release is newer when its build is larger. Builds outside dist.sh (the emulator,
//! tests) have build 0 and no commit.

/// The version shown to people, e.g. "0.1.0".
pub const VERSION: &str = env!("CARGO_PKG_VERSION");

/// The commit the release was built from (short hash, "-dirty" with uncommitted changes).
pub const GIT: Option<&str> = option_env!("TITOS_GIT");

/// The device the build is for, as named in latest.json's `packages`.
pub const PLATFORM: &str = "oasis3";

/// The release's build number: the commit count, 0 when built outside dist.sh.
pub fn build() -> u32 {
    option_env!("TITOS_BUILD").and_then(|b| b.parse().ok()).unwrap_or(0)
}

/// "Titos 0.1.0 (build 1234, 984fc9e)", or "Titos 0.1.0 (dev)".
pub fn describe() -> String {
    match (build(), GIT) {
        (0, _) => format!("Titos {} (dev)", VERSION),
        (b, Some(git)) => format!("Titos {} (build {}, {})", VERSION, b, git),
        (b, None) => format!("Titos {} (build {})", VERSION, b),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn describe_names_the_version() {
        assert!(describe().starts_with(&format!("Titos {} (", VERSION)));
    }
}
