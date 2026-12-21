// Titos runs on three Kindles, all 300 dpi with white LEDs:
// - Oasis 2 (9th generation, KOA2) and Oasis 3 (10th generation, KOA3): i.MX7D boards with the
//   same 1264×1680 "Zelda" EPDC, touch panel, page turn buttons and accelerometer; only the
//   KOA3 has amber LEDs. The KOA2 stays on FW 5.16.2.1.1, soft-float (its own build target).
// - Paperwhite 12 (2024, "PW6": codename Sangria, MediaTek MT8113 "Bellatrix4"): 1272×1696,
//   MediaTek EPDC (hwtcon, see `kindle_fb`), white + amber LEDs, no page turn buttons, and its
//   LIS2DU12 accelerometer is an IIO device (not read yet). Its Signature Edition (same serial
//   codes) adds an OPT3001 light sensor, found at run time (`opt3001_present`).
//
// The model comes from `$TITOS_MODEL` (`koa2`, `koa3` or `pw12`, for the emulator), else from the
// serial number in /proc/usid. A Kindle whose serial is none of these three isn't guessed at: Titos
// doesn't start on it (`Device::detect`), rather than send one EPDC's ioctls to another. Without
// /proc/usid (the emulator, a PC) it's the Oasis 3.

use std::fmt;
use lazy_static::lazy_static;

#[derive(Debug, Copy, Clone, Eq, PartialEq)]
pub enum Model {
    KindleOasis2,
    KindleOasis3,
    KindlePaperwhite12,
}

#[derive(Debug, Copy, Clone, Eq, PartialEq)]
pub enum Orientation {
    Portrait,
    Landscape,
}

impl fmt::Display for Model {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match *self {
            Model::KindleOasis2 => write!(f, "Kindle Oasis 2"),
            Model::KindleOasis3 => write!(f, "Kindle Oasis 3"),
            Model::KindlePaperwhite12 => write!(f, "Kindle Paperwhite 12"),
        }
    }
}

#[derive(Debug)]
pub struct Device {
    pub model: Model,
    pub proto: TouchProto,
    pub dims: (u32, u32),
    pub dpi: u16,
    // An ambient light sensor read through powerd's `alsLux`.
    pub lightsensor: bool,
}

/// The Paperwhite 12 Signature Edition's light sensor, an IIO device named `opt3001`.
pub fn opt3001_present() -> bool {
    std::fs::read_dir("/sys/bus/iio/devices").into_iter().flatten().flatten()
        .any(|e| std::fs::read_to_string(e.path().join("name")).is_ok_and(|n| n.trim() == "opt3001"))
}

// Device codes, from KOReader's `frontend/device/kindle/device.lua` (koa2_set, koa3_set, pw6_set;
// FBInk's `identify_kindle` agrees). Two kinds of serial numbers (/proc/usid):
// - starting with B or 9 (Kindles up to 2015): the code is characters 3 and 4 (`B013…`), none of
//   them Titos';
// - the others (G…): characters 4 to 6, base 32 (`G0011L…`).
// The kind must be told apart first: characters 4 to 6 of an old serial (`B0133H5…`) can be a
// Paperwhite 12's code (3H5), and that Kindle then got the MediaTek ioctls and the Paperwhite's
// upstart job on its root file system.
// The same lists are in the shell scripts (system/scripts/kindle-model.sh, system/install/
// installer.sh): `tools/test-installer.sh` checks they agree with these.
pub const KOA2_CODES: [&str; 15] = ["0LM", "0LN", "0LP", "0LQ", "0P1", "0P2", "0P6", "0P7", "0P8", "0S1", "0S2", "0S3", "0S4", "0S7", "0SA"];
pub const KOA3_CODES: [&str; 6] = ["11L", "0WQ", "0WP", "0WN", "0WM", "0WL"];
pub const PW12_CODES: [&str; 10] = ["33W", "33X", "346", "349", "3H3", "3H5", "3H8", "3HA", "3J5", "3JS"];

/// The model of a serial number, `None` when it's none of Titos' Kindles.
pub fn model_from_serial(serial: &str) -> Option<Model> {
    let serial = serial.trim();
    if serial.starts_with('B') || serial.starts_with('9') {
        return None;
    }
    let code = serial.get(3..6)?;
    if KOA2_CODES.contains(&code) {
        Some(Model::KindleOasis2)
    } else if KOA3_CODES.contains(&code) {
        Some(Model::KindleOasis3)
    } else if PW12_CODES.contains(&code) {
        Some(Model::KindlePaperwhite12)
    } else {
        None
    }
}

fn model_from_name(name: &str) -> Option<Model> {
    match name.trim().to_ascii_lowercase().as_str() {
        "koa2" | "oasis2" | "kindleoasis2" => Some(Model::KindleOasis2),
        "koa3" | "oasis3" | "kindleoasis3" => Some(Model::KindleOasis3),
        "pw12" | "pw6" | "paperwhite12" | "kindlepaperwhite12" => Some(Model::KindlePaperwhite12),
        _ => None,
    }
}

