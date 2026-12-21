//! Bindings for ratatui's layout engine: the data-carrying `Constraint` value
//! object and the `Layout` builder. The simple enums `Direction` and `Flex` are
//! mapped to Ruby Symbols (e.g. `:vertical`, `:space_between`) rather than
//! wrapper classes.
#![allow(clippy::wrong_self_convention)]

use magnus::{function, method, prelude::*, Error, RArray, RModule, Ruby, Symbol, TryConvert, Value};
use ratatui::layout::{Constraint, Direction, Flex, Layout};

use crate::geometry::{hash_of, RRect};

fn direction_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Direction, Error> {
    let name = symbol.name()?;
    match name.as_ref() {
        "horizontal" => Ok(Direction::Horizontal),
        "vertical" => Ok(Direction::Vertical),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown direction {other:?}, expected :horizontal or :vertical"),
        )),
    }
}

pub(crate) fn flex_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Flex, Error> {
    let name = symbol.name()?;
    match name.as_ref() {
        "legacy" => Ok(Flex::Legacy),
        "start" => Ok(Flex::Start),
        "end" => Ok(Flex::End),
        "center" => Ok(Flex::Center),
        "space_between" => Ok(Flex::SpaceBetween),
        "space_evenly" => Ok(Flex::SpaceEvenly),
        "space_around" => Ok(Flex::SpaceAround),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!(
                "unknown flex {other:?}, expected one of :legacy, :start, :end, :center, \
                 :space_between, :space_evenly, :space_around"
            ),
        )),
    }
}

pub(crate) fn constraints_vec(array: RArray) -> Result<Vec<Constraint>, Error> {
    let len = array.len();
    let mut out = Vec::with_capacity(len);
    for index in 0..len {
        let value: Value = array.entry(index as isize)?;
        if magnus::Integer::from_value(value).is_some() {
            out.push(Constraint::Length(u16::try_convert(value)?));
        } else {
            out.push(<&RConstraint>::try_convert(value)?.0);
        }
    }
    Ok(out)
}

#[magnus::wrap(class = "Ratatui::Constraint", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RConstraint(pub Constraint);

impl RConstraint {
    fn length(value: u16) -> Self {
        Self(Constraint::Length(value))
    }

    fn min(value: u16) -> Self {
        Self(Constraint::Min(value))
    }

    fn max(value: u16) -> Self {
        Self(Constraint::Max(value))
    }

    fn percentage(value: u16) -> Self {
        Self(Constraint::Percentage(value))
    }

    fn ratio(numerator: u32, denominator: u32) -> Self {
        Self(Constraint::Ratio(numerator, denominator))
    }

    fn fill(value: u16) -> Self {
        Self(Constraint::Fill(value))
    }

    fn eq(&self, other: Value) -> bool {
        <&RConstraint>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Constraint {}>", self.0)
    }
}

#[magnus::wrap(class = "Ratatui::Layout", free_immediately, size)]
#[derive(Clone)]
pub struct RLayout(pub Layout);

impl RLayout {
    fn new(ruby: &Ruby, direction: Symbol, constraints: RArray) -> Result<Self, Error> {
        let direction = direction_from_symbol(ruby, direction)?;
        Ok(Self(Layout::new(direction, constraints_vec(constraints)?)))
    }

    fn vertical(constraints: RArray) -> Result<Self, Error> {
        Ok(Self(Layout::vertical(constraints_vec(constraints)?)))
    }

    fn horizontal(constraints: RArray) -> Result<Self, Error> {
        Ok(Self(Layout::horizontal(constraints_vec(constraints)?)))
    }

    fn direction(ruby: &Ruby, rb_self: &Self, symbol: Symbol) -> Result<Self, Error> {
        let direction = direction_from_symbol(ruby, symbol)?;
        Ok(Self(rb_self.0.clone().direction(direction)))
    }

    fn constraints(rb_self: &Self, constraints: RArray) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().constraints(constraints_vec(constraints)?)))
    }

    fn margin(&self, margin: u16) -> Self {
        Self(self.0.clone().margin(margin))
    }

    fn horizontal_margin(&self, margin: u16) -> Self {
        Self(self.0.clone().horizontal_margin(margin))
    }

    fn vertical_margin(&self, margin: u16) -> Self {
        Self(self.0.clone().vertical_margin(margin))
    }

    fn flex(ruby: &Ruby, rb_self: &Self, symbol: Symbol) -> Result<Self, Error> {
        let flex = flex_from_symbol(ruby, symbol)?;
        Ok(Self(rb_self.0.clone().flex(flex)))
    }

    fn spacing(&self, spacing: i32) -> Self {
        Self(self.0.clone().spacing(spacing))
    }

    fn split(ruby: &Ruby, rb_self: &Self, area: &RRect) -> RArray {
        ruby.ary_from_iter(rb_self.0.split(area.0).iter().copied().map(RRect))
    }

    fn eq(&self, other: Value) -> bool {
        <&RLayout>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Layout {:?}>", self.0)
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();

    let constraint = module.define_class("Constraint", object)?;
    constraint.define_singleton_method("length", function!(RConstraint::length, 1))?;
    constraint.define_singleton_method("min", function!(RConstraint::min, 1))?;
    constraint.define_singleton_method("max", function!(RConstraint::max, 1))?;
    constraint.define_singleton_method("percentage", function!(RConstraint::percentage, 1))?;
    constraint.define_singleton_method("ratio", function!(RConstraint::ratio, 2))?;
    constraint.define_singleton_method("fill", function!(RConstraint::fill, 1))?;
    constraint.define_method("==", method!(RConstraint::eq, 1))?;
    constraint.define_method("eql?", method!(RConstraint::eq, 1))?;
    constraint.define_method("hash", method!(RConstraint::hash, 0))?;
    constraint.define_method("to_s", method!(RConstraint::to_s, 0))?;
    constraint.define_method("inspect", method!(RConstraint::inspect, 0))?;

    let layout = module.define_class("Layout", object)?;
    layout.define_singleton_method("new", function!(RLayout::new, 2))?;
    layout.define_singleton_method("vertical", function!(RLayout::vertical, 1))?;
    layout.define_singleton_method("horizontal", function!(RLayout::horizontal, 1))?;
    layout.define_method("direction", method!(RLayout::direction, 1))?;
    layout.define_method("constraints", method!(RLayout::constraints, 1))?;
    layout.define_method("margin", method!(RLayout::margin, 1))?;
    layout.define_method("horizontal_margin", method!(RLayout::horizontal_margin, 1))?;
    layout.define_method("vertical_margin", method!(RLayout::vertical_margin, 1))?;
    layout.define_method("flex", method!(RLayout::flex, 1))?;
    layout.define_method("spacing", method!(RLayout::spacing, 1))?;
    layout.define_method("split", method!(RLayout::split, 1))?;
    layout.define_method("==", method!(RLayout::eq, 1))?;
    layout.define_method("eql?", method!(RLayout::eq, 1))?;
    layout.define_method("hash", method!(RLayout::hash, 0))?;
    layout.define_method("inspect", method!(RLayout::inspect, 0))?;

    Ok(())
}
