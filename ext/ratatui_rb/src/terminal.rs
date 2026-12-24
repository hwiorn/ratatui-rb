//! Bindings for `Terminal` and the transient `Frame`.
//!
//! `Terminal` wraps either a real crossterm terminal (`Terminal.new`) or a
//! headless `TestBackend` (`Terminal.test`, for specs/CI). `Frame` is only
//! valid inside the `draw { |frame| ... }` block; a generation counter turns
//! any use after the block into a Ruby RuntimeError rather than undefined
//! behavior (the sole `unsafe` in this module is guarded by that counter).

use std::cell::{Cell, RefCell};
use std::io::{self, stdout, ErrorKind, Stdout, Write};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use magnus::{
    function,
    gc::Marker,
    method,
    prelude::*,
    scan_args::{get_kwargs, scan_args},
    value::Opaque,
    DataTypeFunctions, Error, RHash, RModule, Ruby, TypedData, Value,
};
use ratatui::backend::{Backend, CrosstermBackend, TestBackend};
use ratatui::crossterm::event::{
    DisableBracketedPaste, EnableBracketedPaste, KeyboardEnhancementFlags, PopKeyboardEnhancementFlags,
    PushKeyboardEnhancementFlags,
};
use ratatui::crossterm::terminal::{
    supports_keyboard_enhancement, BeginSynchronizedUpdate, EndSynchronizedUpdate,
};
use ratatui::crossterm::{execute, queue, Command};
use ratatui::text::Span;
use ratatui::{Frame, Terminal};

use crate::buffer::{RBuffer, RCell};
use crate::events::without_gvl;
use crate::geometry::{RRect, RSize};
use crate::style::style_from_value;
use crate::widgets;

#[derive(TypedData)]
#[magnus(class = "Ratatui::Frame", free_immediately, size, mark)]
pub struct RFrame {
    frame_addr: usize,
    created_gen: u64,
    gen: Arc<AtomicU64>,
    /// The fiber that runs the draw block. The frame is a local of ratatui's draw
    /// on that fiber's stack, so the stack has to live as long as this object,
    /// also when nothing else refers to a fiber suspended inside the block.
    fiber: Opaque<Value>,
}

impl DataTypeFunctions for RFrame {
    fn mark(&self, marker: &Marker) {
        marker.mark(self.fiber);
    }
}

impl RFrame {
    /// Returns the raw pointer to the yielded frame, after checking the
    /// generation counter. Callers dereference it in a local `unsafe` block.
    /// (Returning a `&mut` from `&self` here would be an aliasing hazard the
    /// `mut_from_ref` lint rightly rejects, so we hand back the pointer.)
    fn frame_ptr(&self, ruby: &Ruby) -> Result<*mut Frame<'static>, Error> {
        if self.gen.load(Ordering::SeqCst) != self.created_gen {
            return Err(Error::new(
                ruby.exception_runtime_error(),
                "Ratatui::Frame used outside of its draw block",
            ));
        }
        Ok(self.frame_addr as *mut Frame<'static>)
    }

