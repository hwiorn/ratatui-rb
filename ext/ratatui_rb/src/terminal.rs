//! Bindings for `Terminal` and the transient `Frame`.
//!
//! `Terminal` wraps either a real crossterm terminal (`Terminal.new`) or a
//! headless `TestBackend` (`Terminal.test`, for specs/CI). `Frame` is only
//! valid inside the `draw { |frame| ... }` block; a generation counter turns
//! any use after the block into a Ruby RuntimeError rather than undefined
//! behavior (the sole `unsafe` in this module is guarded by that counter).

use std::cell::{Cell, RefCell};
use std::io::{self, stdout, ErrorKind, Stdout, Write};
#[cfg(unix)]
use std::io::IsTerminal;
use std::process;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, Once, PoisonError};
#[cfg(unix)]
use std::time::{Duration, Instant};

use magnus::{
    function,
    gc::Marker,
    method,
    prelude::*,
    scan_args::{get_kwargs, scan_args},
    value::Opaque,
    DataTypeFunctions, Error, RHash, RModule, Ruby, Symbol, TypedData, Value,
};
use ratatui::backend::{Backend, CrosstermBackend, TestBackend};
use ratatui::crossterm::event::{
    DisableBracketedPaste, EnableBracketedPaste, KeyboardEnhancementFlags, PopKeyboardEnhancementFlags,
    PushKeyboardEnhancementFlags,
};
#[cfg(windows)]
use ratatui::crossterm::event::{DisableMouseCapture, EnableMouseCapture};
#[cfg(not(windows))]
use ratatui::crossterm::style::Print;
#[cfg(unix)]
use ratatui::crossterm::{event, terminal::is_raw_mode_enabled};
use ratatui::crossterm::terminal::{
    enable_raw_mode, supports_keyboard_enhancement, BeginSynchronizedUpdate, EndSynchronizedUpdate,
    EnterAlternateScreen,
};
use ratatui::crossterm::{execute, queue, Command};
use ratatui::style::Style;
use ratatui::text::Span;
use ratatui::{Frame, Terminal};

use rb_sys::tracking_allocator::ManuallyTracked;

use crate::buffer::{check_grid, grid_bytes, update_charge, RBuffer, RCell};
use crate::events::without_gvl;
use crate::geometry::{RRect, RSize};
#[cfg(unix)]
use crate::input_reader::{reads_without_blocking, Answer};
use crate::style::style_from_value;
use crate::tracked_backend::TrackedBackend;
use crate::widgets;

/// The process of each close now under way. A close can release the GVL, and a
/// terminal opened meanwhile would lose the alternate screen and raw mode to it.
/// A forked child inherits the entries, which name its parent. Locked only with
/// the GVL held, so a fork never copies it locked.
static CLOSES: Mutex<Vec<u32>> = Mutex::new(Vec::new());

fn closes() -> MutexGuard<'static, Vec<u32>> {
    CLOSES.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Marks a close of this process as under way until it is dropped.
struct Closing;

impl Closing {
    const MESSAGE: &'static str = "Terminal is closing";

    fn begin() -> Self {
        closes().push(process::id());
        Closing
    }

    fn under_way() -> bool {
        closes().contains(&process::id())
    }
}

