use std::ffi::c_void;
use std::io::Cursor;
use std::panic::{catch_unwind, resume_unwind, AssertUnwindSafe};
use magnus::{function, prelude::*, Error, RString, Ruby, Value};
use ratatui::{buffer::{Buffer, CellDiffOption}, layout::{Rect, Size}, widgets::Widget};
use ratatui_image::{Image, protocol::{Protocol, kitty::{Kitty, KittyOptions}, sixel::Sixel}};

/// Runs `work` with the GVL released, so other Ruby threads run meanwhile.
/// `None` means an interrupt was already pending and `work` did not run.
/// `Send` keeps Ruby values out of `work`.
fn without_gvl<T>(work: impl FnOnce() -> T + Send) -> Option<T> {
    struct Call<F, T> {
        work: Option<F>,
        result: Option<std::thread::Result<T>>,
    }

    unsafe extern "C" fn run<F: FnOnce() -> T, T>(call: *mut c_void) -> *mut c_void {
        // SAFETY: `call` is the `Call<F, T>` passed with this instantiation of
        // `run`. It stays on the caller's stack, untouched, until this returns.
        let call = unsafe { &mut *call.cast::<Call<F, T>>() };
        if let Some(work) = call.work.take() {
            // A panic must not unwind into Ruby's C frames.
            call.result = Some(catch_unwind(AssertUnwindSafe(work)));
        }
        std::ptr::null_mut()
    }

    fn start<F: FnOnce() -> T, T>(call: &mut Call<F, T>) {
        // SAFETY: the caller holds the GVL and `run` matches the pointer passed
        // with it and calls no Ruby API. The `gvl2` form returns here even when
        // interrupted, so no Ruby exception jumps over this frame.
        unsafe {
            rb_sys::rb_thread_call_without_gvl2(
                Some(run::<F, T>),
                std::ptr::from_mut(call).cast(),
                None,
                std::ptr::null_mut(),
            );
        }
    }

    let mut call = Call { work: Some(work), result: None };
    start(&mut call);
    match call.result? {
        Ok(value) => Some(value),
        Err(payload) => resume_unwind(payload),
    }
}

fn build_packet(ruby: &Ruby, bytes: RString, protocol: String, width: u16, height: u16, id: u32) -> Result<serde_json::Value, Error> {
    let bad = |message: String| Error::new(ruby.exception_arg_error(), message);
    // Check byte length before copying; no Ruby calls occur while borrowed.
    let byte_length = unsafe { bytes.as_slice() }.len();
    if byte_length > 16 * 1024 * 1024 || width == 0 || height == 0 || u32::from(width) * u32::from(height) > 100_000 {
        return Err(bad("image input or cell dimensions exceed limits".into()));
    }
    let bytes = unsafe { bytes.as_slice() }.to_vec();
    loop {
        ruby.thread_check_ints()?;
        if let Some(packet) = without_gvl(|| render_packet(&bytes, &protocol, width, height, id)) {
            return packet.map_err(bad);
        }
    }
}

fn render_packet(bytes: &[u8], protocol: &str, width: u16, height: u16, id: u32) -> Result<serde_json::Value, String> {
    if protocol != "kitty" && protocol != "sixel" {
        return Err("protocol must be kitty or sixel".into());
    }
    let format = image::guess_format(bytes).map_err(|err| err.to_string())?;
    if !matches!(format, image::ImageFormat::Png | image::ImageFormat::Jpeg) {
        return Err("only PNG and JPEG are supported".into());
    }
    let dimensions = image::ImageReader::with_format(Cursor::new(bytes), format)
        .into_dimensions().map_err(|err| err.to_string())?;
    if u64::from(dimensions.0) * u64::from(dimensions.1) > 4_000_000 {
        return Err("decoded image exceeds pixel limit".into());
    }
    let mut reader = image::ImageReader::with_format(Cursor::new(bytes), format);
    let mut limits = image::Limits::default();
    limits.max_alloc = Some(64 * 1024 * 1024);
    reader.limits(limits);
    let image = reader.decode().map_err(|err| err.to_string())?;
    let size = Size::new(width, height);
    let protocol = match protocol {
        "kitty" => Protocol::Kitty(Kitty::new(image, size, id, KittyOptions::default()).map_err(|err| err.to_string())?),
        _ => Protocol::Sixel(Sixel::new(image, size, false).map_err(|err| err.to_string())?),
    };
    let area = Rect::new(0, 0, width, height);
    let mut buffer = Buffer::empty(area);
    Image::new(&protocol).render(area, &mut buffer);
    let delete = match &protocol {
        Protocol::Kitty(kitty) => kitty.delete_sequence(),
        _ => None,
    };
    let cells: Vec<serde_json::Value> = buffer.content.iter().map(|cell| {
        let (diff, forced_width) = match cell.diff_option {
            CellDiffOption::None => ("none", 0),
            CellDiffOption::Skip => ("skip", 0),
            CellDiffOption::AlwaysUpdate => ("always", 0),
            CellDiffOption::ForcedWidth(width) => ("width", width.get()),
        };
        serde_json::json!({"symbol": cell.symbol(), "fg": color_value(cell.fg),
            "bg": color_value(cell.bg), "diff": diff, "width": forced_width})
    }).collect();
    Ok(serde_json::json!({"cells": cells, "delete": delete}))
}

fn color_value(color: ratatui::style::Color) -> serde_json::Value {
    match color {
        ratatui::style::Color::Rgb(r, g, b) => serde_json::json!([r, g, b]),
        _ => serde_json::Value::Null,
    }
}

fn strict_protocol(ruby: &Ruby, value: Value) -> Result<String, Error> {
    let string = RString::from_value(value)
        .ok_or_else(|| Error::new(ruby.exception_type_error(), "protocol must be a String"))?;
    String::try_convert(string.as_value())
}

fn encode(ruby: &Ruby, bytes: RString, protocol: Value, width: u16, height: u16, id: u32) -> Result<Vec<String>, Error> {
    let protocol = strict_protocol(ruby, protocol)?;
    let packet = build_packet(ruby, bytes, protocol, width, height, id)?;
    Ok(packet["cells"].as_array().unwrap().iter()
        .map(|cell| cell["symbol"].as_str().unwrap().to_owned()).collect())
}

fn encode_packet(ruby: &Ruby, bytes: RString, protocol: Value, width: u16, height: u16, id: u32) -> Result<String, Error> {
    let protocol = strict_protocol(ruby, protocol)?;
    Ok(build_packet(ruby, bytes, protocol, width, height, id)?.to_string())
}

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    let ratatui = ruby.define_module("Ratatui")?;
    let module = ratatui.define_module("Image")?;
    module.define_singleton_method("encode", function!(encode, 5))?;
    module.define_singleton_method("encode_packet", function!(encode_packet, 5))?;
    Ok(())
}