    fn area(ruby: &Ruby, rb_self: &Self) -> Result<RRect, Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: the generation check in `frame_ptr` guarantees we are still
        // inside the draw block that yielded this frame; the borrow lives only
        // for this call and is not aliased.
        let frame = unsafe { &mut *ptr };
        Ok(RRect(frame.area()))
    }

    fn render_full(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<(), Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: same generation check and call-scoped borrow as render_widget.
        let frame = unsafe { &mut *ptr };
        let area = frame.area();
        match args {
            [widget] => widgets::render_to_frame(ruby, *widget, area, frame, || {
                rb_self.frame_ptr(ruby).map(drop)
            }),
            [widget, state] => widgets::render_stateful_to_frame(ruby, *widget, area, *state, frame),
            _ => Err(Error::new(ruby.exception_arg_error(), "expected a widget and optional state")),
        }
    }

    fn render_widget(ruby: &Ruby, rb_self: &Self, widget: Value, area: &RRect) -> Result<(), Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        widgets::render_to_frame(ruby, widget, area.0, frame, || {
            rb_self.frame_ptr(ruby).map(drop)
        })
    }

    fn render_stateful_widget(
        ruby: &Ruby,
        rb_self: &Self,
        widget: Value,
        area: &RRect,
        state: Value,
    ) -> Result<(), Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        widgets::render_stateful_to_frame(ruby, widget, area.0, state, frame)
    }

    fn set_cursor_position(ruby: &Ruby, rb_self: &Self, x: u16, y: u16) -> Result<(), Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        frame.set_cursor_position((x, y));
        Ok(())
    }

    fn cell(ruby: &Ruby, rb_self: &Self, x: i64, y: i64) -> Result<Option<RCell>, Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        let cell = position(x, y).and_then(|at| frame.buffer_mut().cell(at).cloned());
        Ok(cell.map(RCell))
    }

    fn set_cell_style(
        ruby: &Ruby,
        rb_self: &Self,
        x: i64,
        y: i64,
        style: Value,
    ) -> Result<(), Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        let style = style_from_value(ruby, style)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        let buffer = frame.buffer_mut();
        let Some((column, row)) = position(x, y).filter(|&at| buffer.cell(at).is_some()) else {
            return Err(Error::new(
                ruby.exception_arg_error(),
                format!("position ({x}, {y}) is outside the buffer area"),
            ));
        };
        // A two column character leaves a blank cell after it, which a terminal
        // never draws: the character takes its style from its first cell.
        if column > buffer.area.x && Span::raw(buffer[(column - 1, row)].symbol()).width() > 1 {
            buffer[(column - 1, row)].set_style(style);
        }
        buffer[(column, row)].set_style(style);
        Ok(())
    }
}

/// (x, y) as a buffer position, or None for coordinates no buffer can have.
fn position(x: i64, y: i64) -> Option<(u16, u16)> {
    Some((u16::try_from(x).ok()?, u16::try_from(y).ok()?))
}

enum TerminalKind {
    Crossterm(Terminal<CrosstermBackend<Stdout>>),
    Test(Terminal<TestBackend>),
}

#[magnus::wrap(class = "Ratatui::Terminal", free_immediately, size)]
pub struct RTerminal {
    inner: RefCell<TerminalKind>,
    closed: Cell<bool>,
    generation: Arc<AtomicU64>,
    bracketed_paste: Cell<bool>,
    keyboard_enhancement: Cell<bool>,
}

/// Switches a terminal mode: queues `command` unless `mode` already is `on`, then
/// sends what is queued. `mode` follows what was queued, not what was sent,
/// because queued bytes go out with any later flush: a command that failed to
/// send is still undone on close, and is never queued twice.
fn switch_mode(mode: &Cell<bool>, on: bool, command: impl Command) -> io::Result<()> {
    let mut out = stdout();
    // With the buffer empty there is room for the command, so it is queued whole
    // or not at all.
    out.flush()?;
    if mode.get() != on {
        queue!(out, command)?;
        mode.set(on);
    }
    out.flush()
}

/// Reads `draw`'s only argument, the keyword `synchronized:`. A call without
/// arguments returns early, so it allocates no keyword Hash.
fn synchronized_option(args: &[Value]) -> Result<bool, Error> {
    if args.is_empty() {
        return Ok(false);
    }
    let keywords = scan_args::<(), (), (), (), RHash, ()>(args)?.keywords;
    let options = get_kwargs::<_, (), (Option<bool>,), ()>(keywords, &[], &["synchronized"])?;
    Ok(options.optional.0.unwrap_or(false))
}

fn run_draw<B>(
    terminal: &mut Terminal<B>,
    ruby: &Ruby,
    generation: &Arc<AtomicU64>,
    block_result: &mut Result<(), Error>,
) -> Result<(), String>
where
    B: Backend,
    B::Error: core::fmt::Debug,
{
    terminal
        .draw(|frame| {
            let rframe = RFrame {
                frame_addr: frame as *mut Frame as usize,
                created_gen: generation.load(Ordering::SeqCst),
                gen: generation.clone(),
                fiber: ruby.fiber_current().as_value().into(),
            };
            *block_result = ruby.yield_value::<RFrame, Value>(rframe).map(|_| ());
            generation.fetch_add(1, Ordering::SeqCst);
        })
        .map_err(|error| format!("{error:?}"))?;
    Ok(())
}

