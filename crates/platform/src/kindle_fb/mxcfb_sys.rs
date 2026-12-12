#![allow(unused)]
// i.MX EPDC ioctls for the Kindle Zelda platform (Oasis 2, Oasis 3).
// Reference: FBInk, `eink/mxcfb-kindle.h`.

use std::mem;
use nix::{ioctl_write_ptr, ioctl_readwrite};

const MAGIC: u8 = b'F';

ioctl_write_ptr!(send_update_zelda, MAGIC, 0x2E, MxcfbUpdateDataZelda);
ioctl_readwrite!(wait_for_update, MAGIC, 0x2F, MxcfbUpdateMarkerData);

#[repr(C)]
#[derive(Clone, Debug)]
pub struct MxcfbRect {
    pub top: u32,
    pub left: u32,
    pub width: u32,
    pub height: u32,
}

impl Default for MxcfbRect {
    fn default() -> Self {
        unsafe { mem::zeroed() }
    }
}

#[repr(C)]
#[derive(Clone, Debug)]
pub struct MxcfbUpdateMarkerData {
    pub update_marker: u32,
    pub collision_test: u32,
}

#[repr(C)]
#[derive(Clone, Debug, Default)]
pub struct MxcfbAltBufferData {
    pub phys_addr: u32,
    pub width: u32,
    pub height: u32,
    pub alt_update_region: MxcfbRect,
}

#[repr(C)]
#[derive(Clone, Debug)]
pub struct MxcfbUpdateDataZelda {
    pub update_region: MxcfbRect,
    pub waveform_mode: u32,
    pub update_mode: u32,
    pub update_marker: u32,
    pub temp: libc::c_int,
    pub flags: libc::c_uint,
    pub dither_mode: libc::c_int,
    pub quant_bit: libc::c_int,
    pub alt_buffer_data: MxcfbAltBufferData,
    pub hist_bw_waveform_mode: u32,
    pub hist_gray_waveform_mode: u32,
    pub ts_pxp: u32,
    pub ts_epdc: u32,
}

pub const WAVEFORM_MODE_AUTO: u32 = 0x101;

pub const ZELDA_WAVEFORM_MODE_DU: u32     = 1;
pub const ZELDA_WAVEFORM_MODE_GC16: u32   = 2;
pub const ZELDA_WAVEFORM_MODE_GL16: u32   = 3;
pub const ZELDA_WAVEFORM_MODE_GLR16: u32  = 4;
pub const ZELDA_WAVEFORM_MODE_GLD16: u32  = 5;
pub const ZELDA_WAVEFORM_MODE_A2: u32     = 6;
pub const ZELDA_WAVEFORM_MODE_GCK16: u32  = 8;
pub const ZELDA_WAVEFORM_MODE_GLKW16: u32 = 9;

pub const UPDATE_MODE_PARTIAL: u32 = 0x0;
pub const UPDATE_MODE_FULL: u32    = 0x1;

pub const TEMP_USE_AMBIENT: libc::c_int = 0x1000;

pub const EPDC_FLAG_ENABLE_INVERSION: libc::c_uint = 0x01;
pub const EPDC_FLAG_FORCE_MONOCHROME: libc::c_uint = 0x02;
pub const ZELDA_EPDC_FLAG_USE_DITHERING_Y4: libc::c_uint = 0x4000;
pub const ZELDA_EPDC_FLAG_USE_REGAL: libc::c_uint = 0x8000;

pub const EPDC_FLAG_USE_DITHERING_PASSTHROUGH: libc::c_int = 0;
pub const EPDC_FLAG_USE_DITHERING_ORDERED: libc::c_int = 3;

#[cfg(test)]
mod tests {
    use super::*;

    // The kernel derives the ioctl number from the struct size, so it must match exactly.
    #[test]
    fn zelda_struct_size() {
        assert_eq!(mem::size_of::<MxcfbUpdateDataZelda>(), 88);
    }
}
