//! Bindings for ratatui's styling types: `Color`, `Modifier`, and `Style`.
//!
//! Colors use a hybrid surface — named colors are Ruby Symbols (`:light_blue`),
//! while RGB/indexed/packed/HSL values use `Ratatui::Color` constructors. Text
//! modifiers are Ruby Symbols or arrays of Symbols (`[:bold, :italic]`). Both
//! coerce automatically wherever a `Style` setter expects them.
#![allow(clippy::wrong_self_convention)]

use std::str::FromStr;

use magnus::{
    function, method, prelude::*, Error, IntoValue, RArray, RModule, Ruby, Symbol, TryConvert, Value,
};
use ratatui::style::{Color, Modifier, Style};

use crate::geometry::hash_of;

fn arg_err(ruby: &Ruby, message: String) -> Error {
    Error::new(ruby.exception_arg_error(), message)
}

fn named_color(ruby: &Ruby, symbol: Symbol) -> Result<Color, Error> {
    let name = symbol.name()?;
    let color = match name.as_ref() {
        "reset" => Color::Reset,
        "black" => Color::Black,
        "red" => Color::Red,
        "green" => Color::Green,
        "yellow" => Color::Yellow,
        "blue" => Color::Blue,
        "magenta" => Color::Magenta,
        "cyan" => Color::Cyan,
        "gray" => Color::Gray,
        "dark_gray" => Color::DarkGray,
        "light_red" => Color::LightRed,
        "light_green" => Color::LightGreen,
        "light_yellow" => Color::LightYellow,
        "light_blue" => Color::LightBlue,
        "light_magenta" => Color::LightMagenta,
        "light_cyan" => Color::LightCyan,
        "white" => Color::White,
        other => return Err(arg_err(ruby, format!("unknown color {other:?}"))),
    };
    Ok(color)
}

pub(crate) fn color_from_value(ruby: &Ruby, value: Value) -> Result<Color, Error> {
    if let Some(symbol) = Symbol::from_value(value) {
        return named_color(ruby, symbol);
    }
    if magnus::RString::from_value(value).is_none() {
        if let Ok(color) = <&RColor>::try_convert(value) {
            return Ok(color.0);
        }
    }
    if let Ok(string) = String::try_convert(value) {
        return Color::from_str(&string)
            .map_err(|_| arg_err(ruby, format!("invalid color string {string:?}")));
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a Ratatui::Color, a Symbol, or a String",
    ))
}

pub(crate) fn style_from_value(ruby: &Ruby, value: Value) -> Result<Style, Error> {
    <&RStyle>::try_convert(value).map(|style| style.0).map_err(|_| {
        Error::new(ruby.exception_type_error(), "expected a Ratatui::Style")
    })
}

fn modifier_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Modifier, Error> {
    let name = symbol.name()?;
    let modifier = match name.as_ref() {
        "bold" => Modifier::BOLD,
        "dim" => Modifier::DIM,
        "italic" => Modifier::ITALIC,
        "underlined" => Modifier::UNDERLINED,
        "slow_blink" => Modifier::SLOW_BLINK,
        "rapid_blink" => Modifier::RAPID_BLINK,
        "reversed" => Modifier::REVERSED,
        "hidden" => Modifier::HIDDEN,
        "crossed_out" => Modifier::CROSSED_OUT,
        other => return Err(arg_err(ruby, format!("unknown modifier {other:?}"))),
    };
    Ok(modifier)
}

fn modifier_from_value(ruby: &Ruby, value: Value) -> Result<Modifier, Error> {
    if let Some(symbol) = Symbol::from_value(value) {
        return modifier_from_symbol(ruby, symbol);
    }
    if let Ok(array) = RArray::try_convert(value) {
        let mut modifier = Modifier::empty();
        for index in 0..array.len() {
            let symbol: Symbol = array.entry(index as isize)?;
            modifier |= modifier_from_symbol(ruby, symbol)?;
        }
        return Ok(modifier);
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a Symbol or an Array of Symbols for a modifier",
    ))
}

#[magnus::wrap(class = "Ratatui::Color", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RColor(pub Color);

impl RColor {
    fn rgb(r: u8, g: u8, b: u8) -> Self {
        Self(Color::Rgb(r, g, b))
    }

    fn indexed(index: u8) -> Self {
        Self(Color::Indexed(index))
    }

    fn from_u32(value: u32) -> Self {
        Self(Color::from_u32(value))
    }

    fn named(ruby: &Ruby, symbol: Symbol) -> Result<Self, Error> {
        Ok(Self(named_color(ruby, symbol)?))
    }

    fn parse(ruby: &Ruby, string: String) -> Result<Self, Error> {
        Color::from_str(&string)
            .map(Self)
            .map_err(|_| arg_err(ruby, format!("invalid color string {string:?}")))
    }

    fn from_hsl(hue: f64, saturation: f64, lightness: f64) -> Self {
        Self(Color::from_hsl(palette::Hsl::new(
            hue as f32,
            saturation as f32,
            lightness as f32,
        )))
    }