/// Exit status of a Titos binary started on a Kindle it doesn't know (system/titos.sh).
pub const EXIT_UNKNOWN_KINDLE: i32 = 3;

impl Device {
    pub fn new(model: Model) -> Device {
        match model {
            Model::KindleOasis2 => Device::kindle_oasis_2(),
            Model::KindleOasis3 => Device::kindle_oasis_3(),
            Model::KindlePaperwhite12 => Device::kindle_paperwhite_12(),
        }
    }

    /// The device Titos runs on (see the top of this file). On a Kindle that isn't one of Titos'
    /// (a serial number it doesn't know, or none it can read), the process ends here, before
    /// anything opens the framebuffer: every model has its own EPDC ioctls, and a guess would send
    /// the wrong ones (TITOS_MODEL overrides, for a Kindle whose code is missing from the lists).
    pub fn detect() -> Device {
        if let Some(model) = std::env::var("TITOS_MODEL").ok().and_then(|n| model_from_name(&n)) {
            return Device::new(model);
        }
        match std::fs::read_to_string("/proc/usid") {
            Ok(serial) => match model_from_serial(&serial) {
                Some(model) => Device::new(model),
                None => {
                    eprintln!("Titos doesn't run on this Kindle (serial {}…): it runs on the Oasis 2, Oasis 3 \
                               and Paperwhite 12. Set TITOS_MODEL (koa2, koa3, pw12) if it is one of them.",
                              serial.trim().get(..6).unwrap_or(serial.trim()));
                    std::process::exit(EXIT_UNKNOWN_KINDLE);
                },
            },
            // /proc/usid exists on every Kindle: here, it's another computer (the emulator).
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Device::new(Model::KindleOasis3),
            Err(e) => {
                eprintln!("Can't read /proc/usid ({}): this Kindle's model is unknown, Titos doesn't start.", e);
                std::process::exit(EXIT_UNKNOWN_KINDLE);
            },
        }
    }

    pub fn kindle_oasis_2() -> Device {
        Device {
            model: Model::KindleOasis2,
            proto: TouchProto::MultiB,
            dims: (1264, 1680),
            dpi: 300,
            lightsensor: true,
        }
    }

    pub fn kindle_oasis_3() -> Device {
        Device {
            model: Model::KindleOasis3,
            proto: TouchProto::MultiB,
            dims: (1264, 1680),
            dpi: 300,
            lightsensor: true,
        }
    }

    pub fn kindle_paperwhite_12() -> Device {
        Device {
            model: Model::KindlePaperwhite12,
            proto: TouchProto::MultiB,
            dims: (1272, 1696),
            dpi: 300,
            lightsensor: opt3001_present(),
        }
    }

    /// The name shown in Settings (Amazon's).
    pub fn marketing_name(&self) -> &'static str {
        match self.model {
            Model::KindleOasis2 => "Kindle Oasis (9th Gen)",
            Model::KindleOasis3 => "Kindle Oasis (10th Gen)",
            Model::KindlePaperwhite12 => "Kindle Paperwhite (12th Gen)",
        }
    }

    /// A MediaTek EPDC (hwtcon) rather than the i.MX "Zelda" one.
    pub fn is_mtk(&self) -> bool {
        self.model == Model::KindlePaperwhite12
    }

    pub fn color_samples(&self) -> usize {
        1
    }

    // White and amber LEDs, except on the KOA2 (white only).
    pub fn has_natural_light(&self) -> bool {
        self.model != Model::KindleOasis2
    }

    // Read through powerd's `alsLux` (see `KindleLightSensor`): two MAX44009 on the KOA3, one
    // on the KOA2, an OPT3001 on the Paperwhite 12 Signature Edition; the plain one has none.
    pub fn has_lightsensor(&self) -> bool {
        self.lightsensor
    }

    // The Oasis' bma2x2 accelerometer (an input device); the Paperwhite's is IIO, not read.
    pub fn has_gyroscope(&self) -> bool {
        self.model != Model::KindlePaperwhite12
    }

    pub fn has_page_turn_buttons(&self) -> bool {
        self.model != Model::KindlePaperwhite12
    }

    // The kernel doesn't remap the page turn buttons when the device is rotated:
    // they need to be swapped upside down and counter clockwise (same as KOReader).
    pub fn should_invert_buttons(&self, rotation: i8) -> bool {
        rotation == 2 || rotation == 3
    }

    pub fn orientation(&self, rotation: i8) -> Orientation {
        if self.should_swap_axes(rotation) {
            Orientation::Landscape
        } else {
            Orientation::Portrait
        }
    }

    // The touch panel reports coordinates in the native (portrait) framebuffer space.
    pub fn should_mirror_axes(&self, rotation: i8) -> (bool, bool) {
        let (mxy, dir) = self.mirroring_scheme();
        let mx = (4 + (mxy + dir)) % 4;
        let my = (4 + (mxy - dir)) % 4;
        let mirror_x = mxy == rotation || mx == rotation;
        let mirror_y = mxy == rotation || my == rotation;
        (mirror_x, mirror_y)
    }

    // Returns the center and direction of the mirroring pattern.
    pub fn mirroring_scheme(&self) -> (i8, i8) {
        (2, 1)
    }

    pub fn should_swap_axes(&self, rotation: i8) -> bool {
        rotation % 2 == 1
    }

    // The framebuffer is natively portrait (FB_ROTATE_UR).
    pub fn startup_rotation(&self) -> i8 {
        0
    }

    // Return a device independent rotation value given
    // the device dependent written rotation value *n*.
    pub fn to_canonical(&self, n: i8) -> i8 {
        (4 + n - self.startup_rotation()) % 4
    }

    // Return a device dependent written rotation value given
    // the device independent rotation value *n*.
    pub fn from_canonical(&self, n: i8) -> i8 {
        (self.startup_rotation() + n) % 4
    }
}

