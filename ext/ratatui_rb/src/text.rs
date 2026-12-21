//! Bindings for ratatui's text model: `Span`, `Line`, and `Text`. All three
//! are immutable value builders holding owned (`'static`) content. The
//! `Alignment` enum is mapped to Ruby Symbols (`:left` | `:center` | `:right`).
#![allow(clippy::wrong_self_convention)]

use magnus::{function, method, prelude::*, Error, IntoValue, RArray, RModule, Ruby, Symbol, Value};
use ratatui::layout::Alignment;
use ratatui::text::{Line, Span, Text};

use crate::geometry::hash_of;
use crate::style::{style_from_value, RStyle};

pub(crate) fn alignment_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Alignment, Error> {
    let name = symbol.name()?;
    match name.as_ref() {
        "left" => Ok(Alignment::Left),
        "center" => Ok(Alignment::Center),
        "right" => Ok(Alignment::Right),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown alignment {other:?}, expected :left, :center, or :right"),
        )),
    }
}

pub(crate) fn alignment_name(alignment: Alignment) -> &'static str {
    match alignment {
        Alignment::Left => "left",
        Alignment::Center => "center",
        Alignment::Right => "right",
    }
}

fn optional_alignment(ruby: &Ruby, alignment: Option<Alignment>) -> Value {
    match alignment {
        Some(value) => ruby.to_symbol(alignment_name(value)).into_value_with(ruby),
        None => ().into_value_with(ruby),
    }
}

// Avoid constructing a Ruby TypeError for each unrelated candidate.
pub(crate) fn typed<'a, T: magnus::TypedData>(
    ruby: &Ruby,
    value: &'a Value,
) -> Result<Option<&'a T>, Error> {
    if value.is_kind_of(T::class(ruby)) {
        <&T>::try_convert(*value).map(Some)
    } else {
        Ok(None)
    }
}

/// Coerce a Ruby value into an owned `Text`: accepts Text/Line/Span/String.
pub(crate) fn text_from_value(ruby: &Ruby, value: Value) -> Result<Text<'static>, Error> {
    if let Some(text) = typed::<RText>(ruby, &value)? {
        return Ok(text.0.clone());
    }
    if let Some(line) = typed::<RLine>(ruby, &value)? {
        return Ok(Text::from(line.0.clone()));
    }
    if let Some(span) = typed::<RSpan>(ruby, &value)? {
        return Ok(Text::from(span.0.clone()));
    }
    if let Ok(string) = String::try_convert(value) {
        return Ok(Text::raw(string));
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a Ratatui::Text, Line, Span, or String",
    ))
}

/// Coerce a Ruby value into an owned `Line`: accepts Line/Span/String.
pub(crate) fn line_from_value(ruby: &Ruby, value: Value) -> Result<Line<'static>, Error> {
    if magnus::RString::from_value(value).is_some() {
        return Ok(Line::raw(String::try_convert(value)?));
    }
    if let Some(line) = typed::<RLine>(ruby, &value)? {
        return Ok(line.0.clone());
    }
    if let Some(span) = typed::<RSpan>(ruby, &value)? {
        return Ok(Line::from(vec![span.0.clone()]));
    }
    if let Ok(string) = String::try_convert(value) {
        return Ok(Line::raw(string));
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a Ratatui::Line, Span, or String",
    ))
}

fn spans_vec(array: RArray) -> Result<Vec<Span<'static>>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let value: Value = array.entry(index as isize)?;
        if magnus::RString::from_value(value).is_some() {
            out.push(Span::raw(String::try_convert(value)?));
        } else {
            out.push(<&RSpan>::try_convert(value)?.0.clone());
        }
    }
    Ok(out)
}

pub(crate) fn lines_vec(ruby: &Ruby, array: RArray) -> Result<Vec<Line<'static>>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        out.push(line_from_value(ruby, array.entry(index as isize)?)?);
    }
    Ok(out)
}

#[magnus::wrap(class = "Ratatui::Span", free_immediately, size)]
#[derive(Clone)]
pub struct RSpan(pub Span<'static>);

impl RSpan {
    fn raw(content: String) -> Self {
        Self(Span::raw(content))
    }

    fn styled(ruby: &Ruby, content: String, style: Value) -> Result<Self, Error> {
        Ok(Self(Span::styled(content, style_from_value(ruby, style)?)))
    }

    fn content(&self) -> String {
        self.0.content.to_string()
    }

    fn style(&self) -> RStyle {
        RStyle(self.0.style)
    }

    fn width(&self) -> usize {
        self.0.width()
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn patch_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().patch_style(style_from_value(ruby, style)?)))
    }

    fn reset_style(&self) -> Self {
        Self(self.0.clone().reset_style())
    }

    fn left_aligned(&self) -> RLine {
        RLine(self.0.clone().into_left_aligned_line())
    }

    fn centered(&self) -> RLine {
        RLine(self.0.clone().into_centered_line())
    }

    fn right_aligned(&self) -> RLine {
        RLine(self.0.clone().into_right_aligned_line())
    }

    fn eq(&self, other: Value) -> bool {
        <&RSpan>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Span {:?}>", self.0.content)
    }
}

