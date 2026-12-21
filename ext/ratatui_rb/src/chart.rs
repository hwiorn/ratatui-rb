//! Bindings for `Chart`, `Axis`, and `Dataset`.
//!
//! ratatui's `Dataset` *borrows* its `&[(f64, f64)]` data, which is
//! incompatible with a `'static` wrapper fed from a runtime Ruby Array. So the
//! Ruby-facing objects hold owned data/config and the real ratatui `Chart` /
//! `Axis` / `Dataset` values are assembled at render time, borrowing from the
//! wrapper that lives for the duration of the render call.
#![allow(clippy::wrong_self_convention)]

use std::sync::Arc;

use magnus::{function, method, prelude::*, Error, RArray, RModule, Ruby, Symbol, Value};
use ratatui::layout::Alignment;
use ratatui::style::Style;
use ratatui::symbols::Marker;
use ratatui::text::Line;
use ratatui::widgets::{Axis, Block, Chart, Dataset, GraphType, LegendPosition, Widget};

use crate::buffer::RBuffer;
use crate::geometry::RRect;
use crate::style::style_from_value;
use crate::text::{alignment_from_symbol, line_from_value};
use crate::widgets::RBlock;

pub(crate) fn marker_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Marker, Error> {
    match symbol.name()?.as_ref() {
        "dot" => Ok(Marker::Dot),
        "block" => Ok(Marker::Block),
        "bar" => Ok(Marker::Bar),
        "braille" => Ok(Marker::Braille),
        "half_block" => Ok(Marker::HalfBlock),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown marker {other:?}"),
        )),
    }
}

fn graph_type_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<GraphType, Error> {
    match symbol.name()?.as_ref() {
        "scatter" => Ok(GraphType::Scatter),
        "line" => Ok(GraphType::Line),
        "bar" => Ok(GraphType::Bar),
        "area" => Ok(GraphType::Area),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown graph type {other:?}"),
        )),
    }
}

fn legend_position_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<LegendPosition, Error> {
    match symbol.name()?.as_ref() {
        "top" => Ok(LegendPosition::Top),
        "top_right" => Ok(LegendPosition::TopRight),
        "top_left" => Ok(LegendPosition::TopLeft),
        "left" => Ok(LegendPosition::Left),
        "right" => Ok(LegendPosition::Right),
        "bottom" => Ok(LegendPosition::Bottom),
        "bottom_right" => Ok(LegendPosition::BottomRight),
        "bottom_left" => Ok(LegendPosition::BottomLeft),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown legend position {other:?}"),
        )),
    }
}

#[derive(Clone, Default)]
struct AxisData {
    title: Option<Line<'static>>,
    bounds: Option<[f64; 2]>,
    labels: Vec<Line<'static>>,
    style: Option<Style>,
    alignment: Option<Alignment>,
}

impl AxisData {
    fn build(&self) -> Axis<'static> {
        let mut axis = Axis::default();
        if let Some(title) = &self.title {
            axis = axis.title(title.clone());
        }
        if let Some(bounds) = self.bounds {
            axis = axis.bounds(bounds);
        }
        if !self.labels.is_empty() {
            axis = axis.labels(self.labels.clone());
        }
        if let Some(style) = self.style {
            axis = axis.style(style);
        }
        if let Some(alignment) = self.alignment {
            axis = axis.labels_alignment(alignment);
        }
        axis
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Axis", free_immediately, size)]
#[derive(Clone)]
pub struct RAxis(AxisData);

impl RAxis {
    fn new() -> Self {
        Self(AxisData::default())
    }

    fn title(ruby: &Ruby, rb_self: &Self, title: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.title = Some(line_from_value(ruby, title)?);
        Ok(Self(data))
    }

    fn bounds(&self, min: f64, max: f64) -> Self {
        let mut data = self.0.clone();
        data.bounds = Some([min, max]);
        Self(data)
    }

