//! System → Logs: the end of the logs that Titos' scripts write on the Kindle, to read on
//! the Kindle itself when something went wrong and no computer is at hand.

use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use crate::sys;

/// Name, path on the Kindle, what it holds.
pub const LOGS: &[(&str, &str, &str)] = &[
    ("Titos", "/var/local/titos/info.log", "Titos and its apps (titos.sh, power-watch)"),
    ("USB & SSH", "/var/local/titos/usb-ssh.log", "The USB cable, SSH, drive mode (usb-ssh.sh)"),
    ("Custom mode", "/mnt/us/custom/custom-mode.log", "Stopping and starting the Amazon UI"),
    ("Battery", "/var/local/titos/battery.log", "Battery at every sleep and wake"),
];

/// The lines shown, at most.
pub const MAX_LINES: usize = 500;
/// Read from the end of the file, at most: 500 long lines fit.
const TAIL_BYTES: u64 = 256 * 1024;

pub fn path(i: usize) -> PathBuf {
    sys::device_path(LOGS[i].1)
}

/// The last `max` lines of `path`, oldest first; `Err` with why it can't be read.
pub fn tail(path: &Path, max: usize) -> Result<Vec<String>, String> {
    let mut file = File::open(path).map_err(|e| format!("Can't read {}: {}.", path.display(), e))?;
    let len = file.metadata().map(|m| m.len()).unwrap_or(0);
    let start = len.saturating_sub(TAIL_BYTES);
    file.seek(SeekFrom::Start(start)).map_err(|e| e.to_string())?;
    let mut bytes = Vec::new();
    file.read_to_end(&mut bytes).map_err(|e| e.to_string())?;
    let text = String::from_utf8_lossy(&bytes);
    let mut lines: Vec<&str> = text.lines().collect();
    // Started in the middle of a line: drop that part.
    if start > 0 && !lines.is_empty() {
        lines.remove(0);
    }
    let from = lines.len().saturating_sub(max);
    Ok(lines[from..].iter().map(|l| l.replace('\t', "    ").replace('\r', "")).collect())
}

/// Lines cut to `cols` characters (a monospace font), the rest on the next lines.
pub fn wrap(lines: &[String], cols: usize) -> Vec<String> {
    let cols = cols.max(8);
    let mut out = Vec::with_capacity(lines.len());
    for line in lines {
        let chars: Vec<char> = line.chars().filter(|c| !c.is_control()).collect();
        if chars.is_empty() {
            out.push(String::new());
            continue;
        }
        for chunk in chars.chunks(cols) {
            out.push(chunk.iter().collect());
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tails() {
        let dir = std::env::temp_dir().join(format!("settings-logs-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let p = dir.join("a.log");
        let text: String = (1..=800).map(|i| format!("line {}\tx\n", i)).collect();
        std::fs::write(&p, text).unwrap();
        let t = tail(&p, MAX_LINES).unwrap();
        assert_eq!(t.len(), MAX_LINES);
        assert_eq!(t[0], "line 301    x");
        assert_eq!(t.last().unwrap(), "line 800    x");
        // Bigger than what's read: starts at a whole line.
        let long: String = (0..4000).map(|i| format!("{:0100}\n", i)).collect();
        std::fs::write(&p, long).unwrap();
        let t = tail(&p, 10_000).unwrap();
        assert!(t.iter().all(|l| l.len() == 100));
        assert_eq!(t.last().unwrap(), &format!("{:0100}", 3999));
        assert!(tail(&dir.join("missing.log"), 10).is_err());
        std::fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn wraps() {
        let lines = vec!["abcdefghij".to_string(), String::new(), "Tiếng Việt\u{1b}[0m".to_string()];
        assert_eq!(wrap(&lines, 8), vec!["abcdefgh", "ij", "", "Tiếng Vi", "ệt[0m"]);
    }
}
