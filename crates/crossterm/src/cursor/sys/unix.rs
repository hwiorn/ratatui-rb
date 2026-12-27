use std::{
    io::{self, Error, ErrorKind},
    time::{Duration, Instant},
};

use crate::{
    event::{begin_query, filter::CursorPositionFilter, InternalEvent},
    terminal::{disable_raw_mode, enable_raw_mode, sys::is_raw_mode_enabled},
};

/// Returns the cursor position (column, row).
///
/// The top left cell is represented as `(0, 0)`.
///
/// On unix systems, this function will block and possibly time out while
/// [`crossterm::event::read`](crate::event::read) or [`crossterm::event::poll`](crate::event::poll) are being called.
pub fn position() -> io::Result<(u16, u16)> {
    if is_raw_mode_enabled() {
        read_position_raw()
    } else {
        read_position()
    }
}

fn read_position() -> io::Result<(u16, u16)> {
    struct RawModeGuard;
    impl Drop for RawModeGuard {
        fn drop(&mut self) {
            let _ = disable_raw_mode();
        }
    }

    enable_raw_mode()?;
    let guard = RawModeGuard;
    let pos = read_position_raw();
    std::mem::forget(guard);
    let disabled = disable_raw_mode();
    match (pos, disabled) {
        (Err(err), _) => Err(err),
        (Ok(_), Err(err)) => Err(err),
        (Ok(val), Ok(())) => Ok(val),
    }
}

fn read_position_raw() -> io::Result<(u16, u16)> {
    let deadline = Instant::now() + Duration::from_secs(2);
    let mut reader = begin_query(b"\x1b[6n", deadline)?;
    if reader.poll(Some(deadline.saturating_duration_since(Instant::now())), &CursorPositionFilter)? {
        if let InternalEvent::CursorPosition(x, y) = reader.read(&CursorPositionFilter)? {
            return Ok((x, y));
        }
    }
    Err(Error::new(ErrorKind::TimedOut, "cursor position unavailable"))
}
