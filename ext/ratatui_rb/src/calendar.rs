//! Bindings for the calendar widget (`Monthly`).
//!
//! Monthly views borrow a shared event store. Only adding an event copies it.
#![allow(clippy::wrong_self_convention)]

use std::sync::Arc;

use magnus::{function, method, prelude::*, Error, RModule, Ruby, Value};
use ratatui::style::Style;
use ratatui::widgets::calendar::{CalendarEventStore, Monthly};
use ratatui::widgets::{Block, Widget};
use time::{Date, Month};

use crate::buffer::RBuffer;
use crate::geometry::RRect;
use crate::style::style_from_value;
use crate::widgets::RBlock;

fn make_date(ruby: &Ruby, year: i32, month: u8, day: u8) -> Result<Date, Error> {
    let month = Month::try_from(month).map_err(|_| {
        Error::new(ruby.exception_arg_error(), format!("invalid month {month} (expected 1..12)"))
    })?;
    Date::from_calendar_date(year, month, day).map_err(|_| {
        Error::new(
            ruby.exception_arg_error(),
            format!("invalid date {year}-{month:?}-{day}"),
        )
    })
}

#[derive(Clone)]
struct CalendarData {
    display_date: Date,
    events: Arc<CalendarEventStore>,
    show_surrounding: Option<Style>,
    show_weekdays_header: Option<Style>,
    show_month_header: Option<Style>,
    default_style: Option<Style>,
    block: Option<Block<'static>>,
}

#[magnus::wrap(class = "Ratatui::Widgets::Calendar", free_immediately, size)]
#[derive(Clone)]
pub struct RCalendar(CalendarData);

unsafe impl Send for RCalendar {}

impl RCalendar {
    fn new(ruby: &Ruby, year: i32, month: u8, day: u8) -> Result<Self, Error> {
        Ok(Self(CalendarData {
            display_date: make_date(ruby, year, month, day)?,
            events: Arc::default(),
            show_surrounding: None,
            show_weekdays_header: None,
            show_month_header: None,
            default_style: None,
            block: None,
        }))
    }

    fn add_event(ruby: &Ruby, rb_self: &Self, year: i32, month: u8, day: u8, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        let date = make_date(ruby, year, month, day)?;
        let style = style_from_value(ruby, style)?;
        Arc::make_mut(&mut data.events).add(date, style);
        Ok(Self(data))
    }

    fn show_surrounding(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.show_surrounding = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn show_weekdays_header(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.show_weekdays_header = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn show_month_header(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.show_month_header = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn default_style(ruby: &Ruby, rb_self: &Self, style: Value) -> Result<Self, Error> {
        let mut data = rb_self.0.clone();
        data.default_style = Some(style_from_value(ruby, style)?);
        Ok(Self(data))
    }

    fn block(&self, block: &RBlock) -> Self {
        let mut data = self.0.clone();
        data.block = Some(block.0.clone());
        Self(data)
    }

    fn build_and_render(&self, area: ratatui::layout::Rect, buffer: &mut ratatui::buffer::Buffer) {
        let mut monthly = Monthly::new(self.0.display_date, self.0.events.as_ref());
        if let Some(style) = self.0.show_surrounding {
            monthly = monthly.show_surrounding(style);
        }
        if let Some(style) = self.0.show_weekdays_header {
            monthly = monthly.show_weekdays_header(style);
        }
        if let Some(style) = self.0.show_month_header {
            monthly = monthly.show_month_header(style);
        }
        if let Some(style) = self.0.default_style {
            monthly = monthly.default_style(style);
        }
        if let Some(block) = &self.0.block {
            monthly = monthly.block(block.clone());
        }
        monthly.render(area, buffer);
    }

    fn render(&self, area: &RRect, buffer: &RBuffer) {
        self.build_and_render(area.0, &mut buffer.0.borrow_mut());
    }

    fn inspect(&self) -> String {
        "#<Ratatui::Widgets::Calendar>".to_string()
    }
}

/// Render an RCalendar into a frame's buffer via a Widget adapter (the frame's
/// buffer is private).
pub(crate) fn render_calendar(calendar: &RCalendar, area: ratatui::layout::Rect, frame: &mut ratatui::Frame) {
    frame.render_widget(CalendarAdapter { calendar }, area);
}

struct CalendarAdapter<'a> {
    calendar: &'a RCalendar,
}

impl Widget for CalendarAdapter<'_> {
    fn render(self, area: ratatui::layout::Rect, buffer: &mut ratatui::buffer::Buffer) {
        self.calendar.build_and_render(area, buffer);
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();
    let widgets = module.define_module("Widgets")?;

    let calendar = widgets.define_class("Calendar", object)?;
    calendar.define_singleton_method("new", function!(RCalendar::new, 3))?;
    calendar.define_method("add_event", method!(RCalendar::add_event, 4))?;
    calendar.define_method("show_surrounding", method!(RCalendar::show_surrounding, 1))?;
    calendar.define_method("show_weekdays_header", method!(RCalendar::show_weekdays_header, 1))?;
    calendar.define_method("show_month_header", method!(RCalendar::show_month_header, 1))?;
    calendar.define_method("default_style", method!(RCalendar::default_style, 1))?;
    calendar.define_method("block", method!(RCalendar::block, 1))?;
    calendar.define_method("render", method!(RCalendar::render, 2))?;
    calendar.define_method("inspect", method!(RCalendar::inspect, 0))?;

    Ok(())
}

#[cfg(test)]
#[test]
fn calendar_variants_share_events() {
    let calendar = CalendarData {
        display_date: Date::MIN,
        events: Arc::default(),
        show_surrounding: None,
        show_weekdays_header: None,
        show_month_header: None,
        default_style: None,
        block: None,
    };
    let copy = calendar.clone();
    assert!(std::ptr::eq(&*calendar.events, &*copy.events));
}