impl Drop for Closing {
    fn drop(&mut self) {
        let mut closes = closes();
        if let Some(at) = closes.iter().position(|&pid| pid == process::id()) {
            closes.swap_remove(at);
        }
    }
}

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
    /// Set when the block places the cursor: the draw then shows it, and hides it
    /// otherwise.
    cursor_placed: Arc<AtomicBool>,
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

    /// Lends the frame's buffer to `write`, which must not call back into Ruby
    /// code: a second borrow of the frame would alias this one.
    pub(crate) fn with_buffer<T>(
        &self,
        ruby: &Ruby,
        write: impl FnOnce(&mut ratatui::buffer::Buffer) -> Result<T, Error>,
    ) -> Result<T, Error> {
        let ptr = self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        write(unsafe { &mut *ptr }.buffer_mut())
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
        rb_self.cursor_placed.store(true, Ordering::SeqCst);
        Ok(())
    }

    fn cell(ruby: &Ruby, rb_self: &Self, x: i64, y: i64) -> Result<Option<RCell>, Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        let cell = {
            // SAFETY: see `area`.
            let frame = unsafe { &mut *ptr };
            position(x, y).and_then(|at| frame.buffer_mut().cell(at).cloned())
        };
        // The cell becomes a Ruby object after the frame is released. A
        // finalizer that runs while it is built may write to the frame.
        Ok(cell.map(RCell::from))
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

    fn set_cell(
        ruby: &Ruby,
        rb_self: &Self,
        x: Value,
        y: Value,
        value: Value,
    ) -> Result<(), Error> {
        let cell = <&RCell>::try_convert(value).map_err(|_| {
            Error::new(ruby.exception_type_error(), "expected a Ratatui::Cell")
        })?;
        let x = coordinate(&x, ruby)?;
        let y = coordinate(&y, ruby)?;
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        let buffer = frame.buffer_mut();
        let Some((column, row)) = position(x, y).filter(|&at| buffer.cell(at).is_some()) else {
            return Err(Error::new(
                ruby.exception_arg_error(),
                format!("position ({x}, {y}) is outside the buffer area"),
            ));
        };
        crate::buffer::check_cell_width(ruby, &cell.0, buffer.area.right() - column)?;
        buffer[(column, row)] = cell.0.clone();
        Ok(())
    }

    fn set_string(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<(), Error> {
        let (x, y, text, style) = match args {
            [x, y, text] => (
                coordinate(x, ruby)?,
                coordinate(y, ruby)?,
                *text,
                Style::default(),
            ),
            [x, y, text, style] => (
                coordinate(x, ruby)?,
                coordinate(y, ruby)?,
                *text,
                style_from_value(ruby, *style)?,
            ),
            _ => {
                return Err(Error::new(
                    ruby.exception_arg_error(),
                    "expected a coordinate, a string and an optional style",
                ))
            }
        };
        let text = String::try_convert(text)?;
        let ptr = rb_self.frame_ptr(ruby)?;
        // SAFETY: see `area`.
        let frame = unsafe { &mut *ptr };
        let buffer = frame.buffer_mut();
        let Some((column, row)) = position(x, y).filter(|&at| buffer.cell(at).is_some()) else {
            return Err(Error::new(
                ruby.exception_arg_error(),
                format!("position ({x}, {y}) is outside the buffer area"),
            ));
        };
        buffer.set_string(column, row, text, style);
        Ok(())
    }

    fn foregrounds(ruby: &Ruby, rb_self: &Self, area: &RRect) -> Result<magnus::RString, Error> {
        let packed = rb_self
            .with_buffer(ruby, |buffer| crate::buffer::foregrounds(ruby, buffer, area.0))?;
        Ok(ruby.str_from_slice(&packed))
    }

    fn set_foregrounds(
        ruby: &Ruby,
        rb_self: &Self,
        area: &RRect,
        packed: magnus::RString,
    ) -> Result<(), Error> {
        // SAFETY: no Ruby code runs while the bytes are borrowed.
        let packed = unsafe { packed.as_slice() };
        rb_self.with_buffer(ruby, |buffer| {
            crate::buffer::set_foregrounds(ruby, buffer, area.0, packed)
        })
    }

    fn content(ruby: &Ruby, rb_self: &Self) -> Result<magnus::RArray, Error> {
        let ptr = rb_self.frame_ptr(ruby)?;
        let cells = {
            // SAFETY: see `area`.
            let frame = unsafe { &mut *ptr };
            frame.buffer_mut().content().to_vec()
        };
        // The cells become Ruby objects after the frame is released. A
        // finalizer that runs while the array is built may write to the
        // frame, and a live borrow of the frame would alias that write.
        Ok(ruby.ary_from_iter(cells.iter().cloned().map(RCell::from)))
    }
}

/// The coordinate of a cell. A number that does not fit in i64 is outside of
/// the area, so it gets the same argument error as a coordinate that is too
/// large.
fn coordinate(value: &Value, ruby: &Ruby) -> Result<i64, Error> {
    let Some(integer) = magnus::Integer::from_value(*value) else {
        return Err(Error::new(
            ruby.exception_type_error(),
            "expected an Integer coordinate",
        ));
    };
    Ok(integer.to_i64().unwrap_or(i64::MAX))
}

/// (x, y) as a buffer position, or None for coordinates no buffer can have.
fn position(x: i64, y: i64) -> Option<(u16, u16)> {
    Some((u16::try_from(x).ok()?, u16::try_from(y).ok()?))
}

enum TerminalKind {
    Crossterm(Terminal<TrackedBackend<CrosstermBackend<Stdout>>>),
    Test(Terminal<TrackedBackend<TestBackend>>),
}