impl RTerminal {
    fn new(ruby: &Ruby) -> Result<Self, Error> {
        let terminal = ratatui::try_init()
            .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))?;
        Ok(Self {
            inner: RefCell::new(TerminalKind::Crossterm(terminal)),
            closed: Cell::new(false),
            generation: Arc::new(AtomicU64::new(0)),
            bracketed_paste: Cell::new(false),
            keyboard_enhancement: Cell::new(false),
        })
    }

    fn test(ruby: &Ruby, width: u16, height: u16) -> Result<Self, Error> {
        let terminal = Terminal::new(TestBackend::new(width, height))
            .map_err(|error| Error::new(ruby.exception_runtime_error(), format!("{error:?}")))?;
        Ok(Self {
            inner: RefCell::new(TerminalKind::Test(terminal)),
            closed: Cell::new(false),
            generation: Arc::new(AtomicU64::new(0)),
            bracketed_paste: Cell::new(false),
            keyboard_enhancement: Cell::new(false),
        })
    }

    /// Guards operations that require a live terminal. After `close`, the
    /// crossterm modes have been restored globally, so further drawing would
    /// emit stray escape codes to a cooked-mode stdout; refuse it cleanly.
    fn access(&self, ruby: &Ruby) -> Result<std::cell::RefMut<'_, TerminalKind>, Error> {
        if self.closed.get() {
            return Err(Error::new(
                ruby.exception_runtime_error(),
                "Terminal is closed",
            ));
        }
        self.inner.try_borrow_mut()
            .map_err(|_| Error::new(ruby.exception_runtime_error(), Self::BUSY))
    }

    const BUSY: &'static str = "Terminal is busy inside a draw block";

    fn draw(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<(), Error> {
        let synchronized = synchronized_option(args)?;
        if !ruby.block_given() {
            return Err(Error::new(ruby.exception_arg_error(), "tried to create Proc object without a block"));
        }
        // Never reuse a generation number while an escaped frame might exist.
        if rb_self.generation.load(Ordering::SeqCst) == u64::MAX {
            return Err(Error::new(ruby.exception_runtime_error(), "frame generation exhausted"));
        }
        let mut block_result: Result<(), Error> = Ok(());
        let mut end_mark: io::Result<()> = Ok(());

        let outcome = {
            let mut inner = rb_self.access(ruby)?;
            match &mut *inner {
                // A test terminal has no screen to hold back, so only this one
                // is marked.
                TerminalKind::Crossterm(terminal) if synchronized => {
                    let drawn = execute!(stdout(), BeginSynchronizedUpdate)
                        .map_err(|error| format!("{error:?}"))
                        .and_then(|()| {
                            run_draw(terminal, ruby, &rb_self.generation, &mut block_result)
                        });
                    // Sent whatever failed before it: a terminal left inside an
                    // update keeps showing the old screen.
                    end_mark = execute!(stdout(), EndSynchronizedUpdate);
                    drawn
                }
                TerminalKind::Crossterm(terminal) => {
                    run_draw(terminal, ruby, &rb_self.generation, &mut block_result)
                }
                TerminalKind::Test(terminal) => {
                    run_draw(terminal, ruby, &rb_self.generation, &mut block_result)
                }
            }
        };

        outcome.map_err(|message| Error::new(ruby.exception_runtime_error(), message))?;
        // A failed end mark is reported last, so it never replaces what the
        // drawing or the block raised.
        block_result?;
        end_mark.map_err(|error| Error::new(ruby.exception_runtime_error(), format!("{error:?}")))
    }

    fn size(ruby: &Ruby, rb_self: &Self) -> Result<RSize, Error> {
        let inner = rb_self.access(ruby)?;
        let size = match &*inner {
            TerminalKind::Crossterm(terminal) => terminal.size().map_err(|e| format!("{e:?}")),
            TerminalKind::Test(terminal) => terminal.size().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))?;
        Ok(RSize(size))
    }

    fn clear(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        let mut inner = rb_self.access(ruby)?;
        match &mut *inner {
            TerminalKind::Crossterm(terminal) => terminal.clear().map_err(|e| format!("{e:?}")),
            TerminalKind::Test(terminal) => terminal.clear().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))
    }

    fn hide_cursor(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        let mut inner = rb_self.access(ruby)?;
        match &mut *inner {
            TerminalKind::Crossterm(terminal) => terminal.hide_cursor().map_err(|e| format!("{e:?}")),
            TerminalKind::Test(terminal) => terminal.hide_cursor().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))
    }

    fn show_cursor(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        let mut inner = rb_self.access(ruby)?;
        match &mut *inner {
            TerminalKind::Crossterm(terminal) => terminal.show_cursor().map_err(|e| format!("{e:?}")),
            TerminalKind::Test(terminal) => terminal.show_cursor().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))
    }

    fn snapshot<T>(&self, ruby: &Ruby, method: &str, read: impl FnOnce(&ratatui::buffer::Buffer) -> T) -> Result<T, Error> {
        let inner = self.access(ruby)?;
        match &*inner {
            TerminalKind::Test(terminal) => Ok(read(terminal.backend().buffer())),
            TerminalKind::Crossterm(_) => Err(Error::new(
                ruby.exception_runtime_error(),
                format!("Terminal#{method} is only available for test terminals"),
            )),
        }
    }

    fn cell(ruby: &Ruby, rb_self: &Self, x: u16, y: u16) -> Result<Option<RCell>, Error> {
        rb_self.snapshot(ruby, "cell", |buffer| buffer.cell((x, y)).cloned().map(RCell))
    }

    fn line(ruby: &Ruby, rb_self: &Self, y: u16) -> Result<Option<String>, Error> {
        rb_self.snapshot(ruby, "line", |buffer| {
            if y >= buffer.area.height {
                return None;
            }
            let width = usize::from(buffer.area.width);
            let start = usize::from(y) * width;
            buffer.content().get(start..start + width).map(RBuffer::row_string)
        })
    }

    fn lines(ruby: &Ruby, rb_self: &Self) -> Result<Vec<String>, Error> {
        rb_self.snapshot(ruby, "lines", RBuffer::snapshot_lines)
    }

    fn buffer(ruby: &Ruby, rb_self: &Self) -> Result<RBuffer, Error> {
        rb_self.snapshot(ruby, "buffer", |buffer| RBuffer(RefCell::new(buffer.clone())))
    }

    fn is_crossterm(&self, ruby: &Ruby) -> Result<bool, Error> {
        Ok(matches!(&*self.access(ruby)?, TerminalKind::Crossterm(_)))
    }

    /// A test terminal has no TTY to write to, so its modes stay off.
    fn set_mode(&self, ruby: &Ruby, mode: &Cell<bool>, on: bool, command: impl Command) -> Result<(), Error> {
        if self.is_crossterm(ruby)? {
            switch_mode(mode, on, command)
                .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))?;
        }
        Ok(())
    }

    fn enable_bracketed_paste(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        rb_self.set_mode(ruby, &rb_self.bracketed_paste, true, EnableBracketedPaste)
    }

    fn disable_bracketed_paste(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        rb_self.set_mode(ruby, &rb_self.bracketed_paste, false, DisableBracketedPaste)
    }

    fn enable_keyboard_enhancement(ruby: &Ruby, rb_self: &Self) -> Result<bool, Error> {
        if !rb_self.is_crossterm(ruby)? {
            return Ok(false);
        }
        if rb_self.keyboard_enhancement.get() {
            // The push of an earlier call may still be waiting to be sent.
            stdout()
                .flush()
                .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))?;
            return Ok(true);
        }
        crate::input_reader::prepare()
            .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))?;
        // The query waits up to 2 s for the terminal, so other threads run meanwhile.
        let answer = loop {
            match without_gvl(supports_keyboard_enhancement) {
                Some(answer) => break answer,
                None => ruby.thread_check_ints()?,
            }
        };
        let supported = match answer {
            Ok(supported) => supported,
            // crossterm reports a terminal that never answers the query as `Other`, after 2 s.
            Err(error) if error.kind() == ErrorKind::Other => false,
            Err(error) => return Err(Error::new(ruby.exception_runtime_error(), error.to_string())),
        };
        if supported {
            let flags = KeyboardEnhancementFlags::DISAMBIGUATE_ESCAPE_CODES
                | KeyboardEnhancementFlags::REPORT_EVENT_TYPES;
            rb_self.set_mode(ruby, &rb_self.keyboard_enhancement, true, PushKeyboardEnhancementFlags(flags))?;
        }
        Ok(supported)
    }

    fn disable_keyboard_enhancement(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        rb_self.set_mode(ruby, &rb_self.keyboard_enhancement, false, PopKeyboardEnhancementFlags)
    }

    /// Turns off every mode still on, trying each even if another fails.
    fn disable_modes(&self) -> io::Result<()> {
        let keyboard = switch_mode(&self.keyboard_enhancement, false, PopKeyboardEnhancementFlags);
        let paste = switch_mode(&self.bracketed_paste, false, DisableBracketedPaste);
        keyboard.and(paste)
    }

    fn restore(&self) -> Result<(), String> {
        if self.closed.get() {
            return Ok(());
        }
        let inner = self.inner.try_borrow().map_err(|_| Self::BUSY.to_owned())?;
        if matches!(&*inner, TerminalKind::Crossterm(_)) {
            // The keyboard flag stack belongs to the alternate screen, so modes go off first.
            let modes = self.disable_modes();
            let screen = ratatui::try_restore();
            modes.and(screen).map_err(|error| error.to_string())?;
        }
        self.closed.set(true);
        Ok(())
    }

    fn close(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        rb_self.restore().map_err(|message| Error::new(ruby.exception_runtime_error(), message))
    }

    fn closed(&self) -> bool {
        self.closed.get()
    }
}

