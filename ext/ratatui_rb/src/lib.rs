//! Native Ruby bindings for the ratatui terminal UI library.
//!
//! This crate exposes ratatui's API to Ruby via magnus. The binding follows a
//! hybrid strategy: faithful immediate-mode wrappers (Terminal/Frame/widgets)
//! alongside declarative value objects that the Glimmer DSL renders in one call.

use magnus::{function, prelude::*, Error, Ruby};

mod buffer;
mod calendar;
mod canvas;
mod chart;
mod charts;
mod events;
mod geometry;
mod image_data;
mod input_reader;
mod layout;
mod style;
mod terminal;
mod text;
mod tracked_backend;
mod widgets;

/// Version of the compiled native extension, sourced from Cargo's package
/// version so it stays in lock-step with `Ratatui::VERSION` on the Ruby side.
fn native_version() -> String {
    env!("CARGO_PKG_VERSION").to_string()
}

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    let module = ruby.define_module("Ratatui")?;
    module.define_singleton_method("native_version", function!(native_version, 0))?;
    geometry::init(ruby, &module)?;
    layout::init(ruby, &module)?;
    style::init(ruby, &module)?;
    buffer::init(ruby, &module)?;
    text::init(ruby, &module)?;
    widgets::init(ruby, &module)?;
    charts::init(ruby, &module)?;
    chart::init(ruby, &module)?;
    canvas::init(ruby, &module)?;
    calendar::init(ruby, &module)?;
    terminal::init(ruby, &module)?;
    events::init(ruby, &module)?;
    image_data::init(ruby, &module)?;
    Ok(())
}