#[magnus::wrap(class = "Ratatui::Line", free_immediately, size)]
#[derive(Clone)]
pub struct RLine(pub Line<'static>);

impl RLine {
    fn raw(content: String) -> Self {
        Self(Line::raw(content))
    }

    fn styled(ruby: &Ruby, content: String, style: Value) -> Result<Self, Error> {
        Ok(Self(Line::styled(content, style_from_value(ruby, style)?)))
    }

    fn new(spans: RArray) -> Result<Self, Error> {
        Ok(Self(Line::from(spans_vec(spans)?)))
    }

    fn spans(ruby: &Ruby, rb_self: &Self) -> RArray {
        ruby.ary_from_iter(rb_self.0.spans.iter().cloned().map(RSpan))
    }

    fn style(&self) -> RStyle {
        RStyle(self.0.style)
    }

    fn width(&self) -> usize {
        self.0.width()
    }

    fn alignment(ruby: &Ruby, rb_self: &Self) -> Value {
        optional_alignment(ruby, rb_self.0.alignment)
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn set_alignment(ruby: &Ruby, rb_self: &Self, alignment: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().alignment(alignment_from_symbol(ruby, alignment)?)))
    }

    fn left_aligned(&self) -> Self {
        Self(self.0.clone().left_aligned())
    }

    fn centered(&self) -> Self {
        Self(self.0.clone().centered())
    }

    fn right_aligned(&self) -> Self {
        Self(self.0.clone().right_aligned())
    }

    fn push_span(&self, span: &RSpan) -> Self {
        let mut line = self.0.clone();
        line.push_span(span.0.clone());
        Self(line)
    }

    fn patch_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().patch_style(style_from_value(ruby, style)?)))
    }

    fn reset_style(&self) -> Self {
        Self(self.0.clone().reset_style())
    }

    fn eq(&self, other: Value) -> bool {
        <&RLine>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Line {:?}>", self.0.to_string())
    }
}