impl Drop for RTerminal {
    fn drop(&mut self) {
        if let Err(message) = self.restore() {
            // Not eprintln!: it panics when stderr is the terminal that just
            // failed, and a panic in drop aborts. There is nowhere else to report.
            let _ = writeln!(io::stderr(), "ratatui-rb: terminal restore failed: {message}");
        }
    }
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let object = ruby.class_object();

    let frame = module.define_class("Frame", object)?;
    frame.define_method("area", method!(RFrame::area, 0))?;
    frame.define_method("render_full", method!(RFrame::render_full, -1))?;
    frame.define_method("render_widget", method!(RFrame::render_widget, 2))?;
    frame.define_method("render_stateful_widget", method!(RFrame::render_stateful_widget, 3))?;
    frame.define_method("set_cursor_position", method!(RFrame::set_cursor_position, 2))?;
    frame.define_method("cell", method!(RFrame::cell, 2))?;
    frame.define_method("set_cell_style", method!(RFrame::set_cell_style, 3))?;

    let terminal = module.define_class("Terminal", object)?;
    terminal.define_singleton_method("new", function!(RTerminal::new, 0))?;
    terminal.define_singleton_method("test", function!(RTerminal::test, 2))?;
    terminal.define_method("draw", method!(RTerminal::draw, -1))?;
    terminal.define_method("size", method!(RTerminal::size, 0))?;
    terminal.define_method("clear", method!(RTerminal::clear, 0))?;
    terminal.define_method("hide_cursor", method!(RTerminal::hide_cursor, 0))?;
    terminal.define_method("show_cursor", method!(RTerminal::show_cursor, 0))?;
    terminal.define_method("cell", method!(RTerminal::cell, 2))?;
    terminal.define_method("line", method!(RTerminal::line, 1))?;
    terminal.define_method("lines", method!(RTerminal::lines, 0))?;
    terminal.define_method("buffer", method!(RTerminal::buffer, 0))?;
    terminal.define_method("enable_bracketed_paste", method!(RTerminal::enable_bracketed_paste, 0))?;
    terminal.define_method("disable_bracketed_paste", method!(RTerminal::disable_bracketed_paste, 0))?;
    terminal.define_method("enable_keyboard_enhancement", method!(RTerminal::enable_keyboard_enhancement, 0))?;
    terminal.define_method("disable_keyboard_enhancement", method!(RTerminal::disable_keyboard_enhancement, 0))?;
    terminal.define_method("close", method!(RTerminal::close, 0))?;
    terminal.define_method("closed?", method!(RTerminal::closed, 0))?;

    Ok(())
}
