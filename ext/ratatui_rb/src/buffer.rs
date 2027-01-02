//! Bindings for ratatui's `Cell` and `Buffer`.
//!
//! `Cell` is an immutable value builder (consistent with Style): `set_*`
//! methods return a fresh cell. `Buffer` is a mutable object backed by a
//! `RefCell`; mutators write in place.
#![allow(clippy::wrong_self_convention)]

use std::cell::RefCell;
use std::mem::{size_of, size_of_val};
use std::ops::Range;

use magnus::{function, method, prelude::*, DataTypeFunctions, Error, IntoValue, RModule, RString, Ruby, TypedData, Value};
use rb_sys::tracking_allocator::ManuallyTracked;
use ratatui::buffer::{Buffer, Cell, CellDiffOption};
use ratatui::crossterm::terminal::MAX_SCREEN_CELLS;
use ratatui::layout::Rect;
use ratatui::style::Color;
use ratatui::text::Span;

use crate::geometry::RRect;
use crate::style::{color_from_value, style_from_value, RStyle};
use crate::terminal::RFrame;

// CompactString stores short symbols inside the cell. Longer ones own a
// separate allocation; count their payload, not the bytes already in the grid.
pub(crate) fn check_cell_width(ruby: &Ruby, cell: &Cell, remaining: u16) -> Result<(), Error> {
    if let CellDiffOption::ForcedWidth(width) = cell.diff_option {
        if width.get() > remaining {
            return Err(Error::new(ruby.exception_arg_error(), "forced cell width exceeds remaining row columns"));
        }
    }
    Ok(())
}

pub(crate) fn symbol_bytes(cell: &Cell) -> usize {
    let len = cell.symbol().len();
    if len > size_of::<String>() { len } else { 0 }
}

pub(crate) fn grid_bytes(buffer: &Buffer) -> usize {
    size_of::<Cell>() * buffer.content.capacity()
}

pub(crate) fn update_charge(charge: &ManuallyTracked<()>, bytes: usize) {
    let before = charge.memsize_delta() as usize;
    if bytes > before {
        charge.increase_memory_usage(bytes - before);
    } else if bytes < before {
        charge.decrease_memory_usage(before - bytes);
    }
}

// Deferred finalizers release the allocation charges through the Ruby GC API.
#[derive(TypedData)]
#[magnus(class = "Ratatui::Cell", size)]
pub struct RCell(pub Cell, Option<ManuallyTracked<()>>);

impl From<Cell> for RCell {
    fn from(cell: Cell) -> Self {
        let bytes = symbol_bytes(&cell);
        Self(cell, (bytes >= 4096).then(|| ManuallyTracked::new(bytes)))
    }
}

impl DataTypeFunctions for RCell {
    fn size(&self) -> usize {
        let heap = self.1.as_ref().map_or_else(
            || symbol_bytes(&self.0),
            |charge| charge.memsize_delta() as usize,
        );
        size_of_val(self) + heap
    }
}

impl RCell {
    fn new(symbol: String) -> Self {
        let mut cell = Cell::default();
        cell.set_symbol(&symbol);
        Self::from(cell)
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
        Self::from(cell)
    }

    fn set_fg(ruby: &Ruby, rb_self: &Self, color: Value) -> Result<Self, Error> {
        let mut cell = rb_self.0.clone();
        cell.set_fg(color_from_value(ruby, color)?);
        Ok(Self::from(cell))
    }

    fn set_bg(ruby: &Ruby, rb_self: &Self, color: Value) -> Result<Self, Error> {
        let mut cell = rb_self.0.clone();
        cell.set_bg(color_from_value(ruby, color)?);
        Ok(Self::from(cell))
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut cell = rb_self.0.clone();
        cell.set_style(style_from_value(ruby, style)?);
        Ok(Self::from(cell))
    }

