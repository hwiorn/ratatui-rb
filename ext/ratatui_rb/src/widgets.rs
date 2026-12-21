//! Bindings for ratatui widgets. Each widget is an immutable value builder
//! wrapping an owned (`'static`) ratatui widget. Widgets render either live via
//! `Frame#render_widget` or directly into a `Ratatui::Buffer` via `#render`
//! (the latter needs no terminal and powers unit tests).
//!
//! `Borders` and `BorderType` are mapped to Ruby Symbols.
#![allow(clippy::wrong_self_convention)]

use std::cell::RefCell;
use std::sync::{Arc, Mutex, MutexGuard};

use magnus::{function, method, prelude::*, Error, RArray, RModule, Ruby, Symbol, TryConvert, Value};
use ratatui::layout::Rect;
use ratatui::layout::Offset;
use ratatui::symbols::merge::MergeStrategy;
use ratatui::widgets::{
    Block, BorderType, Borders, Clear, Fill, Gauge, HighlightSpacing, LineGauge, List,
    ListDirection, ListItem, ListState, MascotEyeColor, Padding, Paragraph, RatatuiLogo,
    RatatuiLogoSize, RatatuiMascot, Row, Scrollbar, ScrollbarOrientation, ScrollbarState, Shadow,
    StatefulWidget, Table, TableState, Tabs, Widget, Wrap,
};
use ratatui::Frame;

use crate::buffer::RBuffer;
use crate::geometry::RRect;
use crate::layout::{flex_from_symbol, RConstraint};
use crate::style::style_from_value;
use crate::text::{alignment_from_symbol, line_from_value, text_from_value};

fn merge_strategy_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<MergeStrategy, Error> {
    match symbol.name()?.as_ref() {
        "replace" => Ok(MergeStrategy::Replace),
        "exact" => Ok(MergeStrategy::Exact),
        "fuzzy" => Ok(MergeStrategy::Fuzzy),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown merge strategy {other:?}, expected :replace, :exact, or :fuzzy"),
        )),
    }
}

fn border_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<Borders, Error> {
    let name = symbol.name()?;
    let borders = match name.as_ref() {
        "none" => Borders::NONE,
        "all" => Borders::ALL,
        "top" => Borders::TOP,
        "bottom" => Borders::BOTTOM,
        "left" => Borders::LEFT,
        "right" => Borders::RIGHT,
        other => {
            return Err(Error::new(
                ruby.exception_arg_error(),
                format!("unknown border {other:?}, expected :none, :all, :top, :bottom, :left, or :right"),
            ))
        }
    };
    Ok(borders)
}

fn borders_from_value(ruby: &Ruby, value: Value) -> Result<Borders, Error> {
    if let Some(symbol) = Symbol::from_value(value) {
        return border_from_symbol(ruby, symbol);
    }
    if let Ok(array) = RArray::try_convert(value) {
        let mut borders = Borders::NONE;
        for index in 0..array.len() {
            let symbol: Symbol = array.entry(index as isize)?;
            borders |= border_from_symbol(ruby, symbol)?;
        }
        return Ok(borders);
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a Symbol or an Array of Symbols for borders",
    ))
}

fn border_type_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<BorderType, Error> {
    let name = symbol.name()?;
    let border_type = match name.as_ref() {
        "plain" => BorderType::Plain,
        "rounded" => BorderType::Rounded,
        "double" => BorderType::Double,
        "thick" => BorderType::Thick,
        "light_double_dashed" => BorderType::LightDoubleDashed,
        "heavy_double_dashed" => BorderType::HeavyDoubleDashed,
        "light_triple_dashed" => BorderType::LightTripleDashed,
        "heavy_triple_dashed" => BorderType::HeavyTripleDashed,
        "light_quadruple_dashed" => BorderType::LightQuadrupleDashed,
        "heavy_quadruple_dashed" => BorderType::HeavyQuadrupleDashed,
        "quadrant_inside" => BorderType::QuadrantInside,
        "quadrant_outside" => BorderType::QuadrantOutside,
        other => {
            return Err(Error::new(
                ruby.exception_arg_error(),
                format!("unknown border type {other:?}"),
            ))
        }
    };
    Ok(border_type)
}

