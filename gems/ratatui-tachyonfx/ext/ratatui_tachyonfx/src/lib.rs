use magnus::{function, prelude::*, Error, RString, Ruby};
use ratatui_core::{buffer::Buffer, layout::Rect, style::Color};

/// The most columns of the scratch buffer for a packed grid. A fade gives every cell a
/// color from its own one, so the shape of the grid does not matter.
const SCRATCH_WIDTH: usize = 1000;

fn fade(buffer: &mut Buffer, destination: &[u8], duration_ms: u32, elapsed_ms: u32) {
    let area = buffer.area;
    let mut effect = tachyonfx::fx::fade_to_fg(
        Color::Rgb(destination[0], destination[1], destination[2]),
        (duration_ms, tachyonfx::Interpolation::Linear),
    );
    effect.process(tachyonfx::Duration::from_millis(elapsed_ms.min(duration_ms)), buffer, area);
}

/// The color of a cell in the form of `Ratatui::Buffer#foregrounds`. The named
/// ones are conventional approximations, not the terminal's own palette.
fn source_color(packed: &[u8]) -> Option<Color> {
    match *packed {
        [1, red, green, blue] => Some(Color::Rgb(red, green, blue)),
        [2, _, _, 0] => Some(Color::Rgb(0, 0, 0)),
        [2, _, _, 1] => Some(Color::Rgb(255, 0, 0)),
        [2, _, _, 2] => Some(Color::Rgb(0, 128, 0)),
        [2, _, _, 4] => Some(Color::Rgb(0, 0, 255)),
        [2, _, _, 15] => Some(Color::Rgb(255, 255, 255)),
        _ => None,
    }
}

fn fade_foregrounds(
    ruby: &Ruby,
    packed: RString,
    destination: Vec<u8>,
    duration_ms: u32,
    elapsed_ms: u32,
) -> Result<RString, Error> {
    let bad = |message: &'static str| Error::new(ruby.exception_arg_error(), message);
    if duration_ms == 0 || destination.len() != 3 {
        return Err(bad("positive duration and three destination RGB bytes required"));
    }
    // SAFETY: no Ruby code runs before the bytes are copied.
    let mut packed = unsafe { packed.as_slice() }.to_vec();
    let count = packed.len() / 4;
    if packed.len() % 4 != 0 || count > 1_000_000 {
        return Err(bad("four color bytes per cell and at most one million cells required"));
    }
    let width = count.clamp(1, SCRATCH_WIDTH);
    let height = count.div_ceil(width);
    let mut buffer = Buffer::empty(Rect::new(0, 0, width as u16, height as u16));
    for (cell, color) in buffer.content.iter_mut().zip(packed.chunks_exact(4)) {
        cell.fg = source_color(color).unwrap_or(Color::Reset);
    }
    fade(&mut buffer, &destination, duration_ms, elapsed_ms);
    for (cell, color) in buffer.content.iter().zip(packed.chunks_exact_mut(4)) {
        if let (Some(_), Color::Rgb(red, green, blue)) = (source_color(color), cell.fg) {
            color.copy_from_slice(&[1, red, green, blue]);
        }
    }
    Ok(ruby.str_from_slice(&packed))
}

fn fade_rgb(
    ruby: &Ruby,
    rows: Vec<String>,
    colors: Vec<Vec<u8>>,
    destination: Vec<u8>,
    duration_ms: u32,
    elapsed_ms: u32,
) -> Result<Vec<Vec<u8>>, Error> {
    let bad = |message: &str| Error::new(ruby.exception_arg_error(), message.to_owned());
    if duration_ms == 0 || destination.len() != 3 {
        return Err(bad("positive duration and three destination RGB bytes required"));
    }
    let height = rows.len();
    let width = rows.first().map_or(0, |row| row.chars().count());
    if height > 65535 || width > 65535 || width.saturating_mul(height) > 1_000_000 {
        return Err(bad("grid dimensions exceed limits"));
    }
    if rows.iter().any(|row| row.chars().count() != width)
        || colors.len() != width * height || colors.iter().any(|rgb| rgb.len() != 3) {
        return Err(bad("rectangular rows and one RGB triple per cell required"));
    }
    let area = Rect::new(0, 0, width as u16, height as u16);
    let mut buffer = Buffer::empty(area);
    for (index, color) in colors.iter().enumerate() {
        buffer.content[index].set_fg(Color::Rgb(color[0], color[1], color[2]));
    }
    fade(&mut buffer, &destination, duration_ms, elapsed_ms);
    Ok(buffer.content.iter().map(|cell| match cell.fg {
        Color::Rgb(r, g, b) => vec![r, g, b],
        _ => vec![0, 0, 0],
    }).collect())
}

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    let ratatui = ruby.define_module("Ratatui")?;
    let module = ratatui.define_module("Tachyonfx")?;
    module.define_singleton_method("fade_rgb", function!(fade_rgb, 5))?;
    module.define_singleton_method("fade_foregrounds", function!(fade_foregrounds, 4))?;
    Ok(())
}
