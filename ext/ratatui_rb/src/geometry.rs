//! Bindings for ratatui's core geometry value types: `Position`, `Size`,
//! `Margin`, and `Rect`. These are immutable value objects on the Ruby side —
//! every operation returns a fresh object rather than mutating in place.
//!
//! `to_s`/`inspect` take `&self` because magnus' `method!` macro binds instance
//! methods through a borrow of the Ruby-owned object; the Copy-self convention
//! clippy suggests does not apply here.
#![allow(clippy::wrong_self_convention)]

use std::collections::hash_map::DefaultHasher;
use std::hash::{Hash, Hasher};

use magnus::{function, method, prelude::*, Error, RModule, Ruby, TryConvert, Value};
use ratatui::layout::{Margin, Position, Rect, Size};

pub(crate) fn hash_of<T: Hash>(value: &T) -> i64 {
    let mut hasher = DefaultHasher::new();
    value.hash(&mut hasher);
    hasher.finish() as i64
}

#[magnus::wrap(class = "Ratatui::Position", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RPosition(pub Position);

impl RPosition {
    fn new(x: u16, y: u16) -> Self {
        Self(Position::new(x, y))
    }

    fn x(&self) -> u16 {
        self.0.x
    }

    fn y(&self) -> u16 {
        self.0.y
    }

    fn eq(&self, other: Value) -> bool {
        <&RPosition>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Position {}>", self.0)
    }
}

#[magnus::wrap(class = "Ratatui::Size", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RSize(pub Size);

impl RSize {
    fn new(width: u16, height: u16) -> Self {
        Self(Size::new(width, height))
    }

    fn width(&self) -> u16 {
        self.0.width
    }

    fn height(&self) -> u16 {
        self.0.height
    }

    fn area(&self) -> u32 {
        self.0.area()
    }

    fn eq(&self, other: Value) -> bool {
        <&RSize>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Size {}>", self.0)
    }
}

#[magnus::wrap(class = "Ratatui::Margin", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RMargin(pub Margin);

impl RMargin {
    fn new(horizontal: u16, vertical: u16) -> Self {
        Self(Margin::new(horizontal, vertical))
    }

    fn horizontal(&self) -> u16 {
        self.0.horizontal
    }

    fn vertical(&self) -> u16 {
        self.0.vertical
    }

    fn eq(&self, other: Value) -> bool {
        <&RMargin>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Margin {}>", self.0)
    }
}

#[magnus::wrap(class = "Ratatui::Rect", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RRect(pub Rect);

impl RRect {
    fn new(x: u16, y: u16, width: u16, height: u16) -> Self {
        Self(Rect::new(x, y, width, height))
    }

    fn zero() -> Self {
        Self(Rect::new(0, 0, 0, 0))
    }

    fn x(&self) -> u16 {
        self.0.x
    }

    fn y(&self) -> u16 {
        self.0.y
    }

    fn width(&self) -> u16 {
        self.0.width
    }

    fn height(&self) -> u16 {
        self.0.height
    }

    fn left(&self) -> u16 {
        self.0.left()
    }

    fn right(&self) -> u16 {
        self.0.right()
    }

    fn top(&self) -> u16 {
        self.0.top()
    }

    fn bottom(&self) -> u16 {
        self.0.bottom()
    }

    fn area(&self) -> u32 {
        self.0.area()
    }

    fn is_empty(&self) -> bool {
        self.0.is_empty()
    }

    fn inner(&self, margin: &RMargin) -> Self {
        Self(self.0.inner(margin.0))
    }

    fn outer(&self, margin: &RMargin) -> Self {
        Self(self.0.outer(margin.0))
    }

    fn resize(&self, size: &RSize) -> Self {
        Self(self.0.resize(size.0))
    }

    fn union(&self, other: &RRect) -> Self {
        Self(self.0.union(other.0))
    }

    fn intersection(&self, other: &RRect) -> Self {
        Self(self.0.intersection(other.0))
    }

    fn intersects(&self, other: &RRect) -> bool {
        self.0.intersects(other.0)
    }

    fn contains(&self, position: &RPosition) -> bool {
        self.0.contains(position.0)
    }

    fn clamp(&self, other: &RRect) -> Self {
        Self(self.0.clamp(other.0))
    }