// ratatui's Block/Paragraph can hold a `Box<dyn CellEffect>` (shadow), making
// them `!Send`, which magnus' wrap requires. Ruby objects are only touched
// under the GVL (single-threaded access; finalizers run on the main thread), so
// asserting Send here is sound for our usage.
#[magnus::wrap(class = "Ratatui::Widgets::Block", free_immediately, size)]
#[derive(Clone)]
pub struct RBlock(pub Block<'static>);

unsafe impl Send for RBlock {}

impl RBlock {
    fn new() -> Self {
        Self(Block::new())
    }

    fn bordered() -> Self {
        Self(Block::bordered())
    }

    fn borders(ruby: &Ruby, rb_self: &Self, borders: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().borders(borders_from_value(ruby, borders)?)))
    }

    fn border_type(ruby: &Ruby, rb_self: &Self, border_type: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().border_type(border_type_from_symbol(ruby, border_type)?)))
    }

    fn border_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().border_style(style_from_value(ruby, style)?)))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn title(ruby: &Ruby, rb_self: &Self, title: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().title(line_from_value(ruby, title)?)))
    }

    fn title_top(ruby: &Ruby, rb_self: &Self, title: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().title_top(line_from_value(ruby, title)?)))
    }

    fn title_bottom(ruby: &Ruby, rb_self: &Self, title: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().title_bottom(line_from_value(ruby, title)?)))
    }

    fn title_alignment(ruby: &Ruby, rb_self: &Self, alignment: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().title_alignment(alignment_from_symbol(ruby, alignment)?)))
    }

    fn title_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().title_style(style_from_value(ruby, style)?)))
    }

    fn padding(&self, left: u16, right: u16, top: u16, bottom: u16) -> Self {
        Self(self.0.clone().padding(Padding::new(left, right, top, bottom)))
    }

    fn inner(&self, area: &RRect) -> RRect {
        RRect(self.0.inner(area.0))
    }

    fn shadow(&self, shadow: &RShadow) -> Self {
        Self(self.0.clone().shadow(shadow.0.clone()))
    }

    fn merge_borders(ruby: &Ruby, rb_self: &Self, strategy: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().merge_borders(merge_strategy_from_symbol(ruby, strategy)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Block>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Shadow", free_immediately, size)]
#[derive(Clone)]
pub struct RShadow(pub Shadow);

// Shadow holds a `Box<dyn CellEffect>`, so it is `!Send`; sound under the GVL.
unsafe impl Send for RShadow {}

impl RShadow {
    fn overlay() -> Self {
        Self(Shadow::overlay())
    }

    fn block() -> Self {
        Self(Shadow::block())
    }

    fn light_shade() -> Self {
        Self(Shadow::light_shade())
    }

    fn medium_shade() -> Self {
        Self(Shadow::medium_shade())
    }

    fn dark_shade() -> Self {
        Self(Shadow::dark_shade())
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn offset(&self, dx: i32, dy: i32) -> Self {
        Self(self.0.clone().offset(Offset { x: dx, y: dy }))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Shadow>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Fill", free_immediately, size)]
#[derive(Clone)]
pub struct RFill(pub Fill<'static>);

impl RFill {
    fn new(symbol: String) -> Self {
        Self(Fill::new(symbol))
    }

    fn symbol(&self, symbol: String) -> Self {
        Self(self.0.clone().symbol(symbol))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.0.clone().render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Fill>".to_string()
    }
}

fn logo_size_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<RatatuiLogoSize, Error> {
    match symbol.name()?.as_ref() {
        "tiny" => Ok(RatatuiLogoSize::Tiny),
        "small" => Ok(RatatuiLogoSize::Small),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown logo size {other:?}, expected :tiny or :small"),
        )),
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Logo", free_immediately, size)]
#[derive(Clone)]
pub struct RLogo(pub RatatuiLogo);

impl RLogo {
    fn new(ruby: &Ruby, size: Symbol) -> Result<Self, Error> {
        Ok(Self(RatatuiLogo::new(logo_size_from_symbol(ruby, size)?)))
    }

    fn tiny() -> Self {
        Self(RatatuiLogo::new(RatatuiLogoSize::Tiny))
    }

    fn small() -> Self {
        Self(RatatuiLogo::new(RatatuiLogoSize::Small))
    }

    fn size(ruby: &Ruby, rb_self: &Self, size: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.size(logo_size_from_symbol(ruby, size)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.0.render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Logo>".to_string()
    }
}

fn mascot_eye_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<MascotEyeColor, Error> {
    match symbol.name()?.as_ref() {
        "default" => Ok(MascotEyeColor::Default),
        "red" => Ok(MascotEyeColor::Red),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown mascot eye {other:?}, expected :default or :red"),
        )),
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Mascot", free_immediately, size)]
#[derive(Clone)]
pub struct RMascot(pub RatatuiMascot);

impl RMascot {
    fn new() -> Self {
        Self(RatatuiMascot::new())
    }

    fn set_eye(ruby: &Ruby, rb_self: &Self, eye: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.set_eye(mascot_eye_from_symbol(ruby, eye)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.0.render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Mascot>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Paragraph", free_immediately, size)]
#[derive(Clone)]
pub struct RParagraph {
    body: Arc<Mutex<Paragraph<'static>>>,
    offset: (u16, u16),
}

// SAFETY: As with RBlock, only the binding's built-in shadow effects can
// enter a paragraph. Views share the body exclusively through the mutex.
unsafe impl Send for RParagraph {}

impl RParagraph {
    fn new(ruby: &Ruby, text: Value) -> Result<Self, Error> {
        Ok(Self {
            body: Arc::new(Mutex::new(Paragraph::new(text_from_value(ruby, text)?))),
            offset: (0, 0),
        })
    }

    // Ratatui consumes the paragraph when changing its offset. Move it in
    // place instead of copying the text, and keep the guard through rendering.
    fn positioned(&self, ruby: &Ruby) -> Result<MutexGuard<'_, Paragraph<'static>>, Error> {
        let mut body = self.body.try_lock().map_err(|error| {
            Error::new(ruby.exception_runtime_error(), format!("Paragraph unavailable: {error}"))
        })?;
        *body = std::mem::take(&mut *body).scroll(self.offset);
        Ok(body)
    }

    fn configured(&self, ruby: &Ruby, update: impl FnOnce(Paragraph<'static>) -> Paragraph<'static>) -> Result<Self, Error> {
        let copy = self.positioned(ruby)?.clone();
        Ok(Self {
            body: Arc::new(Mutex::new(update(copy))),
            offset: self.offset,
        })
    }

    fn block(ruby: &Ruby, rb_self: &Self, block: &RBlock) -> Result<Self, Error> {
        rb_self.configured(ruby, |p| p.block(block.0.clone()))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let style = style_from_value(ruby, style)?;
        rb_self.configured(ruby, |p| p.style(style))
    }

    fn alignment(ruby: &Ruby, rb_self: &Self, alignment: Symbol) -> Result<Self, Error> {
        let alignment = alignment_from_symbol(ruby, alignment)?;
        rb_self.configured(ruby, |p| p.alignment(alignment))
    }

    fn left_aligned(ruby: &Ruby, rb_self: &Self) -> Result<Self, Error> {
        rb_self.configured(ruby, Paragraph::left_aligned)
    }

    fn centered(ruby: &Ruby, rb_self: &Self) -> Result<Self, Error> {
        rb_self.configured(ruby, Paragraph::centered)
    }

    fn right_aligned(ruby: &Ruby, rb_self: &Self) -> Result<Self, Error> {
        rb_self.configured(ruby, Paragraph::right_aligned)
    }

    fn wrap(ruby: &Ruby, rb_self: &Self, trim: bool) -> Result<Self, Error> {
        rb_self.configured(ruby, |p| p.wrap(Wrap { trim }))
    }

    fn scroll(&self, vertical: u16, horizontal: u16) -> Self {
        Self { body: Arc::clone(&self.body), offset: (vertical, horizontal) }
    }

    fn render(ruby: &Ruby, rb_self: &Self, area: &RRect, buffer: &RBuffer) -> Result<(), Error> {
        Widget::render(&*rb_self.positioned(ruby)?, area.0, &mut buffer.0.borrow_mut());
        Ok(())
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Paragraph>".to_string()
    }
}

fn list_direction_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<ListDirection, Error> {
    match symbol.name()?.as_ref() {
        "top_to_bottom" => Ok(ListDirection::TopToBottom),
        "bottom_to_top" => Ok(ListDirection::BottomToTop),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown list direction {other:?}, expected :top_to_bottom or :bottom_to_top"),
        )),
    }
}

fn highlight_spacing_from_symbol(ruby: &Ruby, symbol: Symbol) -> Result<HighlightSpacing, Error> {
    match symbol.name()?.as_ref() {
        "always" => Ok(HighlightSpacing::Always),
        "when_selected" => Ok(HighlightSpacing::WhenSelected),
        "never" => Ok(HighlightSpacing::Never),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown highlight spacing {other:?}, expected :always, :when_selected, or :never"),
        )),
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::ListItem", free_immediately, size)]
#[derive(Clone)]
pub struct RListItem(pub ListItem<'static>);

unsafe impl Send for RListItem {}

impl RListItem {
    fn new(ruby: &Ruby, content: Value) -> Result<Self, Error> {
        Ok(Self(ListItem::new(text_from_value(ruby, content)?)))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn height(&self) -> usize {
        self.0.height()
    }

    fn width(&self) -> usize {
        self.0.width()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::ListState", free_immediately, size)]
pub struct RListState(pub RefCell<ListState>);

impl RListState {
    fn new() -> Self {
        Self(RefCell::new(ListState::default()))
    }

    fn selected(&self) -> Option<usize> {
        self.0.borrow().selected()
    }

    fn offset(&self) -> usize {
        self.0.borrow().offset()
    }

    fn set_offset(&self, offset: usize) {
        *self.0.borrow_mut().offset_mut() = offset;
    }

    fn select(&self, index: Option<usize>) {
        self.0.borrow_mut().select(index);
    }

    fn select_next(&self) {
        self.0.borrow_mut().select_next();
    }

    fn select_previous(&self) {
        self.0.borrow_mut().select_previous();
    }

    fn select_first(&self) {
        self.0.borrow_mut().select_first();
    }

    fn select_last(&self) {
        self.0.borrow_mut().select_last();
    }
}

fn list_items(ruby: &Ruby, array: RArray) -> Result<Vec<ListItem<'static>>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let value: Value = array.entry(index as isize)?;
        if let Some(item) = crate::text::typed::<RListItem>(ruby, &value)? {
            out.push(item.0.clone());
        } else {
            out.push(RListItem::new(ruby, value)?.0);
        }
    }
    Ok(out)
}

#[magnus::wrap(class = "Ratatui::Widgets::List", free_immediately, size)]
#[derive(Clone)]
pub struct RList(pub List<'static>);

unsafe impl Send for RList {}

impl RList {
    fn new(ruby: &Ruby, items: RArray) -> Result<Self, Error> {
        Ok(Self(List::new(list_items(ruby, items)?)))
    }

    fn block(&self, block: &RBlock) -> Self {
        Self(self.0.clone().block(block.0.clone()))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn highlight_symbol(ruby: &Ruby, rb_self: &Self, symbol: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().highlight_symbol(line_from_value(ruby, symbol)?)))
    }

    fn highlight_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().highlight_style(style_from_value(ruby, style)?)))
    }

    fn repeat_highlight_symbol(&self, repeat: bool) -> Self {
        Self(self.0.clone().repeat_highlight_symbol(repeat))
    }

    fn highlight_spacing(ruby: &Ruby, rb_self: &Self, spacing: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().highlight_spacing(highlight_spacing_from_symbol(ruby, spacing)?)))
    }

    fn direction(ruby: &Ruby, rb_self: &Self, direction: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().direction(list_direction_from_symbol(ruby, direction)?)))
    }

    fn scroll_padding(&self, padding: usize) -> Self {
        Self(self.0.clone().scroll_padding(padding))
    }

    fn len(&self) -> usize {
        self.0.len()
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn render_stateful(&self, area: &RRect, buffer: &RBuffer, state: &RListState) {
        StatefulWidget::render(
            &self.0,
            area.0,
            &mut buffer.0.borrow_mut(),
            &mut state.0.borrow_mut(),
        );
    }

    fn inspect(&self) -> String {
        format!("#<Ratatui::Widgets::List len={}>", self.0.len())
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Tabs", free_immediately, size)]
#[derive(Clone)]
pub struct RTabs {
    body: Arc<Mutex<Tabs<'static>>>,
    selected: Option<usize>,
}

unsafe impl Send for RTabs {}

fn lines_vec(array: RArray, ruby: &Ruby) -> Result<Vec<ratatui::text::Line<'static>>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let value: Value = array.entry(index as isize)?;
        out.push(line_from_value(ruby, value)?);
    }
    Ok(out)
}

impl RTabs {
    fn new(ruby: &Ruby, titles: RArray) -> Result<Self, Error> {
        let titles = lines_vec(titles, ruby)?;
        let selected = (!titles.is_empty()).then_some(0);
        Ok(Self { body: Arc::new(Mutex::new(Tabs::new(titles))), selected })
    }

    // Tabs::select consumes the widget. Move it in place and hold the guard
    // until rendering ends so each view sees only its own selection.
    fn positioned(&self, ruby: &Ruby) -> Result<MutexGuard<'_, Tabs<'static>>, Error> {
        let mut body = self.body.try_lock().map_err(|error| {
            Error::new(ruby.exception_runtime_error(), format!("Tabs unavailable: {error}"))
        })?;
        *body = std::mem::take(&mut *body).select(self.selected);
        Ok(body)
    }

    fn configured(&self, ruby: &Ruby, update: impl FnOnce(Tabs<'static>) -> Tabs<'static>) -> Result<Self, Error> {
        let copy = self.positioned(ruby)?.clone();
        Ok(Self { body: Arc::new(Mutex::new(update(copy))), selected: self.selected })
    }

    fn block(ruby: &Ruby, rb_self: &Self, block: &RBlock) -> Result<Self, Error> {
        rb_self.configured(ruby, |tabs| tabs.block(block.0.clone()))
    }

    fn select(&self, selected: Option<usize>) -> Self {
        Self { body: self.body.clone(), selected }
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let style = style_from_value(ruby, style)?;
        rb_self.configured(ruby, |tabs| tabs.style(style))
    }

    fn highlight_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let style = style_from_value(ruby, style)?;
        rb_self.configured(ruby, |tabs| tabs.highlight_style(style))
    }

    fn divider(ruby: &Ruby, rb_self: &Self, divider: String) -> Result<Self, Error> {
        rb_self.configured(ruby, |tabs| tabs.divider(divider))
    }

    fn padding(ruby: &Ruby, rb_self: &Self, left: String, right: String) -> Result<Self, Error> {
        rb_self.configured(ruby, |tabs| tabs.padding(left, right))
    }

    fn render(ruby: &Ruby, rb_self: &Self, area: &RRect, buffer: &RBuffer) -> Result<(), Error> {
        Widget::render(&*rb_self.positioned(ruby)?, area.0, &mut buffer.0.borrow_mut());
        Ok(())
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Tabs>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Gauge", free_immediately, size)]
#[derive(Clone)]
pub struct RGauge(pub Gauge<'static>);

unsafe impl Send for RGauge {}

impl RGauge {
    fn new() -> Self {
        Self(Gauge::default())
    }

    fn block(&self, block: &RBlock) -> Self {
        Self(self.0.clone().block(block.0.clone()))
    }

    fn percent(&self, percent: u16) -> Self {
        Self(self.0.clone().percent(percent))
    }

    fn ratio(&self, ratio: f64) -> Self {
        Self(self.0.clone().ratio(ratio))
    }

    fn label(&self, label: String) -> Self {
        Self(self.0.clone().label(label))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn gauge_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().gauge_style(style_from_value(ruby, style)?)))
    }

    fn use_unicode(&self, unicode: bool) -> Self {
        Self(self.0.clone().use_unicode(unicode))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Gauge>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::LineGauge", free_immediately, size)]
#[derive(Clone)]
pub struct RLineGauge(pub LineGauge<'static>);

unsafe impl Send for RLineGauge {}

impl RLineGauge {
    fn new() -> Self {
        Self(LineGauge::default())
    }

    fn block(&self, block: &RBlock) -> Self {
        Self(self.0.clone().block(block.0.clone()))
    }

    fn ratio(&self, ratio: f64) -> Self {
        Self(self.0.clone().ratio(ratio))
    }

    fn label(&self, label: String) -> Self {
        Self(self.0.clone().label(label))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn filled_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().filled_style(style_from_value(ruby, style)?)))
    }

    fn unfilled_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().unfilled_style(style_from_value(ruby, style)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::LineGauge>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Clear", free_immediately, size)]
#[derive(Clone)]
pub struct RClear(pub Clear);

impl RClear {
    fn new() -> Self {
        Self(Clear)
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.0.clone().render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Clear>".to_string()
    }
}

fn scrollbar_orientation_from_symbol(
    ruby: &Ruby,
    symbol: Symbol,
) -> Result<ScrollbarOrientation, Error> {
    match symbol.name()?.as_ref() {
        "vertical_right" => Ok(ScrollbarOrientation::VerticalRight),
        "vertical_left" => Ok(ScrollbarOrientation::VerticalLeft),
        "horizontal_bottom" => Ok(ScrollbarOrientation::HorizontalBottom),
        "horizontal_top" => Ok(ScrollbarOrientation::HorizontalTop),
        other => Err(Error::new(
            ruby.exception_arg_error(),
            format!("unknown scrollbar orientation {other:?}"),
        )),
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Row", free_immediately, size)]
#[derive(Clone)]
pub struct RRow(pub Row<'static>);

impl RRow {
    fn new(ruby: &Ruby, cells: RArray) -> Result<Self, Error> {
        let mut texts = Vec::with_capacity(cells.len());
        for index in 0..cells.len() {
            let value: Value = cells.entry(index as isize)?;
            texts.push(text_from_value(ruby, value)?);
        }
        Ok(Self(Row::new(texts)))
    }

    fn height(&self, height: u16) -> Self {
        Self(self.0.clone().height(height))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Row>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::TableState", free_immediately, size)]
pub struct RTableState(pub RefCell<TableState>);

impl RTableState {
    fn new() -> Self {
        Self(RefCell::new(TableState::new()))
    }

    fn selected(&self) -> Option<usize> {
        self.0.borrow().selected()
    }

    fn selected_column(&self) -> Option<usize> {
        self.0.borrow().selected_column()
    }

    fn offset(&self) -> usize {
        self.0.borrow().offset()
    }

    fn set_offset(&self, offset: usize) {
        *self.0.borrow_mut().offset_mut() = offset;
    }

    fn select(&self, index: Option<usize>) {
        self.0.borrow_mut().select(index);
    }

    fn select_column(&self, index: Option<usize>) {
        self.0.borrow_mut().select_column(index);
    }

    fn select_next(&self) {
        self.0.borrow_mut().select_next();
    }

    fn select_previous(&self) {
        self.0.borrow_mut().select_previous();
    }

    fn select_first(&self) {
        self.0.borrow_mut().select_first();
    }

    fn select_last(&self) {
        self.0.borrow_mut().select_last();
    }

    fn select_next_column(&self) {
        self.0.borrow_mut().select_next_column();
    }

    fn select_previous_column(&self) {
        self.0.borrow_mut().select_previous_column();
    }

    fn select_first_column(&self) {
        self.0.borrow_mut().select_first_column();
    }

    fn select_last_column(&self) {
        self.0.borrow_mut().select_last_column();
    }
}

fn rows_vec(ruby: &Ruby, array: RArray) -> Result<Vec<Row<'static>>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let value: Value = array.entry(index as isize)?;
        if let Some(cells) = RArray::from_value(value) {
            out.push(RRow::new(ruby, cells)?.0);
        } else {
            out.push(<&RRow>::try_convert(value)?.0.clone());
        }
    }
    Ok(out)
}

fn constraints_vec(array: RArray) -> Result<Vec<ratatui::layout::Constraint>, Error> {
    let mut out = Vec::with_capacity(array.len());
    for index in 0..array.len() {
        let constraint: &RConstraint = array.entry(index as isize)?;
        out.push(constraint.0);
    }
    Ok(out)
}

#[magnus::wrap(class = "Ratatui::Widgets::Table", free_immediately, size)]
#[derive(Clone)]
pub struct RTable(pub Table<'static>);

unsafe impl Send for RTable {}

impl RTable {
    fn new(ruby: &Ruby, rows: RArray, widths: RArray) -> Result<Self, Error> {
        Ok(Self(Table::new(rows_vec(ruby, rows)?, constraints_vec(widths)?)))
    }

    fn header(&self, header: &RRow) -> Self {
        Self(self.0.clone().header(header.0.clone()))
    }

    fn footer(&self, footer: &RRow) -> Self {
        Self(self.0.clone().footer(footer.0.clone()))
    }

    fn block(&self, block: &RBlock) -> Self {
        Self(self.0.clone().block(block.0.clone()))
    }

    fn column_spacing(&self, spacing: u16) -> Self {
        Self(self.0.clone().column_spacing(spacing))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn row_highlight_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().row_highlight_style(style_from_value(ruby, style)?)))
    }

    fn column_highlight_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().column_highlight_style(style_from_value(ruby, style)?)))
    }

    fn cell_highlight_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().cell_highlight_style(style_from_value(ruby, style)?)))
    }

    fn highlight_symbol(ruby: &Ruby, rb_self: &Self, symbol: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().highlight_symbol(text_from_value(ruby, symbol)?)))
    }

    fn highlight_spacing(ruby: &Ruby, rb_self: &Self, spacing: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().highlight_spacing(highlight_spacing_from_symbol(ruby, spacing)?)))
    }

    fn flex(ruby: &Ruby, rb_self: &Self, flex: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().flex(flex_from_symbol(ruby, flex)?)))
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        Widget::render(&self.0, area.0, &mut buffer.0.borrow_mut());
    }

    fn render_stateful(&self, area: &RRect, buffer: &RBuffer, state: &RTableState) {
        StatefulWidget::render(
            &self.0,
            area.0,
            &mut buffer.0.borrow_mut(),
            &mut state.0.borrow_mut(),
        );
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Table>".to_string()
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::ScrollbarState", free_immediately, size)]
pub struct RScrollbarState(pub RefCell<ScrollbarState>);

impl RScrollbarState {
    fn new(content_length: usize) -> Self {
        Self(RefCell::new(ScrollbarState::new(content_length)))
    }

    fn position(&self, position: usize) {
        let next = self.0.borrow().position(position);
        *self.0.borrow_mut() = next;
    }

    fn get_position(&self) -> usize {
        self.0.borrow().get_position()
    }

    fn content_length(&self, content_length: usize) {
        let next = self.0.borrow().content_length(content_length);
        *self.0.borrow_mut() = next;
    }

    fn viewport_content_length(&self, length: usize) {
        let next = self.0.borrow().viewport_content_length(length);
        *self.0.borrow_mut() = next;
    }

    fn prev(&self) {
        self.0.borrow_mut().prev();
    }

    fn next(&self) {
        self.0.borrow_mut().next();
    }

    fn first(&self) {
        self.0.borrow_mut().first();
    }

    fn last(&self) {
        self.0.borrow_mut().last();
    }
}

#[magnus::wrap(class = "Ratatui::Widgets::Scrollbar", free_immediately, size)]
#[derive(Clone)]
pub struct RScrollbar(pub Scrollbar<'static>);

impl RScrollbar {
    fn new(ruby: &Ruby, orientation: Symbol) -> Result<Self, Error> {
        Ok(Self(Scrollbar::new(scrollbar_orientation_from_symbol(ruby, orientation)?)))
    }

    fn orientation(ruby: &Ruby, rb_self: &Self, orientation: Symbol) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().orientation(scrollbar_orientation_from_symbol(ruby, orientation)?)))
    }

    fn style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().style(style_from_value(ruby, style)?)))
    }

    fn thumb_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().thumb_style(style_from_value(ruby, style)?)))
    }

    fn track_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().track_style(style_from_value(ruby, style)?)))
    }

    fn begin_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().begin_style(style_from_value(ruby, style)?)))
    }

    fn end_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        Ok(Self(rb_self.0.clone().end_style(style_from_value(ruby, style)?)))
    }

    fn render_stateful(&self, area: &RRect, buffer: &RBuffer, state: &RScrollbarState) {
        StatefulWidget::render(
            self.0.clone(),
            area.0,
            &mut buffer.0.borrow_mut(),
            &mut state.0.borrow_mut(),
        );
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Scrollbar>".to_string()
    }
}

