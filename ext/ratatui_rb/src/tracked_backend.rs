//! Account for symbols that outgrow a cell's inline storage. Observe ratatui's
//! existing diff, not a second walk of all cells on every frame.

use std::collections::HashMap;
use std::ops::Range;

use ratatui::backend::{Backend, ClearType, WindowSize};
use ratatui::buffer::Cell;
use ratatui::layout::{Position, Size};

use crate::buffer::symbol_bytes;

pub(crate) struct TrackedBackend<B> {
    pub(crate) inner: B,
    symbols: HashMap<(u16, u16), usize>,
    pub(crate) bytes: usize,
    pub(crate) suppress_cursor_restore: bool,
}

impl<B> TrackedBackend<B> {
    pub(crate) fn new(inner: B) -> Self {
        Self { inner, symbols: HashMap::new(), bytes: 0, suppress_cursor_restore: false }
    }

    pub(crate) fn table_bytes(&self) -> usize {
        self.symbols.capacity() * (std::mem::size_of::<((u16, u16), usize)>() + 1)
    }

    fn reset(&mut self) {
        self.symbols = HashMap::new();
        self.bytes = 0;
    }
}

impl<B: Backend> Backend for TrackedBackend<B> {
    type Error = B::Error;

    fn draw<'a, I>(&mut self, content: I) -> Result<(), Self::Error>
    where
        I: Iterator<Item = (u16, u16, &'a Cell)>,
    {
        self.inner.draw(content.inspect(|&(x, y, cell)| {
            let len = symbol_bytes(cell);
            if len > 0 {
                self.bytes += len;
                self.bytes -= self.symbols.insert((x, y), len).unwrap_or(0);
            } else if self.bytes != 0 {
                self.bytes -= self.symbols.remove(&(x, y)).unwrap_or(0);
                if self.symbols.is_empty() && self.symbols.capacity() > 0 {
                    self.symbols.shrink_to_fit();
                }
            }
        }))
    }

    fn clear(&mut self) -> Result<(), Self::Error> {
        self.inner.clear()?;
        self.reset();
        Ok(())
    }

    fn clear_region(&mut self, region: ClearType) -> Result<(), Self::Error> {
        self.inner.clear_region(region)?;
        // Both backends run in a fullscreen viewport, which clears all cells.
        if region == ClearType::All {
            self.reset();
        }
        Ok(())
    }

    fn hide_cursor(&mut self) -> Result<(), Self::Error> {
        self.inner.hide_cursor()
    }

    fn show_cursor(&mut self) -> Result<(), Self::Error> {
        if self.suppress_cursor_restore {
            return Ok(());
        }
        self.inner.show_cursor()
    }

    fn get_cursor_position(&mut self) -> Result<Position, Self::Error> {
        self.inner.get_cursor_position()
    }

    fn set_cursor_position<P: Into<Position>>(&mut self, pos: P) -> Result<(), Self::Error> {
        self.inner.set_cursor_position(pos)
    }

    fn size(&self) -> Result<Size, Self::Error> {
        self.inner.size()
    }

    fn window_size(&mut self) -> Result<WindowSize, Self::Error> {
        self.inner.window_size()
    }

    fn flush(&mut self) -> Result<(), Self::Error> {
        self.inner.flush()
    }

    fn scroll_region_up(&mut self, region: Range<u16>, lines: u16) -> Result<(), Self::Error> {
        self.inner.scroll_region_up(region, lines)
    }

    fn scroll_region_down(&mut self, region: Range<u16>, lines: u16) -> Result<(), Self::Error> {
        self.inner.scroll_region_down(region, lines)
    }
}