    fn labels(ruby: &Ruby, rb_self: &Self, labels: RArray) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        let mut out = Vec::with_capacity(labels.len());
        for index in 0..labels.len() {
            let value: Value = labels.entry(index as isize)?;
            out.push(line_from_value(ruby, value)?);
        }
        data.labels = out;
        Ok(Self(data))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.style = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn labels_alignment(ruby: &Ruby, rb_self: &Self, alignment: Symbol) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.alignment = Some(alignment_from_symbol(ruby, alignment)?);
        Ok(Self(data))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Axis>".to_string()
    }
}

#[derive(Clone, Default)]
struct DatasetData {
    name: Option<String>,
    data: Arc<Vec<(f64, f64)>>,
    marker: Option<Marker>,
    graph_type: Option<GraphType>,
    style: Option<Style>,
}

impl DatasetData {
    fn build(&self) -> Dataset<'_> {
        let mut dataset = Dataset::default().data(&self.data);
        if let Some(name) = &self.name {
            dataset = dataset.name(name.clone());
        }
        if let Some(marker) = self.marker {
            dataset = dataset.marker(marker);
        }
        if let Some(graph_type) = self.graph_type {
            dataset = dataset.graph_type(graph_type);
        }
        if let Some(style) = self.style {
            dataset = dataset.style(style);
        }
        dataset
    }
}

fn points_from_array(array: RArray) -> Result<Vec<(f64, f64)>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let pair: RArray = array.entry(index as isize)?;
        let x: f64 = pair.entry(0)?;
        let y: f64 = pair.entry(1)?;
        out.push((x, y));
    }
    Ok(out)
}

#[magnus::wrap(class = "Ratatui::Widgets::Dataset", free_immediately, size)]
#[derive(Clone)]
pub struct RDataset(DatasetData);

impl RDataset {
    fn new() -> Self {
        Self(DatasetData::default())
    }

    fn name(&self, name: String) -> Self {
        let mut data = self.0.clone();
        data.name = Some(name);
        Self(data)
    }

    fn data(&self, points: RArray) -> Result<Self, Error> {
        let mut data = self.0.clone();
        data.data = Arc::new(points_from_array(points)?);
        Ok(Self(data))
    }

    fn marker(ruby: &Ruby, rb_self: &Self, marker: Symbol) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.marker = Some(marker_from_symbol(ruby, marker)?);
        Ok(Self(data))
    }

    fn graph_type(ruby: &Ruby, rb_self: &Self, graph_type: Symbol) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.graph_type = Some(graph_type_from_symbol(ruby, graph_type)?);
        Ok(Self(data))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.style = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Dataset>".to_string()
    }
}

#[derive(Clone, Default)]
struct ChartData {
    datasets: Arc<Vec<DatasetData>>,
    x_axis: Option<AxisData>,
    y_axis: Option<AxisData>,
    block: Option<Block<'static>>,
    style: Option<Style>,
    legend_position: Option<Option<LegendPosition>>,
}

#[magnus::wrap(class = "Ratatui::Widgets::Chart", free_immediately, size)]
#[derive(Clone)]
pub struct RChart(ChartData);

unsafe impl Send for RChart {}

impl RChart {
    fn new(datasets: RArray) -> Result<Self, Error> {
        let mut series = Vec::with_capacity(datasets.len());
        for index in 0..datasets.len() {
            let dataset: &RDataset = datasets.entry(index as isize)?;
            series.push(dataset.0.clone());
        }
        Ok(Self(ChartData {
            datasets: Arc::new(series),
            ..Default::default()
        }))
    }

    fn x_axis(&self, axis: &RAxis) -> Self {
        let mut data = self.0.clone();
        data.x_axis = Some(axis.0.clone());
        Self(data)
    }

    fn y_axis(&self, axis: &RAxis) -> Self {
        let mut data = self.0.clone();
        data.y_axis = Some(axis.0.clone());
        Self(data)
    }

    fn block(&self, block: &RBlock) -> Self {
        let mut data = self.0.clone();
        data.block = Some(block.0.clone());
        Self(data)
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.style = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn legend_position(ruby: &Ruby, rb_self: &Self, position: Option<Symbol>) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.legend_position = Some(match position {
            Some(symbol) => Some(legend_position_from_symbol(ruby, symbol)?),
            None => None,
        });
        Ok(Self(data))
    }

