// Titos targets a single device: the Kindle Oasis 3 (10th generation).
// The emulator emulates the same device.

use std::fmt;
use lazy_static::lazy_static;

#[derive(Debug, Copy, Clone, Eq, PartialEq)]
pub enum Model {
    KindleOasis3,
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
        }
    }
}

#[derive(Debug)]
pub struct Device {
    pub model: Model,
    pub proto: TouchProto,
    pub dims: (u32, u32),
    pub dpi: u16,
}

impl Device {
    pub fn kindle_oasis_3() -> Device {
        Device {
            model: Model::KindleOasis3,
            proto: TouchProto::MultiB,
            dims: (1264, 1680),
            dpi: 300,
        }
    }

    pub fn color_samples(&self) -> usize {
        1
    }

    // White and amber LEDs.
    pub fn has_natural_light(&self) -> bool {
        true
    }

    // Two MAX44009, read through powerd's `alsLux` (see `KindleLightSensor`).
    pub fn has_lightsensor(&self) -> bool {
        true
    }

    pub fn has_gyroscope(&self) -> bool {
        true
    }

    pub fn has_page_turn_buttons(&self) -> bool {
        true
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
    pub static ref CURRENT_DEVICE: Device = Device::kindle_oasis_3();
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