impl TerminalKind {
    // The back buffer is reset after each frame. The test backend retains
    // an additional copy of the displayed cells, including heap symbols.
    fn storage(&mut self) -> usize {
        match self {
            Self::Crossterm(t) => {
                2 * grid_bytes(t.current_buffer_mut()) + t.backend().bytes + t.backend().table_bytes()
            }
            Self::Test(t) => {
                3 * grid_bytes(t.backend().inner.buffer())
                    + 2 * t.backend().bytes
                    + t.backend().table_bytes()
            }
        }
    }
}

#[derive(TypedData)]
#[magnus(class = "Ratatui::Terminal", size)]
pub struct RTerminal {
    inner: RefCell<TerminalKind>,
    grids: ManuallyTracked<()>,
    closed: Cell<bool>,
    /// Set while `restore` holds the terminal, which it can do without the GVL.
    closing: Cell<bool>,
    /// The process that opened the screen, `None` for a test terminal. A forked
    /// child leaves the screen alone.
    owner: Option<u32>,
    generation: Arc<AtomicU64>,
    bracketed_paste: Cell<bool>,
    keyboard_enhancement: Cell<bool>,
    // Pop on the same tty even if the caller redirects stdout after a push.
    #[cfg(unix)]
    keyboard_tty: RefCell<Option<std::fs::File>>,
    mouse: Cell<Option<Motion>>,
    /// Set from a synchronized draw's begin mark until its end mark is tried. A
    /// draw block suspended in a fiber never gets that far.
    update_open: Cell<bool>,
    /// Whether a draw or `hide_cursor` left the cursor hidden. ratatui does not
    /// say, and its terminal writes as it is dropped only then.
    cursor_hidden: Cell<bool>,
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

#[cfg(unix)]
fn write_flags(tty: &mut std::fs::File, command: impl Command) -> io::Result<()> {
    let mut bytes = Vec::with_capacity(8);
    queue!(bytes, command)?;
    tty.write_all(&bytes)
}

#[cfg(unix)]
fn recording_to_file() -> io::Result<bool> {
    use std::os::fd::AsFd;
    let fd = stdout().as_fd().try_clone_to_owned()?;
    Ok(std::fs::File::from(fd).metadata()?.is_file())
}

/// Which mouse movements are reported.
#[derive(Clone, Copy, PartialEq)]
enum Motion {
    /// While a button is held, besides presses, releases and the wheel.
    Drag,
    /// Without a button as well.
    All,
}

#[cfg(not(windows))]
impl Motion {
    /// SGR coordinates (1006) over press and release (1000), drag (1002) and, for
    /// all movement, 1003.
    fn on(self) -> impl Command {
        Print(match self {
            Self::Drag => "\x1b[?1000h\x1b[?1002h\x1b[?1006h",
            Self::All => "\x1b[?1000h\x1b[?1002h\x1b[?1003h\x1b[?1006h",
        })
    }

    fn off(self) -> impl Command {
        Print(match self {
            Self::Drag => "\x1b[?1006l\x1b[?1002l\x1b[?1000l",
            Self::All => "\x1b[?1006l\x1b[?1003l\x1b[?1002l\x1b[?1000l",
        })
    }
}

/// The console reports the mouse itself there, all movement either way.
#[cfg(windows)]
impl Motion {
    fn on(self) -> impl Command {
        EnableMouseCapture
    }

