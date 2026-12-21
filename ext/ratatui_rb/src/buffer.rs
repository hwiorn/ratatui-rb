//! Bindings for ratatui's `Cell` and `Buffer`.
//!
//! `Cell` is an immutable value builder (consistent with Style): `set_*`
//! methods return a fresh cell. `Buffer` is a mutable object backed by a
//! `RefCell`; mutators write in place.
#![allow(clippy::wrong_self_convention)]

use std::cell::RefCell;

use magnus::{function, method, prelude::*, Error, IntoValue, RModule, Ruby, Value};
use ratatui::buffer::{Buffer, Cell};

use crate::geometry::RRect;
use crate::style::{color_from_value, style_from_value, RStyle};

#[magnus::wrap(class = "Ratatui::Cell", free_immediately, size)]
#[derive(Clone)]
pub struct RCell(pub Cell);

impl RCell {
    fn new(symbol: String) -> Self {
        let mut cell = Cell::default();
        cell.set_symbol(&symbol);
        Self(cell)
    }

    fn symbol(&self) -> String {
        self.0.symbol().to_string()
    }

    fn style(&self) -> RStyle {
        RStyle(self.0.style())
    }

    fn set_symbol(&self, symbol: String) -> Self {
        let mut cell = self.0.clone();
        cell.set_symbol(&symbol);
        Self(cell)
    }

    fn set_fg(ruby: &Ruby, rb_self: &Self, color: Value) -> Result<Self, Error> {
        let mut cell = rb_self.0.clone();
        cell.set_fg(color_from_value(ruby, color)?);
        Ok(Self(cell))
    }

    fn set_bg(ruby: &Ruby, rb_self: &Self, color: Value) -> Result<Self, Error> {
        let mut cell = rb_self.0.clone();
        cell.set_bg(color_from_value(ruby, color)?);
        Ok(Self(cell))
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut cell = rb_self.0.clone();
        cell.set_style(style_from_value(ruby, style)?);
        Ok(Self(cell))
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Cell symbol={:?}>", self.0.symbol())
    }
}

#[magnus::wrap(class = "Ratatui::Buffer", free_immediately, size)]
pub struct RBuffer(pub RefCell<Buffer>);

impl RBuffer {
    fn empty(area: &RRect) -> Self {
        Self(RefCell::new(Buffer::empty(area.0)))
    }

    fn filled(area: &RRect, cell: &RCell) -> Self {
        Self(RefCell::new(Buffer::filled(area.0, cell.0.clone())))
    }

    fn area(&self) -> RRect {
        RRect(self.0.borrow().area)
    }

    fn lines(&self) -> Vec<String> {
        Self::snapshot_lines(&self.0.borrow())
    }

    pub(crate) fn snapshot_lines(buffer: &Buffer) -> Vec<String> {
        let width = usize::from(buffer.area.width);
        if width == 0 {
            return vec![String::new(); usize::from(buffer.area.height)];
        }
        buffer.content().chunks(width)
            .map(|row| {
                let mut line = String::with_capacity(width);
                for cell in row {
                    line.push_str(cell.symbol());
                }
                line
            })
            .collect()
    }

    fn content(ruby: &Ruby, rb_self: &Self) -> Result<magnus::RArray, Error> {
        let result = ruby.ary_new();
        for cell in rb_self.0.borrow().content() {
            result.push(RCell(cell.clone()))?;
        }
        Ok(result)
    }

    fn cell(ruby: &Ruby, rb_self: &Self, x: u16, y: u16) -> Value {
        rb_self
            .0
            .borrow()
            .cell((x, y))
            .cloned()
            .map(RCell)
            .into_value_with(ruby)
    }

    fn set_string(ruby: &Ruby, rb_self: &Self, x: u16, y: u16, string: String, style: Value) -> Result<(), Error> {
        let style = style_from_value(ruby, style)?;
        rb_self.0.borrow_mut().set_string(x, y, string, style);
        Ok(())
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, area: &RRect, style: Value) -> Result<(), Error> {
        let style = style_from_value(ruby, style)?;
        rb_self.0.borrow_mut().set_style(area.0, style);
        Ok(())
    }

    fn set_cell(ruby: &Ruby, rb_self: &Self, x: u16, y: u16, cell: &RCell) -> Result<(), Error> {
        let mut buffer = rb_self.0.borrow_mut();
        match buffer.cell_mut((x, y)) {
            Some(slot) => {
                *slot = cell.0.clone();
                Ok(())
            }
            None => Err(Error::new(
                ruby.exception_arg_error(),
                format!("position ({x}, {y}) is outside the buffer area"),
            )),
        }
    }

    fn resize(&self, area: &RRect) {
        self.0.borrow_mut().resize(area.0);
    }

    fn reset(&self) {
        self.0.borrow_mut().reset();
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Buffer area={}>", self.0.borrow().area)
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();

    let cell = module.define_class("Cell", object)?;
    cell.define_singleton_method("new", function!(RCell::new, 1))?;
    cell.define_method("symbol", method!(RCell::symbol, 0))?;
    cell.define_method("style", method!(RCell::style, 0))?;
    cell.define_method("set_symbol", method!(RCell::set_symbol, 1))?;
    cell.define_method("set_fg", method!(RCell::set_fg, 1))?;
    cell.define_method("set_bg", method!(RCell::set_bg, 1))?;
    cell.define_method("set_style", method!(RCell::set_style, 1))?;
    cell.define_method("inspect", method!(RCell::inspect, 0))?;

    let buffer = module.define_class("Buffer", object)?;
    buffer.define_singleton_method("empty", function!(RBuffer::empty, 1))?;
    buffer.define_singleton_method("filled", function!(RBuffer::filled, 2))?;
    buffer.define_method("area", method!(RBuffer::area, 0))?;
    buffer.define_method("lines", method!(RBuffer::lines, 0))?;
    buffer.define_method("content", method!(RBuffer::content, 0))?;
    buffer.define_method("cell", method!(RBuffer::cell, 2))?;
    buffer.define_method("set_string", method!(RBuffer::set_string, 4))?;
    buffer.define_method("set_style", method!(RBuffer::set_style, 2))?;
    buffer.define_method("set_cell", method!(RBuffer::set_cell, 3))?;
    buffer.define_method("resize", method!(RBuffer::resize, 1))?;
    buffer.define_method("reset", method!(RBuffer::reset, 0))?;
    buffer.define_method("inspect", method!(RBuffer::inspect, 0))?;

    Ok(())
}
