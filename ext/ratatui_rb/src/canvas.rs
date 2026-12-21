//! Bindings for `Canvas` and its shapes (Line, Rectangle, Circle, Points).
//!
//! ratatui's Canvas paints through a `Fn(&mut Context)` closure and `Points`
//! borrows its coordinates. Rather than expose a closure across the FFI
//! boundary, the Ruby API is declarative: build `Shape` value objects, hand a
//! list to the Canvas, and the paint closure (owned data, assembled at render
//! time) is constructed internally.
#![allow(clippy::wrong_self_convention)]

use std::sync::Arc;

use magnus::{function, method, prelude::*, Error, RArray, RModule, Ruby, Symbol, Value};
use ratatui::style::Color;
use ratatui::symbols::Marker;
use ratatui::widgets::canvas::{
    Canvas, Circle, Context, Line as CanvasLine, Map, MapResolution, Points, Rectangle,
};
use ratatui::widgets::{Block, Widget};

use crate::buffer::RBuffer;
use crate::chart::marker_from_symbol;
use crate::geometry::RRect;
use crate::style::color_from_value;
use crate::widgets::RBlock;

#[derive(Clone)]
enum ShapeKind {
    Line { x1: f64, y1: f64, x2: f64, y2: f64, color: Color },
    Rectangle { x: f64, y: f64, width: f64, height: f64, color: Color },
    Circle { x: f64, y: f64, radius: f64, color: Color },
    Points { coords: Arc<Vec<(f64, f64)>>, color: Color },
    Map { resolution: MapResolution, color: Color },
}

impl ShapeKind {
    fn draw(&self, ctx: &mut Context) {
        match self {
            ShapeKind::Line { x1, y1, x2, y2, color } => ctx.draw(&CanvasLine {
                x1: *x1,
                y1: *y1,
                x2: *x2,
                y2: *y2,
                color: *color,
            }),
            ShapeKind::Rectangle { x, y, width, height, color } => ctx.draw(&Rectangle {
                x: *x,
                y: *y,
                width: *width,
                height: *height,
                color: *color,
            }),
            ShapeKind::Circle { x, y, radius, color } => ctx.draw(&Circle {
                x: *x,
                y: *y,
                radius: *radius,
                color: *color,
            }),
            ShapeKind::Points { coords, color } => ctx.draw(&Points {
                coords,
                color: *color,
            }),
            ShapeKind::Map { resolution, color } => ctx.draw(&Map {
                resolution: *resolution,
                color: *color,
            }),
        }
    }
}

fn map_resolution_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<MapResolution, Error> {
    match symbol.name()?.as_ref() {
        "low" => Ok(MapResolution::Low),
        "high" => Ok(MapResolution::High),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown map resolution {other:?}, expected :low or :high"),
        )),
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Shape", free_immediately, size)]
#[derive(Clone)]
pub struct RShape(ShapeKind);

impl RShape {
    fn line(ruby: &Ruby, x1: f64, y1: f64, x2: f64, y2: f64, color: Value) -> Result<Self, Error> {
        Ok(Self(ShapeKind::Line {
            x1,
            y1,
            x2,
            y2,
            color: color_from_value(ruby, color)?,
        }))
    }

    fn rectangle(ruby: &Ruby, x: f64, y: f64, width: f64, height: f64, color: Value) -> Result<Self, Error> {
        Ok(Self(ShapeKind::Rectangle {
            x,
            y,
            width,
            height,
            color: color_from_value(ruby, color)?,
        }))
    }

    fn circle(ruby: &Ruby, x: f64, y: f64, radius: f64, color: Value) -> Result<Self, Error> {
        Ok(Self(ShapeKind::Circle {
            x,
            y,
            radius,
            color: color_from_value(ruby, color)?,
        }))
    }

    fn points(ruby: &Ruby, coords: RArray, color: Value) -> Result<Self, Error> {
        let mut out = Vec::with_capacity(coords.len());
        for index in 0..coords.len() {
            let pair: RArray = coords.entry(index as isize)?;
            out.push((pair.entry::<f64>(0)?, pair.entry::<f64>(1)?));
        }
        Ok(Self(ShapeKind::Points {
            coords: Arc::new(out),
            color: color_from_value(ruby, color)?,
        }))
    }

    fn map(ruby: &Ruby, resolution: Symbol, color: Value) -> Result<Self, Error> {
        Ok(Self(ShapeKind::Map {
            resolution: map_resolution_from_symbol(ruby, resolution)?,
            color: color_from_value(ruby, color)?,
        }))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Shape>".to_string()
    }
}

#[derive(Clone, Default)]
struct CanvasData {
    shapes: Arc<Vec<ShapeKind>>,
    x_bounds: Option<[f64; 2]>,
    y_bounds: Option<[f64; 2]>,
    marker: Option<Marker>,
    background_color: Option<Color>,
    block: Option<Block<'static>>,
}

#[magnus::wrap(class = "Ratatui::Widgets::Canvas", free_immediately, size)]
#[derive(Clone)]
pub struct RCanvas(CanvasData);