#[magnus::wrap(class = "Ratatui::Text", free_immediately, size)]
#[derive(Clone)]
pub struct RText(pub Text<'static>);

impl RText {
    fn raw(content: String) -> Self {
        Self(Text::raw(content))
    }

    fn styled(ruby: &Ruby, content: String, style: Value) -> Result<Self, Error> {
        Ok(Self(Text::styled(content, style_from_value(ruby, style)?)))
    }

    fn new(ruby: &Ruby, lines: RArray) -> Result<Self, Error> {
        Ok(Self(Text::from(lines_vec(ruby, lines)?)))
    }

    fn lines(ruby: &Ruby, rb_self: &Self) -> RArray {
        ruby.ary_from_iter(rb_self.0.lines.iter().cloned().map(RLine))
    }

    fn style(&self) -> RStyle {
        RStyle(self.0.style)
    }

    fn width(&self) -> usize {
        self.0.width()
    }

    fn alignment(ruby: &Ruby, rb_self: &Self) -> Value {
        optional_alignment(ruby, rb_self.0.alignment)
    }

    fn set_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn set_alignment(ruby: &Ruby, rb_self: &Self, alignment: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().alignment(alignment_from_symbol(ruby, alignment)?)))
    }

    fn left_aligned(&self) -> Self {
        Self(self.0.clone().left_aligned())
    }

    fn centered(&self) -> Self {
        Self(self.0.clone().centered())
    }

    fn right_aligned(&self) -> Self {
        Self(self.0.clone().right_aligned())
    }

    fn push_line(&self, line: &RLine) -> Self {
        let mut text = self.0.clone();
        text.push_line(line.0.clone());
        Self(text)
    }

    fn push_span(&self, span: &RSpan) -> Self {
        let mut text = self.0.clone();
        text.push_span(span.0.clone());
        Self(text)
    }

    fn patch_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().patch_style(style_from_value(ruby, style)?)))
    }

    fn reset_style(&self) -> Self {
        Self(self.0.clone().reset_style())
    }

    fn eq(&self, other: Value) -> bool {
        <&RText>::try_convert(other).is_ok_and(|o| self.0 == o.0)
    }

    fn hash(&self) -> i64 {
        hash_of(&self.0)
    }

    fn to_s(&self) -> String {
        self.0.to_string()
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Text lines={}>", self.0.lines.len())
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();

    let span = module.define_class("Span", object)?;
    span.define_singleton_method("raw", function!(RSpan::raw, 1))?;
    span.define_singleton_method("new", function!(RSpan::raw, 1))?;
    span.define_singleton_method("styled", function!(RSpan::styled, 2))?;
    span.define_method("content", method!(RSpan::content, 0))?;
    span.define_method("style", method!(RSpan::style, 0))?;
    span.define_method("width", method!(RSpan::width, 0))?;
    span.define_method("set_style", method!(RSpan::set_style, 1))?;
    span.define_method("patch_style", method!(RSpan::patch_style, 1))?;
    span.define_method("reset_style", method!(RSpan::reset_style, 0))?;
    span.define_method("left_aligned", method!(RSpan::left_aligned, 0))?;
    span.define_method("centered", method!(RSpan::centered, 0))?;
    span.define_method("right_aligned", method!(RSpan::right_aligned, 0))?;
    span.define_method("==", method!(RSpan::eq, 1))?;
    span.define_method("eql?", method!(RSpan::eq, 1))?;
    span.define_method("hash", method!(RSpan::hash, 0))?;
    span.define_method("to_s", method!(RSpan::to_s, 0))?;
    span.define_method("inspect", method!(RSpan::inspect, 0))?;

    let line = module.define_class("Line", object)?;
    line.define_singleton_method("raw", function!(RLine::raw, 1))?;
    line.define_singleton_method("styled", function!(RLine::styled, 2))?;
    line.define_singleton_method("new", function!(RLine::new, 1))?;
    line.define_method("spans", method!(RLine::spans, 0))?;
    line.define_method("style", method!(RLine::style, 0))?;
    line.define_method("width", method!(RLine::width, 0))?;
    line.define_method("alignment", method!(RLine::alignment, 0))?;
    line.define_method("set_style", method!(RLine::set_style, 1))?;
    line.define_method("set_alignment", method!(RLine::set_alignment, 1))?;
    line.define_method("left_aligned", method!(RLine::left_aligned, 0))?;
    line.define_method("centered", method!(RLine::centered, 0))?;
    line.define_method("right_aligned", method!(RLine::right_aligned, 0))?;
    line.define_method("push_span", method!(RLine::push_span, 1))?;
    line.define_method("patch_style", method!(RLine::patch_style, 1))?;
    line.define_method("reset_style", method!(RLine::reset_style, 0))?;
    line.define_method("==", method!(RLine::eq, 1))?;
    line.define_method("eql?", method!(RLine::eq, 1))?;
    line.define_method("hash", method!(RLine::hash, 0))?;
    line.define_method("to_s", method!(RLine::to_s, 0))?;
    line.define_method("inspect", method!(RLine::inspect, 0))?;

    let text = module.define_class("Text", object)?;
    text.define_singleton_method("raw", function!(RText::raw, 1))?;
    text.define_singleton_method("styled", function!(RText::styled, 2))?;
    text.define_singleton_method("new", function!(RText::new, 1))?;
    text.define_method("lines", method!(RText::lines, 0))?;
    text.define_method("style", method!(RText::style, 0))?;
    text.define_method("width", method!(RText::width, 0))?;
    text.define_method("alignment", method!(RText::alignment, 0))?;
    text.define_method("set_style", method!(RText::set_style, 1))?;
    text.define_method("set_alignment", method!(RText::set_alignment, 1))?;
    text.define_method("left_aligned", method!(RText::left_aligned, 0))?;
    text.define_method("centered", method!(RText::centered, 0))?;
    text.define_method("right_aligned", method!(RText::right_aligned, 0))?;
    text.define_method("push_line", method!(RText::push_line, 1))?;
    text.define_method("push_span", method!(RText::push_span, 1))?;
    text.define_method("patch_style", method!(RText::patch_style, 1))?;
    text.define_method("reset_style", method!(RText::reset_style, 0))?;
    text.define_method("==", method!(RText::eq, 1))?;
    text.define_method("eql?", method!(RText::eq, 1))?;
    text.define_method("hash", method!(RText::hash, 0))?;
    text.define_method("to_s", method!(RText::to_s, 0))?;
    text.define_method("inspect", method!(RText::inspect, 0))?;

    Ok(())
}
