//! Bindings for crossterm input events, exposed as plain Ruby Hashes.
//!
//! `Ratatui::Events.poll(timeout_ms)` reports whether an event is waiting;
//! `Ratatui::Events.read` blocks for the next one and returns a Hash such as
//! `{ type: :key, key: "q", modifiers: [:ctrl], kind: :press }`.

use std::time::Duration;

use std::io::stdout;

use magnus::{function, prelude::*, Error, IntoValue, RArray, RHash, RModule, Ruby, Value};
use ratatui::crossterm::event::{
    self, DisableMouseCapture, EnableMouseCapture, Event, KeyCode, KeyEventKind, KeyModifiers,
    MouseButton, MouseEventKind,
};
use ratatui::crossterm::execute;

fn modifiers_array(ruby: &Ruby, modifiers: KeyModifiers) -> Result<RArray, Error> {
    let array = ruby.ary_new();
    if modifiers.contains(KeyModifiers::SHIFT) {
        array.push(ruby.to_symbol("shift"))?;
    }
    if modifiers.contains(KeyModifiers::CONTROL) {
        array.push(ruby.to_symbol("ctrl"))?;
    }
    if modifiers.contains(KeyModifiers::ALT) {
        array.push(ruby.to_symbol("alt"))?;
    }
    if modifiers.contains(KeyModifiers::SUPER) {
        array.push(ruby.to_symbol("super"))?;
    }
    if modifiers.contains(KeyModifiers::HYPER) {
        array.push(ruby.to_symbol("hyper"))?;
    }
    if modifiers.contains(KeyModifiers::META) {
        array.push(ruby.to_symbol("meta"))?;
    }
    Ok(array)
}

fn key_code_value(ruby: &Ruby, code: KeyCode) -> Value {
    let named = |name: &str| ruby.to_symbol(name).into_value_with(ruby);
    match code {
        KeyCode::Char(c) => c.to_string().into_value_with(ruby),
        KeyCode::F(n) => ruby.to_symbol(format!("f{n}")).into_value_with(ruby),
        KeyCode::Enter => named("enter"),
        KeyCode::Esc => named("esc"),
        KeyCode::Backspace => named("backspace"),
        KeyCode::Left => named("left"),
        KeyCode::Right => named("right"),
        KeyCode::Up => named("up"),
        KeyCode::Down => named("down"),
        KeyCode::Home => named("home"),
        KeyCode::End => named("end"),
        KeyCode::PageUp => named("page_up"),
        KeyCode::PageDown => named("page_down"),
        KeyCode::Tab => named("tab"),
        KeyCode::BackTab => named("back_tab"),
        KeyCode::Delete => named("delete"),
        KeyCode::Insert => named("insert"),
        KeyCode::Null => named("null"),
        KeyCode::CapsLock => named("caps_lock"),
        KeyCode::ScrollLock => named("scroll_lock"),
        KeyCode::NumLock => named("num_lock"),
        KeyCode::PrintScreen => named("print_screen"),
        KeyCode::Pause => named("pause"),
        KeyCode::Menu => named("menu"),
        KeyCode::KeypadBegin => named("keypad_begin"),
        _ => named("unknown"),
    }
}

fn key_kind_name(kind: KeyEventKind) -> &'static str {
    match kind {
        KeyEventKind::Press => "press",
        KeyEventKind::Repeat => "repeat",
        KeyEventKind::Release => "release",
    }
}

fn mouse_action(ruby: &Ruby, kind: MouseEventKind) -> (Value, Value) {
    let button_name = |button: MouseButton| match button {
        MouseButton::Left => "left",
        MouseButton::Right => "right",
        MouseButton::Middle => "middle",
    };
    let sym = |name: &str| ruby.to_symbol(name).into_value_with(ruby);
    match kind {
        MouseEventKind::Down(button) => (sym("down"), sym(button_name(button))),
        MouseEventKind::Up(button) => (sym("up"), sym(button_name(button))),
        MouseEventKind::Drag(button) => (sym("drag"), sym(button_name(button))),
        MouseEventKind::Moved => (sym("moved"), ().into_value_with(ruby)),
        MouseEventKind::ScrollDown => (sym("scroll_down"), ().into_value_with(ruby)),
        MouseEventKind::ScrollUp => (sym("scroll_up"), ().into_value_with(ruby)),
        MouseEventKind::ScrollLeft => (sym("scroll_left"), ().into_value_with(ruby)),
        MouseEventKind::ScrollRight => (sym("scroll_right"), ().into_value_with(ruby)),
    }
}

fn event_to_hash(ruby: &Ruby, event: Event) -> Result<RHash, Error> {
    let hash = ruby.hash_new();
    let type_key = ruby.to_symbol("type");
    match event {
        Event::Key(key) => {
            hash.aset(type_key, ruby.to_symbol("key"))?;
            hash.aset(ruby.to_symbol("key"), key_code_value(ruby, key.code))?;
            hash.aset(ruby.to_symbol("modifiers"), modifiers_array(ruby, key.modifiers)?)?;
            hash.aset(ruby.to_symbol("kind"), ruby.to_symbol(key_kind_name(key.kind)))?;
        }
        Event::Mouse(mouse) => {
            let (action, button) = mouse_action(ruby, mouse.kind);
            hash.aset(type_key, ruby.to_symbol("mouse"))?;
            hash.aset(ruby.to_symbol("action"), action)?;
            hash.aset(ruby.to_symbol("button"), button)?;
            hash.aset(ruby.to_symbol("column"), mouse.column)?;
            hash.aset(ruby.to_symbol("row"), mouse.row)?;
            hash.aset(ruby.to_symbol("modifiers"), modifiers_array(ruby, mouse.modifiers)?)?;
        }
        Event::Resize(width, height) => {
            hash.aset(type_key, ruby.to_symbol("resize"))?;
            hash.aset(ruby.to_symbol("width"), width)?;
            hash.aset(ruby.to_symbol("height"), height)?;
        }
        Event::FocusGained => {
            hash.aset(type_key, ruby.to_symbol("focus_gained"))?;
        }
        Event::FocusLost => {
            hash.aset(type_key, ruby.to_symbol("focus_lost"))?;
        }
        Event::Paste(text) => {
            hash.aset(type_key, ruby.to_symbol("paste"))?;
            hash.aset(ruby.to_symbol("text"), text)?;
        }
    }
    Ok(hash)
}

/// crossterm's `use-dev-tty` source returns from a zero wait before it looks at
/// any input, so `poll(0)` waits this long instead.
const ZERO_TIMEOUT_MS: u64 = 1;

fn poll(ruby: &Ruby, timeout_ms: u64) -> Result<bool, Error> {
    event::poll(Duration::from_millis(timeout_ms.max(ZERO_TIMEOUT_MS)))
        .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))
}

fn read(ruby: &Ruby) -> Result<RHash, Error> {
    let event =
        event::read().map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))?;
    event_to_hash(ruby, event)
}

fn enable_mouse(ruby: &Ruby) -> Result<(), Error> {
    execute!(stdout(), EnableMouseCapture)
        .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))
}

fn disable_mouse(ruby: &Ruby) -> Result<(), Error> {
    execute!(stdout(), DisableMouseCapture)
        .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))
}

pub fn init(_ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let events = module.define_module("Events")?;
    events.define_singleton_method("poll", function!(poll, 1))?;
    events.define_singleton_method("read", function!(read, 0))?;
    events.define_singleton_method("enable_mouse", function!(enable_mouse, 0))?;
    events.define_singleton_method("disable_mouse", function!(disable_mouse, 0))?;
    Ok(())
}
