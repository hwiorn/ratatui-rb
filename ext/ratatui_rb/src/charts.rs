//! Bindings for the data-visualisation widgets: `Bar`, `BarGroup`, `BarChart`,
//! and `Sparkline`. All are immutable value builders rendering statelessly.
#![allow(clippy::wrong_self_convention)]

use magnus::{function, method, prelude::*, Error, RArray, RModule, Ruby, Symbol, TryConvert, Value};
use ratatui::layout::Direction;
use ratatui::widgets::{Bar, BarChart, BarGroup, RenderDirection, Sparkline, Widget};

use crate::buffer::RBuffer;
use crate::geometry::RRect;
use crate::style::style_from_value;
use crate::text::line_from_value;
use crate::widgets::RBlock;

fn direction_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Direction, Error> {
    match symbol.name()?.as_ref() {
        "horizontal" => Ok(Direction::Horizontal),
        "vertical" => Ok(Direction::Vertical),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown direction {other:?}, expected :horizontal or :vertical"),
        )),
    }
}

fn render_direction_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<RenderDirection, Error> {
    match symbol.name()?.as_ref() {
        "left_to_right" => Ok(RenderDirection::LeftToRight),
        "right_to_left" => Ok(RenderDirection::RightToLeft),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown render direction {other:?}, expected :left_to_right or :right_to_left"),
        )),
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Bar", free_immediately, size)]
#[derive(Clone)]
pub struct RBar(pub Bar<'static>);

impl RBar {
    fn new(value: u64) -> Self {
        Self(Bar::default().value(value))
    }

    fn value(&self, value: u64) -> Self {
        Self(self.0.clone().value(value))
    }

    fn label(ruby: &Ruby, rb_self: &Self, label: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().label(line_from_value(ruby, label)?)))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn value_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().value_style(style_from_value(ruby, style)?)))
    }

    fn text_value(&self, text_value: String) -> Self {
        Self(self.0.clone().text_value(text_value))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Bar>".to_string()
    }
}

fn bars_vec(array: RArray) -> Result<Vec<Bar<'static>>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let value: Value = array.entry(index as isize)?;
        if magnus::Integer::from_value(value).is_some() {
            out.push(RBar::new(u64::try_convert(value)?).0);
        } else {
            out.push(<&RBar>::try_convert(value)?.0.clone());
        }
    }
    Ok(out)
}