    fn from_hsluv(hue: f64, saturation: f64, lightness: f64) -> Self {
        Self(Color::from_hsluv(palette::Hsluv::new(
            hue as f32,
            saturation as f32,
            lightness as f32,
        )))
    }

    fn eq(&self, other: Value) -> bool {
        <&RColor>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Color {}>", self.0)
    }
}

#[magnus::wrap(class = "Ratatui::Style", free_immediately, size)]
#[derive(Clone, Copy)]
pub struct RStyle(pub Style);

impl RStyle {
    fn new() -> Self {
        Self(Style::new())
    }

    fn reset() -> Self {
        Self(Style::reset())
    }

    // `fg`/`bg`/`underline_color` are accessors: called with no argument they
    // read the current color (or nil); called with one argument they coerce it
    // and return a new Style.
    fn fg(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<Value, Error> {
        match args.len() {
            0 => Ok(rb_self.0.fg.map(RColor).into_value_with(ruby)),
            1 => Ok(Self(rb_self.0.fg(color_from_value(ruby, args[0])?)).into_value_with(ruby)),
            n => Err(arg_err(ruby, format!("wrong number of arguments (given {n}, expected 0..1)"))),
        }
    }

    fn bg(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<Value, Error> {
        match args.len() {
            0 => Ok(rb_self.0.bg.map(RColor).into_value_with(ruby)),
            1 => Ok(Self(rb_self.0.bg(color_from_value(ruby, args[0])?)).into_value_with(ruby)),
            n => Err(arg_err(ruby, format!("wrong number of arguments (given {n}, expected 0..1)"))),
        }
    }

    fn underline_color(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<Value, Error> {
        match args.len() {
            0 => Ok(rb_self.0.underline_color.map(RColor).into_value_with(ruby)),
            1 => Ok(
                Self(rb_self.0.underline_color(color_from_value(ruby, args[0])?))
                    .into_value_with(ruby),
            ),
            n => Err(arg_err(ruby, format!("wrong number of arguments (given {n}, expected 0..1)"))),
        }
    }

    fn add_modifier(ruby: &Ruby, rb_self: &Self, modifiers: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.add_modifier(modifier_from_value(ruby, modifiers)?)))
    }

    fn remove_modifier(ruby: &Ruby, rb_self: &Self, modifiers: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.remove_modifier(modifier_from_value(ruby, modifiers)?)))
    }

    fn has_modifier(ruby: &Ruby, rb_self: &Self, modifiers: Value) -> Result<bool, Error> {
        Ok(rb_self.0.has_modifier(modifier_from_value(ruby, modifiers)?))
    }

    fn patch(&self, other: &RStyle) -> Self {
        Self(self.0.patch(other.0))
    }

    fn eq(&self, other: Value) -> bool {
        <&RStyle>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn inspect(&self) -> String {
        format!(
            "#<Ratatui::Style fg={:?} bg={:?} underline={:?} add={:?} sub={:?}>",
            self.0.fg, self.0.bg, self.0.underline_color, self.0.add_modifier, self.0.sub_modifier
        )
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();

    let color = module.define_class("Color", object)?;
    color.define_singleton_method("rgb", function!(RColor::rgb, 3))?;
    color.define_singleton_method("indexed", function!(RColor::indexed, 1))?;
    color.define_singleton_method("from_u32", function!(RColor::from_u32, 1))?;
    color.define_singleton_method("named", function!(RColor::named, 1))?;
    color.define_singleton_method("parse", function!(RColor::parse, 1))?;
    color.define_singleton_method("from_hsl", function!(RColor::from_hsl, 3))?;
    color.define_singleton_method("from_hsluv", function!(RColor::from_hsluv, 3))?;
    color.define_method("==", method!(RColor::eq, 1))?;
    color.define_method("eql?", method!(RColor::eq, 1))?;
    color.define_method("hash", method!(RColor::hash, 0))?;
    color.define_method("to_s", method!(RColor::to_s, 0))?;
    color.define_method("inspect", method!(RColor::inspect, 0))?;

    let style = module.define_class("Style", object)?;
    style.define_singleton_method("new", function!(RStyle::new, 0))?;
    style.define_singleton_method("reset", function!(RStyle::reset, 0))?;
    style.define_method("fg", method!(RStyle::fg, -1))?;
    style.define_method("bg", method!(RStyle::bg, -1))?;
    style.define_method("underline_color", method!(RStyle::underline_color, -1))?;
    style.define_method("add_modifier", method!(RStyle::add_modifier, 1))?;
    style.define_method("remove_modifier", method!(RStyle::remove_modifier, 1))?;
    style.define_method("has_modifier?", method!(RStyle::has_modifier, 1))?;
    style.define_method("patch", method!(RStyle::patch, 1))?;
    style.define_method("==", method!(RStyle::eq, 1))?;
    style.define_method("eql?", method!(RStyle::eq, 1))?;
    style.define_method("hash", method!(RStyle::hash, 0))?;
    style.define_method("inspect", method!(RStyle::inspect, 0))?;

    Ok(())
}
