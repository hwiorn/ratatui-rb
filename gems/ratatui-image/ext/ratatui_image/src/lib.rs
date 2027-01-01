use std::io::Cursor;
use magnus::{function, prelude::*, Error, RString, Ruby, Value};
use ratatui::{buffer::{Buffer, CellDiffOption}, layout::{Rect, Size}, widgets::Widget};
use ratatui_image::{Image, protocol::{Protocol, kitty::{Kitty, KittyOptions}, sixel::Sixel}};

fn build_packet(ruby: &Ruby, bytes: RString, protocol: String, width: u16, height: u16, id: u32) -> Result<serde_json::Value, Error> {
    let bad = |message: String| Error::new(ruby.exception_arg_error(), message);
    // Check byte length before copying; no Ruby calls occur while borrowed.
    let byte_length = unsafe { bytes.as_slice() }.len();
    if byte_length > 16 * 1024 * 1024 || width == 0 || height == 0 || u32::from(width) * u32::from(height) > 100_000 {
        return Err(bad("image input or cell dimensions exceed limits".into()));
    }
    let bytes = unsafe { bytes.as_slice() }.to_vec();
    if protocol != "kitty" && protocol != "sixel" {
        return Err(bad("protocol must be kitty or sixel".into()));
    }
    let format = image::guess_format(&bytes).map_err(|err| bad(err.to_string()))?;
    if !matches!(format, image::ImageFormat::Png | image::ImageFormat::Jpeg) {
        return Err(bad("only PNG and JPEG are supported".into()));
    }
    let dimensions = image::ImageReader::with_format(Cursor::new(&bytes), format)
        .into_dimensions().map_err(|err| bad(err.to_string()))?;
    if u64::from(dimensions.0) * u64::from(dimensions.1) > 4_000_000 {
        return Err(bad("decoded image exceeds pixel limit".into()));
    }
    let mut reader = image::ImageReader::with_format(Cursor::new(&bytes), format);
    let mut limits = image::Limits::default();
    limits.max_alloc = Some(64 * 1024 * 1024);
    reader.limits(limits);
    let image = reader.decode().map_err(|err| bad(err.to_string()))?;
    let size = Size::new(width, height);
    let protocol = match protocol.as_str() {
        "kitty" => Protocol::Kitty(Kitty::new(image, size, id, KittyOptions::default()).map_err(|err| bad(err.to_string()))?),
        _ => Protocol::Sixel(Sixel::new(image, size, false).map_err(|err| bad(err.to_string()))?),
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
