use magnus::{function, prelude::*, Error, Ruby};
use ratatui_core::{buffer::Buffer, layout::Rect, style::Color};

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
    let mut effect = tachyonfx::fx::fade_to_fg(
        Color::Rgb(destination[0], destination[1], destination[2]),
        (duration_ms, tachyonfx::Interpolation::Linear),
    );
    effect.process(tachyonfx::Duration::from_millis(elapsed_ms.min(duration_ms)), &mut buffer, area);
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
    Ok(())
}