    fn build_and_render(&self, area: ratatui::layout::Rect, buffer: &mut ratatui::buffer::Buffer) {
        let datasets: Vec<Dataset> = self.0.datasets.iter().map(DatasetData::build).collect();
        let mut chart = Chart::new(datasets);
        if let Some(axis) = &self.0.x_axis {
            chart = chart.x_axis(axis.build());
        }
        if let Some(axis) = &self.0.y_axis {
            chart = chart.y_axis(axis.build());
        }
        if let Some(block) = &self.0.block {
            chart = chart.block(block.clone());
        }
        if let Some(style) = self.0.style {
            chart = chart.style(style);
        }
        if let Some(position) = self.0.legend_position {
            chart = chart.legend_position(position);
        }
        chart.render(area, buffer);
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.build_and_render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Chart>".to_string()
    }
}

/// Render an RChart into a frame's buffer (used by the frame dispatch).
pub(crate) fn render_chart(chart: &RChart, area: ratatui::layout::Rect, frame: &mut ratatui::Frame) {
    // Frame's buffer is private; render via a temporary widget closure is not
    // possible, so we render through frame.render_widget using a thin adapter.
    frame.render_widget(ChartAdapter { chart }, area);
}

struct ChartAdapter<'a> {
    chart: &'a RChart,
}

impl Widget for ChartAdapter<'_> {
    fn render(self, area: ratatui::layout::Rect, buffer: &mut ratatui::buffer::Buffer) {
        self.chart.build_and_render(area, buffer);
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();
    let widgets = module.define_module("Widgets")?;

    let axis = widgets.define_class("Axis", object)?;
    axis.define_singleton_method("new", function!(RAxis::new, 0))?;
    axis.define_method("title", method!(RAxis::title, 1))?;
    axis.define_method("bounds", method!(RAxis::bounds, 2))?;
    axis.define_method("labels", method!(RAxis::labels, 1))?;
    axis.define_method("style", method!(RAxis::style, 1))?;
    axis.define_method("labels_alignment", method!(RAxis::labels_alignment, 1))?;
    axis.define_method("inspect", method!(RAxis::inspect, 0))?;

    let dataset = widgets.define_class("Dataset", object)?;
    dataset.define_singleton_method("new", function!(RDataset::new, 0))?;
    dataset.define_method("name", method!(RDataset::name, 1))?;
    dataset.define_method("data", method!(RDataset::data, 1))?;
    dataset.define_method("marker", method!(RDataset::marker, 1))?;
    dataset.define_method("graph_type", method!(RDataset::graph_type, 1))?;
    dataset.define_method("style", method!(RDataset::style, 1))?;
    dataset.define_method("inspect", method!(RDataset::inspect, 0))?;

    let chart = widgets.define_class("Chart", object)?;
    chart.define_singleton_method("new", function!(RChart::new, 1))?;
    chart.define_method("x_axis", method!(RChart::x_axis, 1))?;
    chart.define_method("y_axis", method!(RChart::y_axis, 1))?;
    chart.define_method("block", method!(RChart::block, 1))?;
    chart.define_method("style", method!(RChart::style, 1))?;
    chart.define_method("legend_position", method!(RChart::legend_position, 1))?;
    chart.define_method("render", method!(RChart::render, 2))?;
    chart.define_method("inspect", method!(RChart::inspect, 0))?;

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn chart_variants_share_points() {
        let mut dataset = DatasetData {
            data: vec![(1.0, 2.0)].into(),
            ..Default::default()
        };
        let chart = RChart(ChartData {
            datasets: vec![dataset.clone()].into(),
            ..Default::default()
        });
        let variant = chart.x_axis(&RAxis(AxisData::default()));
        assert_eq!(chart.0.datasets.as_ptr(), variant.0.datasets.as_ptr());
        assert_eq!(dataset.data.as_ptr(), variant.0.datasets[0].data.as_ptr());
        dataset.data = vec![(3.0, 4.0)].into();
        assert_eq!(variant.0.datasets[0].data[0], (1.0, 2.0));
    }
}