    fn with_diff_option(ruby: &Ruby, rb_self: &Self, name: String, width: i64) -> Result<Self, Error> {
        let option = match name.as_str() {
            "none" => CellDiffOption::None,
            "skip" => CellDiffOption::Skip,
            "always" => CellDiffOption::AlwaysUpdate,
            "width" => {
                let value = u16::try_from(width).ok().and_then(std::num::NonZeroU16::new)
                    .ok_or_else(|| Error::new(ruby.exception_arg_error(), "forced width must be 1..65535"))?;
                CellDiffOption::ForcedWidth(value)
            }
            _ => return Err(Error::new(ruby.exception_arg_error(), "unknown cell diff option")),
        };
        let mut cell = rb_self.0.clone();
        cell.set_diff_option(option);
        Ok(Self::from(cell))
    }

    fn diff_option(&self) -> String {
        match self.0.diff_option {
            CellDiffOption::None => "none",
            CellDiffOption::Skip => "skip",
            CellDiffOption::AlwaysUpdate => "always",
            CellDiffOption::ForcedWidth(_) => "width",
        }.to_owned()
    }

    fn diff_width(&self) -> u16 {
        match self.0.diff_option {
            CellDiffOption::ForcedWidth(width) => width.get(),
            _ => 0,
        }
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Cell symbol={:?}>", self.0.symbol())
    }
}

#[derive(TypedData)]
#[magnus(class = "Ratatui::Buffer", size)]
pub struct RBuffer(pub RefCell<Buffer>, ManuallyTracked<()>);

impl DataTypeFunctions for RBuffer {
    fn size(&self) -> usize {
        size_of_val(self) + self.1.memsize_delta() as usize
    }
}

impl From<Buffer> for RBuffer {
    fn from(buffer: Buffer) -> Self {
        let symbols = buffer.content.iter().map(symbol_bytes).sum();
        Self::with_symbols(buffer, symbols)
    }
}

pub(crate) fn check_grid(ruby: &Ruby, width: u16, height: u16) -> Result<(), Error> {
    if u32::from(width) * u32::from(height) > MAX_SCREEN_CELLS {
        return Err(Error::new(
            ruby.exception_range_error(),
            format!("grid exceeds {MAX_SCREEN_CELLS} cells"),
        ));
    }
    Ok(())
}

/// Copies the part of `source` at the offset into `area`, clipped to both
/// buffers. A glyph cut by the view or the target becomes a styled blank. The
/// symbol of a cell with a forced width may be an escape sequence, so it is not
/// measured.
/// Returns the symbol bytes removed from and added to `target`.
fn copy_viewport(
    ruby: &Ruby,
    source: &Buffer,
    target: &mut Buffer,
    area: Rect,
    offset: (u16, u16),
) -> Result<(usize, usize), Error> {
    let width = area.width.min(source.area.width.saturating_sub(offset.0));
    let height = area.height.min(source.area.height.saturating_sub(offset.1));
    let view = Rect { width, height, ..area }.intersection(target.area);
    if view.is_empty() {
        return Ok((0, 0));
    }
    let view_right = u32::from(area.x) + u32::from(width);
    let right = view_right.min(u32::from(target.area.right()));
    let source_width = usize::from(source.area.width);
    let first_column = usize::from(offset.0) + usize::from(view.x - area.x);
    let first_row = usize::from(offset.1) + usize::from(view.y - area.y);
    let rows = (0..view.height).map(|row| {
        let from = (first_row + usize::from(row)) * source_width + first_column;
        (&source.content[from..from + usize::from(view.width)], view.y + row)
    });
    let cut = |cell: &Cell, x: u16| {
        let symbol = cell.symbol();
        !matches!(cell.diff_option, CellDiffOption::ForcedWidth(_))
            && symbol.len() > 1
            && u32::from(x) + Span::raw(symbol).width() as u32 > right
    };

    // Reject every invalid width before the first write.
    for (cells, _) in rows.clone() {
        for (cell, x) in cells.iter().zip(view.x..) {
            check_cell_width(ruby, cell, target.area.right() - x)?;
        }
    }

    let (mut removed, mut added) = (0, 0);
    for (cells, y) in rows {
        let start = target.index_of(view.x, y);
        let slots = &mut target.content[start..start + cells.len()];
        for ((cell, slot), x) in cells.iter().zip(slots).zip(view.x..) {
            removed += symbol_bytes(slot);
            if cut(cell, x) {
                let mut blank = Cell::default();
                blank.set_style(cell.style());
                *slot = blank;
            } else {
                slot.clone_from(cell);
            }
            added += symbol_bytes(slot);
        }
    }
    Ok((removed, added))
}