#[magnus::wrap(class = "Ratatui::Widgets::BarGroup", free_immediately, size)]
#[derive(Clone)]
pub struct RBarGroup(pub BarGroup<'static>);

impl RBarGroup {
    fn new(bars: RArray) -> Result<Self, Error> {
        Ok(Self(BarGroup::new(bars_vec(bars)?)))
    }

    fn label(ruby: &Ruby, rb_self: &Self, label: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().label(line_from_value(ruby, label)?)))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::BarGroup>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::BarChart", free_immediately, size)]
#[derive(Clone)]
pub struct RBarChart(pub BarChart<'static>);

unsafe impl Send for RBarChart {}

impl RBarChart {
    fn new(bars: RArray) -> Result<Self, Error> {
        Ok(Self(BarChart::new(bars_vec(bars)?)))
    }

    fn data(&self, group: &RBarGroup) -> Self {
        Self(self.0.clone().data(group.0.clone()))
    }

    fn block(&self, block: &RBlock) -> Self {
        Self(self.0.clone().block(block.0.clone()))
    }

    fn max(&self, max: u64) -> Self {
        Self(self.0.clone().max(max))
    }

    fn bar_width(&self, width: u16) -> Self {
        Self(self.0.clone().bar_width(width))
    }

    fn bar_gap(&self, gap: u16) -> Self {
        Self(self.0.clone().bar_gap(gap))
    }

    fn group_gap(&self, gap: u16) -> Self {
        Self(self.0.clone().group_gap(gap))
    }

    fn bar_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().bar_style(style_from_value(ruby, style)?)))
    }

    fn value_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().value_style(style_from_value(ruby, style)?)))
    }

    fn label_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().label_style(style_from_value(ruby, style)?)))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn direction(ruby: &Ruby, rb_self: &Self, direction: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().direction(direction_from_symbol(ruby, direction)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::BarChart>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Sparkline", free_immediately, size)]
#[derive(Clone)]
// Keep the explicit override separate so replacing data recomputes automatic scaling.
pub struct RSparkline(pub Sparkline<'static>, Option<u64>);

unsafe impl Send for RSparkline {}

impl RSparkline {
    fn new() -> Self {
        Self(Sparkline::default(), None)
    }

    fn data(&self, data: Vec<u64>) -> Self {
        let max = self.1.unwrap_or_else(|| data.iter().copied().max().unwrap_or(1));
        Self(self.0.clone().data(data).max(max), self.1)
    }

    fn block(&self, block: &RBlock) -> Self {
        Self(self.0.clone().block(block.0.clone()), self.1)
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?), rb_self.1))
    }

    fn max(&self, max: u64) -> Self {
        Self(self.0.clone().max(max), Some(max))
    }

    fn absent_value_symbol(&self, symbol: String) -> Self {
        Self(self.0.clone().absent_value_symbol(symbol), self.1)
    }

    fn absent_value_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().absent_value_style(style_from_value(ruby, style)?), rb_self.1))
    }

    fn direction(ruby: &Ruby, rb_self: &Self, direction: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().direction(render_direction_from_symbol(ruby, direction)?), rb_self.1))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Sparkline>".to_string()
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();
    let widgets = module.define_module("Widgets")?;

    let bar = widgets.define_class("Bar", object)?;
    bar.define_singleton_method("new", function!(RBar::new, 1))?;
    bar.define_method("value", method!(RBar::value, 1))?;
    bar.define_method("label", method!(RBar::label, 1))?;
    bar.define_method("style", method!(RBar::style, 1))?;
    bar.define_method("value_style", method!(RBar::value_style, 1))?;
    bar.define_method("text_value", method!(RBar::text_value, 1))?;
    bar.define_method("inspect", method!(RBar::inspect, 0))?;

    let bar_group = widgets.define_class("BarGroup", object)?;
    bar_group.define_singleton_method("new", function!(RBarGroup::new, 1))?;
    bar_group.define_method("label", method!(RBarGroup::label, 1))?;
    bar_group.define_method("inspect", method!(RBarGroup::inspect, 0))?;

    let bar_chart = widgets.define_class("BarChart", object)?;
    bar_chart.define_singleton_method("new", function!(RBarChart::new, 1))?;
    bar_chart.define_method("data", method!(RBarChart::data, 1))?;
    bar_chart.define_method("block", method!(RBarChart::block, 1))?;
    bar_chart.define_method("max", method!(RBarChart::max, 1))?;
    bar_chart.define_method("bar_width", method!(RBarChart::bar_width, 1))?;
    bar_chart.define_method("bar_gap", method!(RBarChart::bar_gap, 1))?;
    bar_chart.define_method("group_gap", method!(RBarChart::group_gap, 1))?;
    bar_chart.define_method("bar_style", method!(RBarChart::bar_style, 1))?;
    bar_chart.define_method("value_style", method!(RBarChart::value_style, 1))?;
    bar_chart.define_method("label_style", method!(RBarChart::label_style, 1))?;
    bar_chart.define_method("style", method!(RBarChart::style, 1))?;
    bar_chart.define_method("direction", method!(RBarChart::direction, 1))?;
    bar_chart.define_method("render", method!(RBarChart::render, 2))?;
    bar_chart.define_method("inspect", method!(RBarChart::inspect, 0))?;

    let sparkline = widgets.define_class("Sparkline", object)?;
    sparkline.define_singleton_method("new", function!(RSparkline::new, 0))?;
    sparkline.define_method("data", method!(RSparkline::data, 1))?;
    sparkline.define_method("block", method!(RSparkline::block, 1))?;
    sparkline.define_method("style", method!(RSparkline::style, 1))?;
    sparkline.define_method("max", method!(RSparkline::max, 1))?;
    sparkline.define_method("absent_value_symbol", method!(RSparkline::absent_value_symbol, 1))?;
    sparkline.define_method("absent_value_style", method!(RSparkline::absent_value_style, 1))?;
    sparkline.define_method("direction", method!(RSparkline::direction, 1))?;
    sparkline.define_method("render", method!(RSparkline::render, 2))?;
    sparkline.define_method("inspect", method!(RSparkline::inspect, 0))?;

    Ok(())
}

#[cfg(test)]
#[test]
fn sparkline_precomputes_scale_and_respects_explicit_max() {
    let first = RSparkline::new().data(vec![8, 3]);
    assert_eq!(first.0, Sparkline::default().data([8u64, 3]).max(8));
    assert_eq!(first.data(vec![2]).0, Sparkline::default().data([2u64]).max(2));
    assert_eq!(first.max(0).data(vec![3]).0, Sparkline::default().data([3u64]).max(0));
    assert_eq!(first.data(vec![]).0, Sparkline::default().max(1));
}