    fn off(self) -> impl Command {
        DisableMouseCapture
    }
}

/// As `switch_mode`, for the mouse. xterm keeps one tracking mode, which resetting
/// any of these ends, so the old motion goes off before the new one goes on.
fn switch_mouse(mode: &Cell<Option<Motion>>, wanted: Option<Motion>) -> io::Result<()> {
    let mut out = stdout();
    out.flush()?;
    let current = mode.get();
    if current != wanted {
        if let Some(motion) = current {
            queue!(out, motion.off())?;
        }
        if let Some(motion) = wanted {
            queue!(out, motion.on())?;
        }
        mode.set(wanted);
    }
    out.flush()
}

/// Reads `enable_mouse`'s only argument, the keyword `motion:`.
fn motion_option(ruby: &Ruby, args: &[Value]) -> Result<Motion, Error> {
    let keywords = scan_args::<(), (), (), (), RHash, ()>(args)?.keywords;
    let options = get_kwargs::<_, (), (Option<Value>,), ()>(keywords, &[], &["motion"])?;
    let Some(value) = options.optional.0 else {
        return Ok(Motion::Drag);
    };
    match Symbol::from_value(value).map(|symbol| symbol.name()).transpose()?.as_deref() {
        Some("drag") => Ok(Motion::Drag),
        Some("all") => Ok(Motion::All),
        _ => Err(Error::new(
            ruby.exception_arg_error(),
            format!("motion must be :drag or :all, not {}", value.inspect()),
        )),
    }
}

/// How long `close` waits for the terminal to answer after turning the mouse off.
#[cfg(unix)]
const ANSWER_LIMIT: Duration = Duration::from_millis(800);

/// Events that arrive closer together than this are taken as one burst.
#[cfg(unix)]
const QUIET: Duration = Duration::from_millis(10);

/// How long the answer is waited for at a time when other threads may run.
#[cfg(unix)]
const ANSWER_SLICE: Duration = Duration::from_millis(50);

/// Reads away the mouse reports that were on their way when reporting was turned
/// off. The terminal answers a device attributes query only after it has handled
/// that, so they all come before the answer; nothing after it is read.
///
/// With `ruby`, the GVL is released while the answer is awaited. The inner error
/// is an interrupt raised meanwhile, for the caller to raise once it is done.
#[cfg(unix)]
fn discard_reports(ruby: Option<&Ruby>) -> io::Result<Result<(), Error>> {
    // Without raw mode, as after a panic, the answer cannot be read as it comes.
    if !is_raw_mode_enabled()? {
        return Ok(Ok(()));
    }
    // Opened before anything is asked: an answer that cannot be read would be
    // left for the shell.
    let Some(mut answer) = Answer::open() else {
        return Ok(Ok(()));
    };
    let deadline = Instant::now() + ANSWER_LIMIT;
    drain_events(deadline)?;
    execute!(stdout(), Print("\x1b[c"))?;
    let Some(ruby) = ruby else {
        answer.discard(deadline)?;
        return Ok(Ok(()));
    };
    let mut interrupted = Ok(());
    loop {
        let until = deadline.min(Instant::now() + ANSWER_SLICE);
        // `None` is an interrupt that is pending and masked: wait with the GVL.
        let answered = match without_gvl(|| answer.discard(until)) {
            Some(answered) => answered,
            None => answer.discard(until),
        }?;
        // Runs signal handlers and takes what another thread raised here.
        interrupted = interrupted.and(ruby.thread_check_ints());
        if answered || Instant::now() >= deadline {
            return Ok(interrupted);
        }
    }
}

/// Takes what crossterm has read ahead and what is still arriving for it. It may
/// hold half a report, which only its own reading can finish: the other half,
/// read away here, would leave it waiting and swallow the next keys typed.
///
/// The GVL stays held, so no other Ruby thread takes an event between the check
/// and the read.
#[cfg(unix)]
fn drain_events(deadline: Instant) -> io::Result<()> {
    while reads_without_blocking() && Instant::now() < deadline && event::poll(QUIET)? {
        event::read()?;
    }
    Ok(())
}

/// The Windows console reports the mouse as records, not as bytes a shell reads.
#[cfg(not(unix))]
fn discard_reports(_ruby: Option<&Ruby>) -> io::Result<Result<(), Error>> {
    Ok(Ok(()))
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
) -> Result<bool, String>
where
    B: Backend,
    B::Error: core::fmt::Debug,
{
    let cursor_placed = Arc::new(AtomicBool::new(false));
    terminal
        .draw(|frame| {
            let rframe = RFrame {
                frame_addr: frame as *mut Frame as usize,
                created_gen: generation.load(Ordering::SeqCst),
                gen: generation.clone(),
                fiber: ruby.fiber_current().as_value().into(),
                cursor_placed: cursor_placed.clone(),
            };
            *block_result = ruby.yield_value::<RFrame, Value>(rframe).map(|_| ());
            generation.fetch_add(1, Ordering::SeqCst);
        })
        .map_err(|error| format!("{error:?}"))?;
    Ok(cursor_placed.load(Ordering::SeqCst))
}

// ratatui::try_init adds a panic hook on every open and leaves raw mode on
// if setup fails. Repeated sessions need one hook and a rollback on error.
fn open_terminal() -> io::Result<Terminal<TrackedBackend<CrosstermBackend<Stdout>>>> {
    static HOOK: Once = Once::new();
    HOOK.call_once(|| {
        let previous = std::panic::take_hook();
        std::panic::set_hook(Box::new(move |info| {
            ratatui::restore();
            previous(info);
        }));
    });

    enable_raw_mode()?;
    execute!(stdout(), EnterAlternateScreen)
        .and_then(|()| Terminal::new(TrackedBackend::new(CrosstermBackend::new(stdout()))))
        .map_err(|error| match ratatui::try_restore() {
            Ok(()) => error,
            Err(restore) => io::Error::new(error.kind(), format!("{error}; restoring terminal: {restore}")),
        })
}

impl DataTypeFunctions for RTerminal {
    fn size(&self) -> usize {
        std::mem::size_of_val(self) + self.grids.memsize_delta() as usize
    }
}

impl RTerminal {
    fn new(ruby: &Ruby) -> Result<Self, Error> {
        if Closing::under_way() {
            return Err(Error::new(ruby.exception_runtime_error(), Closing::MESSAGE));
        }
        let mut terminal = open_terminal()
            .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))?;
        Ok(Self {
            // Ratatui keeps a pair of buffers, also when stdout is redirected.
            grids: ManuallyTracked::new(2 * grid_bytes(terminal.current_buffer_mut())),
            inner: RefCell::new(TerminalKind::Crossterm(terminal)),
            closed: Cell::new(false),
            closing: Cell::new(false),
            owner: Some(process::id()),
            generation: Arc::new(AtomicU64::new(0)),
            bracketed_paste: Cell::new(false),
            keyboard_enhancement: Cell::new(false),
            #[cfg(unix)]
            keyboard_tty: RefCell::new(None),
            mouse: Cell::new(None),
            update_open: Cell::new(false),
            cursor_hidden: Cell::new(false),
        })
    }

    fn test(ruby: &Ruby, width: u16, height: u16) -> Result<Self, Error> {
        check_grid(ruby, width, height)?;
        let terminal = Terminal::new(TrackedBackend::new(TestBackend::new(width, height)))
            .map_err(|error| Error::new(ruby.exception_runtime_error(), format!("{error:?}")))?;
        Ok(Self {
            // The test backend retains the displayed frame in a third buffer.
            grids: ManuallyTracked::new(3 * grid_bytes(terminal.backend().inner.buffer())),
            inner: RefCell::new(TerminalKind::Test(terminal)),
            closed: Cell::new(false),
            closing: Cell::new(false),
            owner: None,
            generation: Arc::new(AtomicU64::new(0)),
            bracketed_paste: Cell::new(false),
            keyboard_enhancement: Cell::new(false),
            #[cfg(unix)]
            keyboard_tty: RefCell::new(None),
            mouse: Cell::new(None),
            update_open: Cell::new(false),
            cursor_hidden: Cell::new(false),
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
        self.inner
            .try_borrow_mut()
            .map_err(|_| Error::new(ruby.exception_runtime_error(), self.busy()))
    }

    /// Why the terminal cannot be used just now.
    fn busy(&self) -> &'static str {
        if self.closing.get() {
            Closing::MESSAGE
        } else {
            Self::BUSY
        }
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
            let result = match &mut *inner {
                // A test terminal has no screen to hold back, so only this one
                // is marked.
                TerminalKind::Crossterm(terminal) if synchronized => {
                    rb_self.update_open.set(true);
                    let drawn = execute!(stdout(), BeginSynchronizedUpdate)
                        .map_err(|error| format!("{error:?}"))
                        .and_then(|()| {
                            run_draw(terminal, ruby, &rb_self.generation, &mut block_result)
                        });
                    // Sent whatever failed before it: a terminal left inside an
                    // update keeps showing the old screen.
                    end_mark = execute!(stdout(), EndSynchronizedUpdate);
                    rb_self.update_open.set(false);
                    drawn
                }
                TerminalKind::Crossterm(terminal) => {
                    run_draw(terminal, ruby, &rb_self.generation, &mut block_result)
                }
                TerminalKind::Test(terminal) => {
                    run_draw(terminal, ruby, &rb_self.generation, &mut block_result)
                }
            };
            update_charge(&rb_self.grids, inner.storage());
            result
        };

        // A draw that failed may have hidden the cursor before it did.
        rb_self.cursor_hidden.set(!matches!(outcome, Ok(true)));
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
            // Clearing asks for the cursor position, which creates crossterm's reader.
            TerminalKind::Crossterm(terminal) => crate::input_reader::prepare()
                .map_err(|e| e.to_string())
                .and_then(|()| terminal.clear().map_err(|e| format!("{e:?}"))),
            TerminalKind::Test(terminal) => terminal.clear().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))?;
        update_charge(&rb_self.grids, inner.storage());
        Ok(())
    }

    fn hide_cursor(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        let mut inner = rb_self.access(ruby)?;
        match &mut *inner {
            TerminalKind::Crossterm(terminal) => terminal.hide_cursor().map_err(|e| format!("{e:?}")),
            TerminalKind::Test(terminal) => terminal.hide_cursor().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))?;
        rb_self.cursor_hidden.set(true);
        Ok(())
    }

    fn show_cursor(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        let mut inner = rb_self.access(ruby)?;
        match &mut *inner {
            TerminalKind::Crossterm(terminal) => terminal.show_cursor().map_err(|e| format!("{e:?}")),
            TerminalKind::Test(terminal) => terminal.show_cursor().map_err(|e| format!("{e:?}")),
        }
        .map_err(|message| Error::new(ruby.exception_runtime_error(), message))?;
        rb_self.cursor_hidden.set(false);
        Ok(())
    }

    fn snapshot<T>(&self, ruby: &Ruby, method: &str, read: impl FnOnce(&ratatui::buffer::Buffer) -> T) -> Result<T, Error> {
        let inner = self.access(ruby)?;
        match &*inner {
            TerminalKind::Test(terminal) => Ok(read(terminal.backend().inner.buffer())),
            TerminalKind::Crossterm(_) => Err(Error::new(
                ruby.exception_runtime_error(),
                format!("Terminal#{method} is only available for test terminals"),
            )),
        }
    }

    fn cell(ruby: &Ruby, rb_self: &Self, x: u16, y: u16) -> Result<Option<RCell>, Error> {
        rb_self.snapshot(ruby, "cell", |buffer| buffer.cell((x, y)).cloned().map(RCell::from))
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
        rb_self.snapshot(ruby, "buffer", |buffer| RBuffer::from(buffer.clone()))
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
        #[cfg(unix)]
        if rb_self.keyboard_tty.borrow().is_some() {
            return Ok(true);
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
        #[cfg(unix)]
        let redirected = !stdout().is_terminal();
        // The query waits up to 2 s for the terminal, so other threads run meanwhile.
        let answer = loop {
            match without_gvl(supports_keyboard_enhancement) {
                Some(answer) => break answer,
                None => ruby.thread_check_ints()?,
            }
        };
        let supported = match answer {
            Ok(supported) => supported,
            // A silent terminal or a busy input/output queue must not block typing.
            Err(error) if matches!(error.kind(), ErrorKind::Other | ErrorKind::WouldBlock | ErrorKind::TimedOut) => false,
            Err(error) => return Err(Error::new(ruby.exception_runtime_error(), error.to_string())),
        };
        if supported {
            let flags = KeyboardEnhancementFlags::DISAMBIGUATE_ESCAPE_CODES
                | KeyboardEnhancementFlags::REPORT_EVENT_TYPES;
            #[cfg(unix)]
            // Preserve the buffered writer's retry semantics if an application
            // switched from a tty to recording a regular file during the query.
            // Never flush a blocking tty or pipe while holding the GVL here.
            if redirected || !recording_to_file().map_err(|e| Error::new(ruby.exception_runtime_error(), e.to_string()))? {
                // The GVL was released while probing. Check for a concurrent
                // close or a second enable before taking ownership of a push.
                rb_self.is_crossterm(ruby)?;
                if !rb_self.keyboard_enhancement.get() && rb_self.keyboard_tty.borrow().is_none() {
                    let mut tty = event::query_output()
                        .map_err(|e| Error::new(ruby.exception_runtime_error(), e.to_string()))?;
                    if let Err(error) = write_flags(&mut tty, PushKeyboardEnhancementFlags(flags)) {
                        if error.kind() == ErrorKind::WouldBlock {
                            return Ok(false);
                        }
                        return Err(Error::new(ruby.exception_runtime_error(), error.to_string()));
                    }
                    rb_self.keyboard_tty.replace(Some(tty));
                }
                return Ok(true);
            }
            rb_self.set_mode(ruby, &rb_self.keyboard_enhancement, true, PushKeyboardEnhancementFlags(flags))?;
        }
        Ok(supported)
    }

    fn disable_keyboard_enhancement(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        if !rb_self.is_crossterm(ruby)? {
            return Ok(());
        }
        rb_self.pop_keyboard().map_err(|e| Error::new(ruby.exception_runtime_error(), e.to_string()))
    }

    fn pop_keyboard(&self) -> io::Result<()> {
        #[cfg(unix)]
        {
            let mut output = self.keyboard_tty.borrow_mut();
            if let Some(tty) = output.as_mut() {
                if recording_to_file()? {
                    // Don't mask a failed, queued mode change in a recording.
                    stdout().flush()?;
                }
                write_flags(tty, PopKeyboardEnhancementFlags)?;
                *output = None;
                return Ok(());
            }
        }
        switch_mode(&self.keyboard_enhancement, false, PopKeyboardEnhancementFlags)
    }

    /// A test terminal has no TTY to write to, so the mouse stays off.
    fn set_mouse(&self, ruby: &Ruby, wanted: Option<Motion>) -> Result<(), Error> {
        if !self.is_crossterm(ruby)? {
            return Ok(());
        }
        switch_mouse(&self.mouse, wanted)
            .map_err(|error| Error::new(ruby.exception_runtime_error(), error.to_string()))
    }

    fn enable_mouse(ruby: &Ruby, rb_self: &Self, args: &[Value]) -> Result<(), Error> {
        let motion = motion_option(ruby, args)?;
        rb_self.set_mouse(ruby, Some(motion))
    }

    fn disable_mouse(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        rb_self.set_mouse(ruby, None)
    }

    /// Turns off every mode still on, trying each even if another fails.
    fn disable_modes(&self) -> io::Result<()> {
        // The mouse first, so that the terminal stops reporting soonest.
        let mouse = switch_mouse(&self.mouse, None);
        let keyboard = self.pop_keyboard();
        let paste = switch_mode(&self.bracketed_paste, false, DisableBracketedPaste);
        mouse.and(keyboard).and(paste)
    }

    /// Restores the screen. With `ruby`, other threads and signal handlers run
    /// while the terminal is awaited; the inner error is what one of them raised
    /// into this call, returned once everything is restored.
    fn restore(&self, ruby: Option<&Ruby>) -> Result<Result<(), Error>, String> {
        if self.closed.get() {
            return Ok(Ok(()));
        }
        // A forked child shares the screen with the process that opened it, which
        // still uses it. Told apart first: the child may have been forked while
        // another thread was closing, with the terminal held.
        if self.in_a_forked_child() {
            self.closed.set(true);
            return Ok(Ok(()));
        }
        // Held to the end, so that nothing else uses the terminal while the GVL
        // is released.
        let mut inner = self.inner.try_borrow_mut().map_err(|_| self.busy().to_owned())?;
        let interrupted = if let TerminalKind::Crossterm(terminal) = &mut *inner {
            let restored = self.give_back_screen(ruby);
            // Shown here, ahead of what the program prints next. A failure does not
            // replace the error of `restored`: `drop` tries again, and keeps a
            // terminal that cannot show the cursor away from ratatui's own report.
            if self.cursor_hidden.get() && terminal.show_cursor().is_ok() {
                self.cursor_hidden.set(false);
            }
            restored?
        } else {
            Ok(())
        };
        self.closed.set(true);
        Ok(interrupted)
    }

    /// Turns the modes off and leaves the alternate screen and raw mode.
    /// ratatui's terminal is not touched.
    fn give_back_screen(&self, ruby: Option<&Ruby>) -> Result<Result<(), Error>, String> {
        struct ClosingFlag<'a>(&'a Cell<bool>);
        impl Drop for ClosingFlag<'_> {
            fn drop(&mut self) {
                self.0.set(false);
            }
        }
        let _closing = Closing::begin();
        self.closing.set(true);
        let _closing_flag = ClosingFlag(&self.closing);
        // An open update ends first: the terminal shows nothing new inside one.
        let update = if self.update_open.get() {
            let result = execute!(stdout(), EndSynchronizedUpdate);
            self.update_open.set(false);
            result
        } else {
            Ok(())
        };
        // The keyboard flag stack belongs to the alternate screen, so modes go off first.
        let reporting = self.mouse.get().is_some();
        let modes = self.disable_modes();
        let mut interrupted = Ok(());
        let reports = if reporting && modes.is_ok() {
            discard_reports(ruby).map(|raised| interrupted = raised)
        } else {
            Ok(())
        };
        let screen = ratatui::try_restore();
        update.and(modes).and(reports).and(screen).map_err(|error| error.to_string())?;
        Ok(interrupted)
    }

    fn in_a_forked_child(&self) -> bool {
        self.owner.is_some_and(|owner| owner != process::id())
    }

    fn close(ruby: &Ruby, rb_self: &Self) -> Result<(), Error> {
        rb_self
            .restore(Some(ruby))
            .map_err(|message| Error::new(ruby.exception_runtime_error(), message))?
    }

    fn closed(&self) -> bool {
        self.closed.get()
    }
}