/// Bytes of a cell in the packed form of `foregrounds`: a kind and its value.
const PACKED_COLOR: usize = 4;

/// The named colors in the order of their ANSI numbers.
const ANSI_COLORS: [Color; 16] = [
    Color::Black,
    Color::Red,
    Color::Green,
    Color::Yellow,
    Color::Blue,
    Color::Magenta,
    Color::Cyan,
    Color::Gray,
    Color::DarkGray,
    Color::LightRed,
    Color::LightGreen,
    Color::LightYellow,
    Color::LightBlue,
    Color::LightMagenta,
    Color::LightCyan,
    Color::White,
];

fn pack_color(color: Color) -> [u8; PACKED_COLOR] {
    match color {
        Color::Reset => [0; PACKED_COLOR],
        Color::Rgb(red, green, blue) => [1, red, green, blue],
        Color::Indexed(index) => [3, 0, 0, index],
        named => {
            let number = ANSI_COLORS.iter().position(|&color| color == named);
            [2, 0, 0, number.map_or(0, |number| number as u8)]
        }
    }
}

fn unpack_color(packed: &[u8]) -> Option<Color> {
    match *packed {
        [0, ..] => Some(Color::Reset),
        [1, red, green, blue] => Some(Color::Rgb(red, green, blue)),
        [2, _, _, number] => ANSI_COLORS.get(usize::from(number)).copied(),
        [3, _, _, index] => Some(Color::Indexed(index)),
        _ => None,
    }
}

fn check_inside(ruby: &Ruby, buffer: &Buffer, area: Rect) -> Result<(), Error> {
    let inside = area.x >= buffer.area.x
        && area.y >= buffer.area.y
        && u32::from(area.x) + u32::from(area.width) <= u32::from(buffer.area.right())
        && u32::from(area.y) + u32::from(area.height) <= u32::from(buffer.area.bottom());
    if inside || area.is_empty() {
        return Ok(());
    }
    Err(Error::new(ruby.exception_arg_error(), format!("area {area} is outside the buffer area")))
}

/// Where the cells of each row of a nonempty `area` are in the buffer.
fn row_ranges(buffer: &Buffer, area: Rect) -> impl Iterator<Item = Range<usize>> {
    let stride = usize::from(buffer.area.width);
    let first = if area.is_empty() { 0 } else { buffer.index_of(area.x, area.y) };
    let rows = if area.is_empty() { 0 } else { usize::from(area.height) };
    (0..rows).map(move |row| {
        let start = first + row * stride;
        start..start + usize::from(area.width)
    })
}

pub(crate) fn foregrounds(ruby: &Ruby, buffer: &Buffer, area: Rect) -> Result<Vec<u8>, Error> {
    check_inside(ruby, buffer, area)?;
    let mut packed = Vec::with_capacity(area.area() as usize * PACKED_COLOR);
    for row in row_ranges(buffer, area) {
        packed.extend(buffer.content[row].iter().flat_map(|cell| pack_color(cell.fg)));
    }
    Ok(packed)
}

pub(crate) fn set_foregrounds(
    ruby: &Ruby,
    buffer: &mut Buffer,
    area: Rect,
    packed: &[u8],
) -> Result<(), Error> {
    check_inside(ruby, buffer, area)?;
    let invalid = |message| Error::new(ruby.exception_arg_error(), message);
    if packed.len() != area.area() as usize * PACKED_COLOR {
        return Err(invalid("expected four color bytes per cell"));
    }
    if packed.chunks_exact(PACKED_COLOR).any(|color| unpack_color(color).is_none()) {
        return Err(invalid("unknown packed color"));
    }
    let mut colors = packed.chunks_exact(PACKED_COLOR).filter_map(unpack_color);
    for row in row_ranges(buffer, area) {
        for (cell, color) in buffer.content[row].iter_mut().zip(&mut colors) {
            cell.fg = color;
        }
    }
    Ok(())
}