/// Render whichever bound widget `value` wraps into `frame` at `area`. Extend
/// the chain as new stateless widgets are added.
pub(crate) fn render_to_frame(
    ruby: &Ruby,
    value: Value,
    area: Rect,
    frame: &mut Frame,
) -> Result<(), Error> {
    if magnus::RString::from_value(value).is_some() {
        frame.render_widget(Paragraph::new(String::try_convert(value)?), area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RBlock>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RParagraph>(ruby, &value)? {
        frame.render_widget(&*widget.positioned(ruby)?, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RList>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RTabs>(ruby, &value)? {
        frame.render_widget(&*widget.positioned(ruby)?, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RGauge>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RLineGauge>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RClear>(ruby, &value)? {
        frame.render_widget(widget.0.clone(), area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RTable>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RFill>(ruby, &value)? {
        frame.render_widget(widget.0.clone(), area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RLogo>(ruby, &value)? {
        frame.render_widget(widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<RMascot>(ruby, &value)? {
        frame.render_widget(widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<crate::charts::RBarChart>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(widget) = crate::text::typed::<crate::charts::RSparkline>(ruby, &value)? {
        frame.render_widget(&widget.0, area);
        return Ok(());
    }
    if let Some(chart) = crate::text::typed::<crate::chart::RChart>(ruby, &value)? {
        crate::chart::render_chart(chart, area, frame);
        return Ok(());
    }
    if let Some(canvas) = crate::text::typed::<crate::canvas::RCanvas>(ruby, &value)? {
        crate::canvas::render_canvas(canvas, area, frame);
        return Ok(());
    }
    if let Some(calendar) = crate::text::typed::<crate::calendar::RCalendar>(ruby, &value)? {
        crate::calendar::render_calendar(calendar, area, frame);
        return Ok(());
    }
    // Text-like values render as a Paragraph — ratatui implements Widget for
    // Text/Line/Span/&str, so accepting them here keeps ports faithful.
    if let Some(text) = crate::text::typed::<crate::text::RText>(ruby, &value)? {
        frame.render_widget(Paragraph::new(text.0.clone()), area);
        return Ok(());
    }
    if let Some(line) = crate::text::typed::<crate::text::RLine>(ruby, &value)? {
        frame.render_widget(Paragraph::new(line.0.clone()), area);
        return Ok(());
    }
    if let Some(span) = crate::text::typed::<crate::text::RSpan>(ruby, &value)? {
        frame.render_widget(Paragraph::new(span.0.clone()), area);
        return Ok(());
    }
    if let Ok(string) = String::try_convert(value) {
        frame.render_widget(Paragraph::new(string), area);
        return Ok(());
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a Ratatui widget",
    ))
}

/// Render a stateful widget into `frame`: List, Table, or Scrollbar with their
/// respective state objects.
pub(crate) fn render_stateful_to_frame(
    ruby: &Ruby,
    value: Value,
    area: Rect,
    state: Value,
    frame: &mut Frame,
) -> Result<(), Error> {
    if let Some(list) = crate::text::typed::<RList>(ruby, &value)? {
        let state = <&RListState>::try_convert(state).map_err(|_| {
            Error::new(ruby.exception_type_error(), "expected a Ratatui::Widgets::ListState")
        })?;
        frame.render_stateful_widget(&list.0, area, &mut state.0.borrow_mut());
        return Ok(());
    }
    if let Some(table) = crate::text::typed::<RTable>(ruby, &value)? {
        let state = <&RTableState>::try_convert(state).map_err(|_| {
            Error::new(ruby.exception_type_error(), "expected a Ratatui::Widgets::TableState")
        })?;
        frame.render_stateful_widget(&table.0, area, &mut state.0.borrow_mut());
        return Ok(());
    }
    if let Some(scrollbar) = crate::text::typed::<RScrollbar>(ruby, &value)? {
        let state = <&RScrollbarState>::try_convert(state).map_err(|_| {
            Error::new(ruby.exception_type_error(), "expected a Ratatui::Widgets::ScrollbarState")
        })?;
        frame.render_stateful_widget(scrollbar.0.clone(), area, &mut state.0.borrow_mut());
        return Ok(());
    }
    Err(Error::new(
        ruby.exception_type_error(),
        "expected a stateful Ratatui widget (List, Table, or Scrollbar)",
    ))
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();
    let widgets = module.define_module("Widgets")?;

    let block = widgets.define_class("Block", object)?;
    block.define_singleton_method("new", function!(RBlock::new, 0))?;
    block.define_singleton_method("bordered", function!(RBlock::bordered, 0))?;
    block.define_method("borders", method!(RBlock::borders, 1))?;
    block.define_method("border_type", method!(RBlock::border_type, 1))?;
    block.define_method("border_style", method!(RBlock::border_style, 1))?;
    block.define_method("style", method!(RBlock::style, 1))?;
    block.define_method("title", method!(RBlock::title, 1))?;
    block.define_method("title_top", method!(RBlock::title_top, 1))?;
    block.define_method("title_bottom", method!(RBlock::title_bottom, 1))?;
    block.define_method("title_alignment", method!(RBlock::title_alignment, 1))?;
    block.define_method("title_style", method!(RBlock::title_style, 1))?;
    block.define_method("padding", method!(RBlock::padding, 4))?;
    block.define_method("inner", method!(RBlock::inner, 1))?;
    block.define_method("shadow", method!(RBlock::shadow, 1))?;
    block.define_method("merge_borders", method!(RBlock::merge_borders, 1))?;
    block.define_method("render", method!(RBlock::render, 2))?;
    block.define_method("inspect", method!(RBlock::inspect, 0))?;

    let shadow = widgets.define_class("Shadow", object)?;
    shadow.define_singleton_method("overlay", function!(RShadow::overlay, 0))?;
    shadow.define_singleton_method("block", function!(RShadow::block, 0))?;
    shadow.define_singleton_method("light_shade", function!(RShadow::light_shade, 0))?;
    shadow.define_singleton_method("medium_shade", function!(RShadow::medium_shade, 0))?;
    shadow.define_singleton_method("dark_shade", function!(RShadow::dark_shade, 0))?;
    shadow.define_method("style", method!(RShadow::style, 1))?;
    shadow.define_method("offset", method!(RShadow::offset, 2))?;
    shadow.define_method("inspect", method!(RShadow::inspect, 0))?;

    let fill = widgets.define_class("Fill", object)?;
    fill.define_singleton_method("new", function!(RFill::new, 1))?;
    fill.define_method("symbol", method!(RFill::symbol, 1))?;
    fill.define_method("style", method!(RFill::style, 1))?;
    fill.define_method("render", method!(RFill::render, 2))?;
    fill.define_method("inspect", method!(RFill::inspect, 0))?;

    let logo = widgets.define_class("Logo", object)?;
    logo.define_singleton_method("new", function!(RLogo::new, 1))?;
    logo.define_singleton_method("tiny", function!(RLogo::tiny, 0))?;
    logo.define_singleton_method("small", function!(RLogo::small, 0))?;
    logo.define_method("size", method!(RLogo::size, 1))?;
    logo.define_method("render", method!(RLogo::render, 2))?;
    logo.define_method("inspect", method!(RLogo::inspect, 0))?;

    let mascot = widgets.define_class("Mascot", object)?;
    mascot.define_singleton_method("new", function!(RMascot::new, 0))?;
    mascot.define_method("set_eye", method!(RMascot::set_eye, 1))?;
    mascot.define_method("render", method!(RMascot::render, 2))?;
    mascot.define_method("inspect", method!(RMascot::inspect, 0))?;

    let paragraph = widgets.define_class("Paragraph", object)?;
    paragraph.define_singleton_method("new", function!(RParagraph::new, 1))?;
    paragraph.define_method("block", method!(RParagraph::block, 1))?;
    paragraph.define_method("style", method!(RParagraph::style, 1))?;
    paragraph.define_method("alignment", method!(RParagraph::alignment, 1))?;
    paragraph.define_method("left_aligned", method!(RParagraph::left_aligned, 0))?;
    paragraph.define_method("centered", method!(RParagraph::centered, 0))?;
    paragraph.define_method("right_aligned", method!(RParagraph::right_aligned, 0))?;
    paragraph.define_method("wrap", method!(RParagraph::wrap, 1))?;
    paragraph.define_method("scroll", method!(RParagraph::scroll, 2))?;
    paragraph.define_method("render", method!(RParagraph::render, 2))?;
    paragraph.define_method("inspect", method!(RParagraph::inspect, 0))?;

    let list_item = widgets.define_class("ListItem", object)?;
    list_item.define_singleton_method("new", function!(RListItem::new, 1))?;
    list_item.define_method("style", method!(RListItem::style, 1))?;
    list_item.define_method("height", method!(RListItem::height, 0))?;
    list_item.define_method("width", method!(RListItem::width, 0))?;

    let list_state = widgets.define_class("ListState", object)?;
    list_state.define_singleton_method("new", function!(RListState::new, 0))?;
    list_state.define_method("selected", method!(RListState::selected, 0))?;
    list_state.define_method("offset", method!(RListState::offset, 0))?;
    list_state.define_method("offset=", method!(RListState::set_offset, 1))?;
    list_state.define_method("select", method!(RListState::select, 1))?;
    list_state.define_method("select_next", method!(RListState::select_next, 0))?;
    list_state.define_method("select_previous", method!(RListState::select_previous, 0))?;
    list_state.define_method("select_first", method!(RListState::select_first, 0))?;
    list_state.define_method("select_last", method!(RListState::select_last, 0))?;

    let list = widgets.define_class("List", object)?;
    list.define_singleton_method("new", function!(RList::new, 1))?;
    list.define_method("block", method!(RList::block, 1))?;
    list.define_method("style", method!(RList::style, 1))?;
    list.define_method("highlight_symbol", method!(RList::highlight_symbol, 1))?;
    list.define_method("highlight_style", method!(RList::highlight_style, 1))?;
    list.define_method("repeat_highlight_symbol", method!(RList::repeat_highlight_symbol, 1))?;
    list.define_method("highlight_spacing", method!(RList::highlight_spacing, 1))?;
    list.define_method("direction", method!(RList::direction, 1))?;
    list.define_method("scroll_padding", method!(RList::scroll_padding, 1))?;
    list.define_method("len", method!(RList::len, 0))?;
    list.define_method("render", method!(RList::render, 2))?;
    list.define_method("render_stateful", method!(RList::render_stateful, 3))?;
    list.define_method("inspect", method!(RList::inspect, 0))?;

    let tabs = widgets.define_class("Tabs", object)?;
    tabs.define_singleton_method("new", function!(RTabs::new, 1))?;
    tabs.define_method("block", method!(RTabs::block, 1))?;
    tabs.define_method("select", method!(RTabs::select, 1))?;
    tabs.define_method("style", method!(RTabs::style, 1))?;
    tabs.define_method("highlight_style", method!(RTabs::highlight_style, 1))?;
    tabs.define_method("divider", method!(RTabs::divider, 1))?;
    tabs.define_method("padding", method!(RTabs::padding, 2))?;
    tabs.define_method("render", method!(RTabs::render, 2))?;
    tabs.define_method("inspect", method!(RTabs::inspect, 0))?;

    let gauge = widgets.define_class("Gauge", object)?;
    gauge.define_singleton_method("new", function!(RGauge::new, 0))?;
    gauge.define_method("block", method!(RGauge::block, 1))?;
    gauge.define_method("percent", method!(RGauge::percent, 1))?;
    gauge.define_method("ratio", method!(RGauge::ratio, 1))?;
    gauge.define_method("label", method!(RGauge::label, 1))?;
    gauge.define_method("style", method!(RGauge::style, 1))?;
    gauge.define_method("gauge_style", method!(RGauge::gauge_style, 1))?;
    gauge.define_method("use_unicode", method!(RGauge::use_unicode, 1))?;
    gauge.define_method("render", method!(RGauge::render, 2))?;
    gauge.define_method("inspect", method!(RGauge::inspect, 0))?;

    let line_gauge = widgets.define_class("LineGauge", object)?;
    line_gauge.define_singleton_method("new", function!(RLineGauge::new, 0))?;
    line_gauge.define_method("block", method!(RLineGauge::block, 1))?;
    line_gauge.define_method("ratio", method!(RLineGauge::ratio, 1))?;
    line_gauge.define_method("label", method!(RLineGauge::label, 1))?;
    line_gauge.define_method("style", method!(RLineGauge::style, 1))?;
    line_gauge.define_method("filled_style", method!(RLineGauge::filled_style, 1))?;
    line_gauge.define_method("unfilled_style", method!(RLineGauge::unfilled_style, 1))?;
    line_gauge.define_method("render", method!(RLineGauge::render, 2))?;
    line_gauge.define_method("inspect", method!(RLineGauge::inspect, 0))?;

    let clear = widgets.define_class("Clear", object)?;
    clear.define_singleton_method("new", function!(RClear::new, 0))?;
    clear.define_method("render", method!(RClear::render, 2))?;
    clear.define_method("inspect", method!(RClear::inspect, 0))?;

    let row = widgets.define_class("Row", object)?;
    row.define_singleton_method("new", function!(RRow::new, 1))?;
    row.define_method("height", method!(RRow::height, 1))?;
    row.define_method("style", method!(RRow::style, 1))?;
    row.define_method("inspect", method!(RRow::inspect, 0))?;

    let table_state = widgets.define_class("TableState", object)?;
    table_state.define_singleton_method("new", function!(RTableState::new, 0))?;
    table_state.define_method("selected", method!(RTableState::selected, 0))?;
    table_state.define_method("selected_column", method!(RTableState::selected_column, 0))?;
    table_state.define_method("offset", method!(RTableState::offset, 0))?;
    table_state.define_method("offset=", method!(RTableState::set_offset, 1))?;
    table_state.define_method("select", method!(RTableState::select, 1))?;
    table_state.define_method("select_column", method!(RTableState::select_column, 1))?;
    table_state.define_method("select_next", method!(RTableState::select_next, 0))?;
    table_state.define_method("select_previous", method!(RTableState::select_previous, 0))?;
    table_state.define_method("select_first", method!(RTableState::select_first, 0))?;
    table_state.define_method("select_last", method!(RTableState::select_last, 0))?;
    table_state.define_method("select_next_column", method!(RTableState::select_next_column, 0))?;
    table_state.define_method("select_previous_column", method!(RTableState::select_previous_column, 0))?;
    table_state.define_method("select_first_column", method!(RTableState::select_first_column, 0))?;
    table_state.define_method("select_last_column", method!(RTableState::select_last_column, 0))?;

    let table = widgets.define_class("Table", object)?;
    table.define_singleton_method("new", function!(RTable::new, 2))?;
    table.define_method("header", method!(RTable::header, 1))?;
    table.define_method("footer", method!(RTable::footer, 1))?;
    table.define_method("block", method!(RTable::block, 1))?;
    table.define_method("column_spacing", method!(RTable::column_spacing, 1))?;
    table.define_method("style", method!(RTable::style, 1))?;
    table.define_method("row_highlight_style", method!(RTable::row_highlight_style, 1))?;
    table.define_method("column_highlight_style", method!(RTable::column_highlight_style, 1))?;
    table.define_method("cell_highlight_style", method!(RTable::cell_highlight_style, 1))?;
    table.define_method("highlight_symbol", method!(RTable::highlight_symbol, 1))?;
    table.define_method("highlight_spacing", method!(RTable::highlight_spacing, 1))?;
    table.define_method("flex", method!(RTable::flex, 1))?;
    table.define_method("render", method!(RTable::render, 2))?;
    table.define_method("render_stateful", method!(RTable::render_stateful, 3))?;
    table.define_method("inspect", method!(RTable::inspect, 0))?;

    let scrollbar_state = widgets.define_class("ScrollbarState", object)?;
    scrollbar_state.define_singleton_method("new", function!(RScrollbarState::new, 1))?;
    scrollbar_state.define_method("position", method!(RScrollbarState::position, 1))?;
    scrollbar_state.define_method("get_position", method!(RScrollbarState::get_position, 0))?;
    scrollbar_state.define_method("content_length", method!(RScrollbarState::content_length, 1))?;
    scrollbar_state.define_method("viewport_content_length", method!(RScrollbarState::viewport_content_length, 1))?;
    scrollbar_state.define_method("prev", method!(RScrollbarState::prev, 0))?;
    scrollbar_state.define_method("next", method!(RScrollbarState::next, 0))?;
    scrollbar_state.define_method("first", method!(RScrollbarState::first, 0))?;
    scrollbar_state.define_method("last", method!(RScrollbarState::last, 0))?;

    let scrollbar = widgets.define_class("Scrollbar", object)?;
    scrollbar.define_singleton_method("new", function!(RScrollbar::new, 1))?;
    scrollbar.define_method("orientation", method!(RScrollbar::orientation, 1))?;
    scrollbar.define_method("style", method!(RScrollbar::style, 1))?;
    scrollbar.define_method("thumb_style", method!(RScrollbar::thumb_style, 1))?;
    scrollbar.define_method("track_style", method!(RScrollbar::track_style, 1))?;
    scrollbar.define_method("begin_style", method!(RScrollbar::begin_style, 1))?;
    scrollbar.define_method("end_style", method!(RScrollbar::end_style, 1))?;
    scrollbar.define_method("render_stateful", method!(RScrollbar::render_stateful, 3))?;
    scrollbar.define_method("inspect", method!(RScrollbar::inspect, 0))?;

    Ok(())
}

#[cfg(test)]
#[test]
fn tab_selections_share_titles() {
    let tabs = RTabs { body: Arc::new(Mutex::new(Tabs::new(["a", "b"]))), selected: Some(0) };
    let next = tabs.select(Some(1));
    assert!(Arc::ptr_eq(&tabs.body, &next.body));
}