impl Drop for RTerminal {
    fn drop(&mut self) {
        if !self.in_a_forked_child() {
            // A test terminal has no screen to give back.
            if self.owner.is_some() && !self.closed.get() {
                // Without borrowing the terminal: a draw block can still hold it,
                // suspended in a fiber, when Ruby frees it. Such a block is never
                // resumed. Drop can run during garbage collection, so the GVL stays
                // held.
                if let Err(message) = self.give_back_screen(None) {
                    // Not eprintln!: it panics when stderr is the terminal that just
                    // failed, and a panic in drop aborts. There is nowhere else to
                    // report.
                    let _ = writeln!(io::stderr(), "ratatui-rb: terminal restore failed: {message}");
                }
            }
            if let TerminalKind::Crossterm(terminal) = self.inner.get_mut() {
                if self.cursor_hidden.get() {
                    let _ = terminal.show_cursor();
                }
            }
        }
        // Ratatui tries to show a hidden cursor again during drop, reporting
        // failure with eprintln! (which can itself panic after a hangup).
        // Silence just that write, not destruction of the terminal and grids.
        if let TerminalKind::Crossterm(terminal) = self.inner.get_mut() {
            terminal.backend_mut().suppress_cursor_restore = true;
        }
    }
}

// The child can die with flow control suspended, or when no one is reading
// the PTY. Never change blocking flags on the launcher's shared descriptors.
#[cfg(unix)]
fn recover_screen(ruby: &Ruby) -> Result<(), Error> {
    use std::os::unix::{fs::OpenOptionsExt, io::AsRawFd};
    let recover = || -> io::Result<()> {
        let mut tty = std::fs::OpenOptions::new()
            .write(true)
            .custom_flags(libc::O_NONBLOCK | libc::O_NOCTTY)
            .open("/dev/tty")?;
        // SAFETY: tty is open and TCOON is a valid POSIX tcflow action.
        if unsafe { libc::tcflow(tty.as_raw_fd(), libc::TCOON) } < 0 {
            return Err(io::Error::last_os_error());
        }
        // Pop Kitty keyboard enhancement before leaving the alternate screen.
        tty.write_all(b"\x1b[?2026l\x1b[?1000l\x1b[?1002l\x1b[?1003l\x1b[?1006l\x1b[?2004l\x1b[<u\x1b[0m\x1b[?1049l\x1b[?25h")
    };
    match recover() {
        // No output space: prefer restoring termios and returning child status.
        Err(error) if error.kind() == ErrorKind::WouldBlock => Ok(()),
        result => result.map_err(|e| Error::new(ruby.exception_io_error(), e.to_string())),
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
    frame.define_method("set_cell", method!(RFrame::set_cell, 3))?;
    frame.define_method("set_string", method!(RFrame::set_string, -1))?;
    frame.define_method("foregrounds", method!(RFrame::foregrounds, 1))?;
    frame.define_method("set_foregrounds", method!(RFrame::set_foregrounds, 2))?;
    frame.define_method("content", method!(RFrame::content, 0))?;

    let terminal = module.define_class("Terminal", object)?;
    #[cfg(unix)]
    terminal.singleton_class()?.define_private_method("recover_screen", function!(recover_screen, 0))?;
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
    terminal.define_method("enable_mouse", method!(RTerminal::enable_mouse, -1))?;
    terminal.define_method("disable_mouse", method!(RTerminal::disable_mouse, 0))?;
    terminal.define_method("disable_keyboard_enhancement", method!(RTerminal::disable_keyboard_enhancement, 0))?;
    terminal.define_method("close", method!(RTerminal::close, 0))?;
    terminal.define_method("closed?", method!(RTerminal::closed, 0))?;

    Ok(())
}