unsafe impl Send for RCanvas {}

impl RCanvas {
    fn new() -> Self {
        Self(CanvasData::default())
    }

    fn x_bounds(&self, min: f64, max: f64) -> Self {
        let mut data = self.0.clone();
        data.x_bounds = Some([min, max]);
        Self(data)
    }

    fn y_bounds(&self, min: f64, max: f64) -> Self {
        let mut data = self.0.clone();
        data.y_bounds = Some([min, max]);
        Self(data)
    }

    fn marker(ruby: &Ruby, rb_self: &Self, marker: Symbol) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.marker = Some(marker_from_symbol(ruby, marker)?);
        Ok(Self(data))
    }

    fn background_color(ruby: &Ruby, rb_self: &Self, color: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.background_color = Some(color_from_value(ruby, color)?);
        Ok(Self(data))
    }

    fn block(&self, block: &RBlock) -> Self {
        let mut data = self.0.clone();
        data.block = Some(block.0.clone());
        Self(data)
    }

    fn shapes(&self, shapes: RArray) -> Result<Self, Error> {
        let mut data = self.0.clone();
        let mut out = Vec::with_capacity(shapes.len());
        for index in 0..shapes.len() {
            let shape: &RShape = shapes.entry(index as isize)?;
            out.push(shape.0.clone());
        }
        data.shapes = Arc::new(out);
        Ok(Self(data))
    }

    fn build_and_render(&self, area: ratatui::layout::Rect, buffer: &mut ratatui::buffer::Buffer) {
        let shapes = &self.0.shapes;
        let mut canvas = Canvas::default().paint(|ctx| {
            for shape in shapes.iter() {
                shape.draw(ctx);
            }
        });
        if let Some(bounds) = self.0.x_bounds {
            canvas = canvas.x_bounds(bounds);
        }
        if let Some(bounds) = self.0.y_bounds {
            canvas = canvas.y_bounds(bounds);
        }
        if let Some(marker) = self.0.marker {
            canvas = canvas.marker(marker);
        }
        if let Some(color) = self.0.background_color {
            canvas = canvas.background_color(color);
        }
        if let Some(block) = &self.0.block {
            canvas = canvas.block(block.clone());
        }
        canvas.render(area, buffer);
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.build_and_render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Canvas>".to_string()
    }
}

/// Render an RCanvas into a frame's buffer (the frame's buffer is private, so
/// we bridge through a Widget adapter).
pub(crate) fn render_canvas(canvas: &RCanvas, area: ratatui::layout::Rect, frame: &mut ratatui::Frame) {
    frame.render_widget(CanvasAdapter { canvas }, area);
}

struct CanvasAdapter<'a> {
    canvas: &'a RCanvas,
}

impl Widget for CanvasAdapter<'_> {
    fn render(self, area: ratatui::layout::Rect, buffer: &mut ratatui::buffer::Buffer) {
        self.canvas.build_and_render(area, buffer);
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();
    let widgets = module.define_module("Widgets")?;

    let shape = widgets.define_class("Shape", object)?;
    shape.define_singleton_method("line", function!(RShape::line, 5))?;
    shape.define_singleton_method("rectangle", function!(RShape::rectangle, 5))?;
    shape.define_singleton_method("circle", function!(RShape::circle, 4))?;
    shape.define_singleton_method("points", function!(RShape::points, 2))?;
    shape.define_singleton_method("map", function!(RShape::map, 2))?;
    shape.define_method("inspect", method!(RShape::inspect, 0))?;

    let canvas = widgets.define_class("Canvas", object)?;
    canvas.define_singleton_method("new", function!(RCanvas::new, 0))?;
    canvas.define_method("x_bounds", method!(RCanvas::x_bounds, 2))?;
    canvas.define_method("y_bounds", method!(RCanvas::y_bounds, 2))?;
    canvas.define_method("marker", method!(RCanvas::marker, 1))?;
    canvas.define_method("background_color", method!(RCanvas::background_color, 1))?;
    canvas.define_method("block", method!(RCanvas::block, 1))?;
    canvas.define_method("shapes", method!(RCanvas::shapes, 1))?;
    canvas.define_method("render", method!(RCanvas::render, 2))?;
    canvas.define_method("inspect", method!(RCanvas::inspect, 0))?;

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn canvas_variants_share_points_and_shapes() {
        let coords = vec![(1.0, 2.0)];
        let ptr = coords.as_ptr();
        let shape = ShapeKind::Points { coords: coords.into(), color: Color::White };
        let canvas = RCanvas(CanvasData {
            shapes: vec![shape.clone()].into(),
            ..Default::default()
        });
        let view = canvas.x_bounds(1.0, 5.0);
        assert_eq!(canvas.0.shapes.as_ptr(), view.0.shapes.as_ptr());
        let ShapeKind::Points { coords, .. } = &view.0.shapes[0] else { panic!("expected points") };
        assert_eq!(ptr, coords.as_ptr());
    }
}
