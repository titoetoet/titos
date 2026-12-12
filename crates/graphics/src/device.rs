// Titos runs on the Kindle Oasis 3 (10th generation, KOA3) and the Kindle Paperwhite
// (12th generation, 2024, "PW6": codename Sangria, MediaTek MT8113 "Bellatrix4").
// Both have a 300 dpi screen and white + amber LEDs: 1264×1680 on the Oasis, 1272×1696 on the
// Paperwhite (probed, FW 5.20.2.0.1). The Paperwhite has a MediaTek EPDC (hwtcon, see
// `kindle_fb`), no page turn buttons, and its LIS2DU12 accelerometer is an IIO device (not
// read yet). Its Signature Edition (same serial codes) adds an OPT3001 light sensor, found
// at run time (`opt3001_present`).
//
// The model comes from `$TITOS_MODEL` (`koa3` or `pw12`, for the emulator), else from the
// serial number in /proc/usid, else it's the Oasis 3 (the emulator's default).

use std::fmt;
use lazy_static::lazy_static;

#[derive(Debug, Copy, Clone, Eq, PartialEq)]
pub enum Model {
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

// Device codes: characters 4 to 6 of the serial number (/proc/usid), from KOReader's
// `frontend/device/kindle/device.lua` (koa3_set, pw6_set; FBInk's PaperWhite 6 ids agree).
const KOA3_CODES: [&str; 6] = ["11L", "0WQ", "0WP", "0WN", "0WM", "0WL"];
const PW12_CODES: [&str; 10] = ["33W", "33X", "346", "349", "3H3", "3H5", "3H8", "3HA", "3J5", "3JS"];

/// The model of a serial number, `None` when it's neither of Titos' Kindles.
pub fn model_from_serial(serial: &str) -> Option<Model> {
    let code = serial.trim().get(3..6)?;
    if KOA3_CODES.contains(&code) {
        Some(Model::KindleOasis3)
    } else if PW12_CODES.contains(&code) {
        Some(Model::KindlePaperwhite12)
    } else {
        None
    }
}

fn model_from_name(name: &str) -> Option<Model> {
    match name.trim().to_ascii_lowercase().as_str() {
        "koa3" | "oasis3" | "kindleoasis3" => Some(Model::KindleOasis3),
        "pw12" | "pw6" | "paperwhite12" | "kindlepaperwhite12" => Some(Model::KindlePaperwhite12),
        _ => None,
    }
}

impl Device {
    pub fn new(model: Model) -> Device {
        match model {
            Model::KindleOasis3 => Device::kindle_oasis_3(),
            Model::KindlePaperwhite12 => Device::kindle_paperwhite_12(),
        }
    }

    /// The device Titos runs on (see the top of this file).
    pub fn detect() -> Device {
        let model = std::env::var("TITOS_MODEL").ok().and_then(|n| model_from_name(&n))
                       .or_else(|| std::fs::read_to_string("/proc/usid").ok()
                                                                        .and_then(|s| model_from_serial(&s)))
                       .unwrap_or(Model::KindleOasis3);
        Device::new(model)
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
            Model::KindleOasis3 => "Kindle Oasis (10th Gen)",
            Model::KindlePaperwhite12 => "Kindle Paperwhite (12th Gen)",
        }
    }

    /// A MediaTek EPDC (hwtcon) rather than the i.MX "Zelda" one.
    pub fn is_mtk(&self) -> bool {
        self.model == Model::KindlePaperwhite12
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

    pub fn color_samples(&self) -> usize {
        1
    }

    // White and amber LEDs on both.
    pub fn has_natural_light(&self) -> bool {
        true
    }

    // KOA3: two MAX44009; Paperwhite 12 Signature Edition: an OPT3001; read through powerd's
    // `alsLux` (see `KindleLightSensor`). The plain Paperwhite 12 has none.
    pub fn has_lightsensor(&self) -> bool {
        self.lightsensor
    }

    // The KOA3's bma2x2 accelerometer; the Paperwhite has none.
    pub fn has_gyroscope(&self) -> bool {
        self.model == Model::KindleOasis3
    }

    pub fn has_page_turn_buttons(&self) -> bool {
        self.model == Model::KindleOasis3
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
        // Same portrait framebuffer and touch space assumed on the Paperwhite (to check on the device).
        let pw12 = Device::kindle_paperwhite_12();
        for n in 0..4 {
            assert_eq!(pw12.should_mirror_axes(n), koa3.should_mirror_axes(n));
        }
    }

    #[test]
    fn models() {
        assert_eq!(model_from_serial("G0011LXXXXXXXXXX\n"), Some(Model::KindleOasis3));
        assert_eq!(model_from_serial("G0033WXXXXXXXXXX"), Some(Model::KindlePaperwhite12));
        assert_eq!(model_from_serial("G003JSXXXXXXXXXX"), Some(Model::KindlePaperwhite12));
        assert_eq!(model_from_serial("G001VDXXXXXXXXXX"), None);
        assert_eq!(model_from_serial("G0"), None);
        assert_eq!(model_from_name("PW12"), Some(Model::KindlePaperwhite12));
        let pw12 = Device::kindle_paperwhite_12();
        assert!(pw12.is_mtk() && pw12.has_natural_light());
        assert!(!pw12.has_page_turn_buttons() && !pw12.has_gyroscope());
        assert_eq!(pw12.dims, (1272, 1696));
        assert!(!Device::kindle_oasis_3().is_mtk());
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
