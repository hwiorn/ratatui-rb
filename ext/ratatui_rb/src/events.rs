//! Bindings for crossterm input events, exposed as plain Ruby Hashes.
//!
//! `Ratatui::Events.poll(timeout_ms)` reports whether an event is waiting;
//! `Ratatui::Events.read` blocks for the next one and returns a Hash such as
//! `{ type: :key, key: "q", modifiers: [:ctrl], kind: :press }`. Both wait with
//! the GVL released.

use std::ffi::c_void;
use std::panic::{self, AssertUnwindSafe};
use std::thread;
use std::time::{Duration, Instant};

use std::io::{self, stdout};

use magnus::{function, prelude::*, Error, IntoValue, RArray, RHash, RModule, Ruby, Value};
use ratatui::crossterm::event::{
    self, ColorScheme, DisableMouseCapture, EnableMouseCapture, Event, KeyCode, KeyEventKind,
    KeyModifiers, MouseButton, MouseEventKind,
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
        Event::ColorSchemeChanged(scheme) => {
            let name = match scheme {
                ColorScheme::Dark => "dark",
                ColorScheme::Light => "light",
            };
            hash.aset(type_key, ruby.to_symbol("color_scheme_changed"))?;
            hash.aset(ruby.to_symbol("scheme"), ruby.to_symbol(name))?;
        }
        Event::BackgroundColor(r, g, b) => {
            hash.aset(type_key, ruby.to_symbol("background_color"))?;
            hash.aset(ruby.to_symbol("r"), r)?;
            hash.aset(ruby.to_symbol("g"), g)?;
            hash.aset(ruby.to_symbol("b"), b)?;
        }
    }
    Ok(hash)
}

/// Longest stretch a wait stays outside the GVL before it looks for interrupts.
const WAIT_SLICE: Duration = Duration::from_millis(50);
/// crossterm's `use-dev-tty` source returns from a zero wait before it looks at
/// any input, so no wait is shorter than this.
const SHORTEST_WAIT: Duration = Duration::from_millis(1);

fn runtime_error(ruby: &Ruby, error: io::Error) -> Error {
    Error::new(ruby.exception_runtime_error(), error.to_string())
}

/// Runs `work` with the GVL released. `None` means an interrupt was already
/// pending and `work` did not run. `Send` keeps Ruby values out of `work`.
pub(crate) fn without_gvl<F, T>(work: F) -> Option<T>
where
    F: FnOnce() -> T + Send,
{
    struct Call<F, T> {
        work: Option<F>,
        result: Option<thread::Result<T>>,
    }

    unsafe extern "C" fn run<F: FnOnce() -> T, T>(call: *mut c_void) -> *mut c_void {
        // SAFETY: `call` is the `Call<F, T>` that `without_gvl` passes together
        // with this instantiation of `run`. It lives on that caller's stack until
        // the call returns, and the caller does not touch it in the meantime.
        let call = unsafe { &mut *call.cast::<Call<F, T>>() };
        if let Some(work) = call.work.take() {
            // A panic must not unwind into Ruby's C frames.
            call.result = Some(panic::catch_unwind(AssertUnwindSafe(work)));
        }
        std::ptr::null_mut()
    }

    let mut call = Call { work: Some(work), result: None };
    // SAFETY: this thread holds the GVL, as the function requires, and `run`
    // matches the pointer passed with it. `run` calls no Ruby API. The `gvl2`
    // form returns here even when interrupted, so no Ruby exception jumps over
    // this frame.
    //
    // There is no unblock function, so an interrupt waits until `work` returns: a
    // wait slice within `WAIT_SLICE`, the keyboard query within crossterm's 2 s,
    // or never on a terminal that answers only the flags part of it.
    unsafe {
        rb_sys::rb_thread_call_without_gvl2(
            Some(run::<F, T>),
            std::ptr::from_mut(&mut call).cast(),
            None,
            std::ptr::null_mut(),
        );
    }
    match call.result? {
        Ok(value) => Some(value),
        Err(payload) => panic::resume_unwind(payload),
    }
}

/// Waits without the GVL until crossterm has an event queued or `deadline`
/// passes. Nothing is taken from the queue here: events are read only with the
/// GVL held, so no other Ruby thread can take one between the check and the read.
fn wait(ruby: &Ruby, deadline: Option<Instant>) -> Result<bool, Error> {
    loop {
        let slice = deadline.map_or(WAIT_SLICE, |end| {
            end.saturating_duration_since(Instant::now()).clamp(SHORTEST_WAIT, WAIT_SLICE)
        });
        let waited = without_gvl(move || event::poll(slice));
        match waited {
            Some(Ok(true)) => return Ok(true),
            Some(Ok(false)) if deadline.is_some_and(|end| Instant::now() >= end) => return Ok(false),
            Some(Err(error)) => return Err(runtime_error(ruby, error)),
            Some(Ok(false)) | None => ruby.thread_check_ints()?,
        }
    }
}

fn poll(ruby: &Ruby, timeout_ms: u64) -> Result<bool, Error> {
    crate::input_reader::prepare().map_err(|error| runtime_error(ruby, error))?;
    // No deadline for a timeout past what the clock can hold.
    wait(ruby, Instant::now().checked_add(Duration::from_millis(timeout_ms)))
}

fn read(ruby: &Ruby) -> Result<RHash, Error> {
    crate::input_reader::prepare().map_err(|error| runtime_error(ruby, error))?;
    loop {
        // A zero wait looks only at the queue and reads nothing from the terminal.
        if event::poll(Duration::ZERO).map_err(|error| runtime_error(ruby, error))? {
            let event = event::read().map_err(|error| runtime_error(ruby, error))?;
            return event_to_hash(ruby, event);
        }
        wait(ruby, None)?;
    }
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