impl RBuffer {
    fn with_symbols(buffer: Buffer, symbols: usize) -> Self {
        let charge = ManuallyTracked::new(grid_bytes(&buffer) + symbols);
        Self(RefCell::new(buffer), charge)
    }

    fn update_symbols(&self, buffer: &Buffer, removed: usize, added: usize) {
        let bytes = (self.1.memsize_delta() as usize).saturating_sub(removed).max(grid_bytes(buffer));
        update_charge(&self.1, bytes + added);
    }

    fn empty(ruby: &Ruby, area: &RRect) -> Result<Self, Error> {
        check_grid(ruby, area.0.width, area.0.height)?;
        Ok(Self::with_symbols(Buffer::empty(area.0), 0))
    }

    fn filled(ruby: &Ruby, area: &RRect, cell: &RCell) -> Result<Self, Error> {
        const MAX_SYMBOL_BYTES: usize = 64 * 1024 * 1024;
        check_grid(ruby, area.0.width, area.0.height)?;
        if !area.0.is_empty() {
            // Every column receives a copy, including the last one.
            check_cell_width(ruby, &cell.0, 1)?;
        }
        if cell.0.symbol().len().saturating_mul(area.0.area() as usize) > MAX_SYMBOL_BYTES {
            return Err(Error::new(ruby.exception_range_error(), "repeated cell symbols exceed 64 MiB"));
        }
        let symbols = symbol_bytes(&cell.0) * area.0.area() as usize;
        Ok(Self::with_symbols(Buffer::filled(area.0, cell.0.clone()), symbols))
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
        buffer.content().chunks(width).map(Self::row_string).collect()
    }

    pub(crate) fn row_string(row: &[Cell]) -> String {
        let mut line = String::with_capacity(row.len());
        for cell in row {
            line.push_str(cell.symbol());
        }
        line
    }

    fn content(ruby: &Ruby, rb_self: &Self) -> magnus::RArray {
        ruby.ary_from_iter(rb_self.0.borrow().content().iter().cloned().map(RCell::from))
    }

    fn cell(ruby: &Ruby, rb_self: &Self, x: u16, y: u16) -> Value {
        rb_self
            .0
            .borrow()
            .cell((x, y))
            .cloned()
            .map(RCell::from)
            .into_value_with(ruby)
    }

    fn set_string(ruby: &Ruby, rb_self: &Self, x: u16, y: u16, string: String, style: Value) -> Result<(), Error> {
        let style = style_from_value(ruby, style)?;
        let mut buffer = rb_self.0.borrow_mut();
        if buffer.cell((x, y)).is_none() {
            return Err(Error::new(
                ruby.exception_arg_error(),
                format!("position ({x}, {y}) is outside the buffer area"),
            ));
        }
        // A grapheme can occupy at most as many cells as it has UTF-8 bytes.
        // Avoid the extra pass entirely for short writes into inline-only grids.
        if string.len() <= size_of::<String>() && rb_self.1.memsize_delta() as usize == grid_bytes(&buffer) {
            buffer.set_string(x, y, string, style);
        } else {
            let start = buffer.index_of(x, y);
            let len = string.len().min(usize::from(buffer.area.right() - x));
            let range = start..start + len;
            let removed = buffer.content[range.clone()].iter().map(symbol_bytes).sum();
            buffer.set_string(x, y, string, style);
            let added = buffer.content[range].iter().map(symbol_bytes).sum();
            rb_self.update_symbols(&buffer, removed, added);
        }
        Ok(())
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, area: &RRect, style: Value) -> Result<(), Error> {
        let style = style_from_value(ruby, style)?;
        rb_self.0.borrow_mut().set_style(area.0, style);
        Ok(())
    }

    fn foregrounds(ruby: &Ruby, rb_self: &Self, area: &RRect) -> Result<RString, Error> {
        let packed = foregrounds(ruby, &rb_self.0.borrow(), area.0)?;
        Ok(ruby.str_from_slice(&packed))
    }