    fn offset(&self, dx: i32, dy: i32) -> Self {
        Self(self.0.offset(ratatui::layout::Offset { x: dx, y: dy }))
    }

    fn as_size(&self) -> RSize {
        RSize(self.0.as_size())
    }

    fn as_position(&self) -> RPosition {
        RPosition(self.0.as_position())
    }

    fn eq(&self, other: Value) -> bool {
        <&RRect>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Rect {}>", self.0)
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();

    let position = module.define_class("Position", object)?;
    position.define_singleton_method("new", function!(RPosition::new, 2))?;
    position.define_method("x", method!(RPosition::x, 0))?;
    position.define_method("y", method!(RPosition::y, 0))?;
    position.define_method("==", method!(RPosition::eq, 1))?;
    position.define_method("eql?", method!(RPosition::eq, 1))?;
    position.define_method("hash", method!(RPosition::hash, 0))?;
    position.define_method("to_s", method!(RPosition::to_s, 0))?;
    position.define_method("inspect", method!(RPosition::inspect, 0))?;

    let size = module.define_class("Size", object)?;
    size.define_singleton_method("new", function!(RSize::new, 2))?;
    size.define_method("width", method!(RSize::width, 0))?;
    size.define_method("height", method!(RSize::height, 0))?;
    size.define_method("area", method!(RSize::area, 0))?;
    size.define_method("==", method!(RSize::eq, 1))?;
    size.define_method("eql?", method!(RSize::eq, 1))?;
    size.define_method("hash", method!(RSize::hash, 0))?;
    size.define_method("to_s", method!(RSize::to_s, 0))?;
    size.define_method("inspect", method!(RSize::inspect, 0))?;

    let margin = module.define_class("Margin", object)?;
    margin.define_singleton_method("new", function!(RMargin::new, 2))?;
    margin.define_method("horizontal", method!(RMargin::horizontal, 0))?;
    margin.define_method("vertical", method!(RMargin::vertical, 0))?;
    margin.define_method("==", method!(RMargin::eq, 1))?;
    margin.define_method("eql?", method!(RMargin::eq, 1))?;
    margin.define_method("hash", method!(RMargin::hash, 0))?;
    margin.define_method("to_s", method!(RMargin::to_s, 0))?;
    margin.define_method("inspect", method!(RMargin::inspect, 0))?;

    let rect = module.define_class("Rect", object)?;
    rect.define_singleton_method("new", function!(RRect::new, 4))?;
    rect.define_singleton_method("zero", function!(RRect::zero, 0))?;
    rect.define_method("x", method!(RRect::x, 0))?;
    rect.define_method("y", method!(RRect::y, 0))?;
    rect.define_method("width", method!(RRect::width, 0))?;
    rect.define_method("height", method!(RRect::height, 0))?;
    rect.define_method("left", method!(RRect::left, 0))?;
    rect.define_method("right", method!(RRect::right, 0))?;
    rect.define_method("top", method!(RRect::top, 0))?;
    rect.define_method("bottom", method!(RRect::bottom, 0))?;
    rect.define_method("area", method!(RRect::area, 0))?;
    rect.define_method("empty?", method!(RRect::is_empty, 0))?;
    rect.define_method("inner", method!(RRect::inner, 1))?;
    rect.define_method("outer", method!(RRect::outer, 1))?;
    rect.define_method("resize", method!(RRect::resize, 1))?;
    rect.define_method("union", method!(RRect::union, 1))?;
    rect.define_method("intersection", method!(RRect::intersection, 1))?;
    rect.define_method("intersects?", method!(RRect::intersects, 1))?;
    rect.define_method("contains?", method!(RRect::contains, 1))?;
    rect.define_method("clamp", method!(RRect::clamp, 1))?;
    rect.define_method("offset", method!(RRect::offset, 2))?;
    rect.define_method("as_size", method!(RRect::as_size, 0))?;
    rect.define_method("as_position", method!(RRect::as_position, 0))?;
    rect.define_method("==", method!(RRect::eq, 1))?;
    rect.define_method("eql?", method!(RRect::eq, 1))?;
    rect.define_method("hash", method!(RRect::hash, 0))?;
    rect.define_method("to_s", method!(RRect::to_s, 0))?;
    rect.define_method("inspect", method!(RRect::inspect, 0))?;

    Ok(())
}