lazy_static! {
    pub static ref CURRENT_DEVICE: Device = Device::detect();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rotations() {
        let koa3 = Device::kindle_oasis_3();
        for n in 0..4 {
            assert_eq!(koa3.from_canonical(koa3.to_canonical(n)), n);
        }
        assert_eq!(koa3.orientation(0), Orientation::Portrait);
        assert_eq!(koa3.orientation(1), Orientation::Landscape);
        assert!(!koa3.should_swap_axes(0));
        assert_eq!(koa3.should_mirror_axes(0), (false, false));
        assert_eq!(koa3.should_mirror_axes(1), (false, true));
        assert_eq!(koa3.should_mirror_axes(2), (true, true));
        assert_eq!(koa3.should_mirror_axes(3), (true, false));
        // Same portrait framebuffer and touch space on the KOA2 and the Paperwhite (checked on both).
        for other in [Device::kindle_oasis_2(), Device::kindle_paperwhite_12()] {
            for n in 0..4 {
                assert_eq!(other.should_mirror_axes(n), koa3.should_mirror_axes(n));
            }
        }
    }

    #[test]
    fn models() {
        assert_eq!(model_from_serial("G000P8XXXXXXXXXX
"), Some(Model::KindleOasis2));
        assert_eq!(model_from_serial("G000SAXXXXXXXXXX"), Some(Model::KindleOasis2));
        assert_eq!(model_from_serial("G0011LXXXXXXXXXX
"), Some(Model::KindleOasis3));
        assert_eq!(model_from_serial("G0033WXXXXXXXXXX"), Some(Model::KindlePaperwhite12));
        assert_eq!(model_from_serial("G003JSXXXXXXXXXX"), Some(Model::KindlePaperwhite12));
        assert_eq!(model_from_serial("G001VDXXXXXXXXXX"), None);
        assert_eq!(model_from_serial("G0"), None);
        assert_eq!(model_from_name("KOA2"), Some(Model::KindleOasis2));
        assert_eq!(model_from_name("PW12"), Some(Model::KindlePaperwhite12));
        let koa2 = Device::kindle_oasis_2();
        assert!(!koa2.has_natural_light() && !koa2.is_mtk());
        assert!(koa2.has_page_turn_buttons() && koa2.has_gyroscope());
        let koa3 = Device::kindle_oasis_3();
        assert!(koa3.has_natural_light() && koa3.has_page_turn_buttons() && !koa3.is_mtk());
        let pw12 = Device::kindle_paperwhite_12();
        assert!(pw12.is_mtk() && pw12.has_natural_light());
        assert!(!pw12.has_page_turn_buttons() && !pw12.has_gyroscope());
        assert_eq!(pw12.dims, (1272, 1696));
    }

    #[test]
    fn serial_kinds() {
        // An old serial (B or 9) whose characters 4 to 6 are a Paperwhite 12's or an Oasis' code:
        // never one of them.
        for tail in PW12_CODES.iter().chain(KOA3_CODES.iter()).chain(KOA2_CODES.iter()) {
            for start in ["B01", "B05", "901"] {
                let serial = format!("{}{}XXXXXXXX", start, tail);
                assert_eq!(model_from_serial(&serial), None, "{}", serial);
            }
        }
        assert_eq!(model_from_serial("B0133H5XXXXXXXXX"), None);
        assert_eq!(model_from_serial("B0D4XXXXXXXXXXXX"), None);
        assert_eq!(model_from_serial("B0"), None);
        assert_eq!(model_from_serial(""), None);
        // Other new-style Kindles (PW5 1VD, ColorSoft 3H2, Scribe 27J): not Titos'.
        for s in ["G001VDXXXXXXXXXX", "G003H2XXXXXXXXXX", "G0027JXXXXXXXXXX"] {
            assert_eq!(model_from_serial(s), None);
        }
    }
}

/// How the touch screen reports fingers (Linux input protocol).
#[derive(Debug, Copy, Clone, Eq, PartialEq)]
pub enum TouchProto {
    Single,
    MultiA,
    MultiB, // Pressure won't indicate a finger release.
    MultiC,
}