    fn set_foregrounds(ruby: &Ruby, rb_self: &Self, area: &RRect, packed: RString) -> Result<(), Error> {
        // SAFETY: no Ruby code runs while the bytes are borrowed.
        let packed = unsafe { packed.as_slice() };
        set_foregrounds(ruby, &mut rb_self.0.borrow_mut(), area.0, packed)
    }

    fn copy_viewport_to(
        ruby: &Ruby,
        rb_self: &Self,
        target: Value,
        area: &RRect,
        offset_x: u16,
        offset_y: u16,
    ) -> Result<(), Error> {
        let offset = (offset_x, offset_y);
        if let Ok(target) = <&RBuffer>::try_convert(target) {
            let copy;
            let borrowed;
            let source: &Buffer = if std::ptr::eq(target, rb_self) {
                copy = rb_self.0.borrow().clone();
                &copy
            } else {
                borrowed = rb_self.0.borrow();
                &borrowed
            };
            let mut buffer = target.0.borrow_mut();
            let (removed, added) = copy_viewport(ruby, source, &mut buffer, area.0, offset)?;
            if removed != added {
                target.update_symbols(&buffer, removed, added);
            }
            return Ok(());
        }
        let frame = <&RFrame>::try_convert(target).map_err(|_| {
            Error::new(ruby.exception_type_error(), "expected a Ratatui::Frame or Ratatui::Buffer")
        })?;
        let source = rb_self.0.borrow();
        frame.with_buffer(ruby, |buffer| copy_viewport(ruby, &source, buffer, area.0, offset))?;
        Ok(())
    }

    fn set_cell(ruby: &Ruby, rb_self: &Self, x: u16, y: u16, cell: &RCell) -> Result<(), Error> {
        let mut buffer = rb_self.0.borrow_mut();
        if buffer.cell((x, y)).is_some() {
            check_cell_width(ruby, &cell.0, buffer.area.right() - x)?;
        }
        match buffer.cell_mut((x, y)) {
            Some(slot) => {
                let removed = symbol_bytes(slot);
                *slot = cell.0.clone();
                rb_self.update_symbols(&buffer, removed, symbol_bytes(&cell.0));
                Ok(())
            }
            None => Err(Error::new(
                ruby.exception_arg_error(),
                format!("position ({x}, {y}) is outside the buffer area"),
            )),
        }
    }

    fn resize(ruby: &Ruby, rb_self: &Self, area: &RRect) -> Result<(), Error> {
        check_grid(ruby, area.0.width, area.0.height)?;
        let mut buffer = rb_self.0.borrow_mut();
        // Upstream resize retains cells in flat order, so validate the future
        // row position before mutating either area or content.
        let retained = buffer.content.len().min(usize::from(area.0.width) * usize::from(area.0.height));
        if area.0.width > 0 {
            for (index, cell) in buffer.content.iter().take(retained).enumerate() {
                let remaining = area.0.width - (index % usize::from(area.0.width)) as u16;
                check_cell_width(ruby, cell, remaining)?;
            }
        }
        buffer.resize(area.0);
        let symbols: usize = buffer.content.iter().map(symbol_bytes).sum();
        update_charge(&rb_self.1, grid_bytes(&buffer) + symbols);
        Ok(())
    }

    fn reset(&self) {
        let mut buffer = self.0.borrow_mut();
        buffer.reset();
        update_charge(&self.1, grid_bytes(&buffer));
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
    cell.define_method("with_diff_option", method!(RCell::with_diff_option, 2))?;
    cell.define_method("diff_option", method!(RCell::diff_option, 0))?;
    cell.define_method("diff_width", method!(RCell::diff_width, 0))?;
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
    buffer.define_method("foregrounds", method!(RBuffer::foregrounds, 1))?;
    buffer.define_method("set_foregrounds", method!(RBuffer::set_foregrounds, 2))?;
    buffer.define_method("copy_viewport_to", method!(RBuffer::copy_viewport_to, 4))?;
    buffer.define_method("resize", method!(RBuffer::resize, 1))?;
    buffer.define_method("reset", method!(RBuffer::reset, 0))?;
    buffer.define_method("inspect", method!(RBuffer::inspect, 0))?;

    Ok(())
}
