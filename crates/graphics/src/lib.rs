//! Drawing, shared by Titos and the apps: geometry (`geom`, with the `pt!`, `rect!`, `vec2!`,
//! `bndr!` macros), colors, the screen's description (`device`), the `Framebuffer` trait,
//! `Pixmap` and the drawing primitives, and text (`font`: FreeType and HarfBuzz).
//!
//! Nothing here knows about the Kindle's hardware (that's the platform layer) or about views.
//! Mostly code from Plato.

#[macro_use]
pub mod geom;
pub mod color;
pub mod unit;
pub mod device;
pub mod framebuffer;
pub mod font;
pub mod image;
