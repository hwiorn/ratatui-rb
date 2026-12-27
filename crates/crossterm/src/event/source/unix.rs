#[cfg(feature = "use-dev-tty")]
pub(crate) mod tty;

#[cfg(not(feature = "use-dev-tty"))]
pub(crate) mod mio;

#[cfg(feature = "use-dev-tty")]
pub(crate) use self::tty::UnixInternalEventSource;

#[cfg(not(feature = "use-dev-tty"))]
pub(crate) use self::mio::UnixInternalEventSource;

mod parser {
    use std::{collections::VecDeque, io};

    use crate::event::{
        sys::unix::parse::parse_event,
        Event, InternalEvent, KeyCode,
    };
    use crate::terminal::sys::file_descriptor::FileDesc;

    #[cfg(feature = "bracketed-paste")]
    const MAX_PASTE: usize = 8 * 1024 * 1024;
    #[cfg(feature = "bracketed-paste")]
    const PASTE_END: &[u8] = b"\x1B[201~";
    const PASTE_START: &[u8] = b"\x1B[200~";

    /// Longest report that is kept. A CSI report that grows past it is dropped up
    /// to its final byte, without being stored.
    const MAX_REPORT_LEN: usize = 256;

    /// Whether input is already waiting in `fd`, without reading or waiting for it.
    pub(super) fn input_pending(fd: &FileDesc<'_>) -> io::Result<bool> {
        // SAFETY: the descriptor stays open for as long as `fd` is borrowed.
        #[cfg(feature = "libc")]
        let fd = unsafe { rustix::fd::BorrowedFd::borrow_raw(fd.raw_fd()) };

        Ok(rustix::io::ioctl_fionread(fd)? > 0)
    }

    /// Whether `byte` is typed input that ends the unfinished X10 mouse report in
    /// `buffer`. Its coordinates are raw bytes: high ones are large positions, and
    /// NUL is what xterm sends for a position it cannot encode.
    fn cuts_off_mouse_report(buffer: &[u8], byte: u8) -> bool {
        buffer.starts_with(b"\x1B[M") && byte != 0 && byte < 0x20
    }

    /// Whether `byte` makes the unfinished character in `buffer`, plain or after
    /// Alt's Esc, invalid UTF-8.
    fn breaks_utf8(buffer: &[u8], byte: u8) -> bool {
        let scalar = buffer.strip_prefix(b"\x1B").unwrap_or(buffer);
        if !matches!(scalar.first(), Some(0xC0..=0xFF)) || scalar.len() >= 4 {
            return false;
        }

        let mut bytes = [0; 4];
        bytes[..scalar.len()].copy_from_slice(scalar);
        bytes[scalar.len()] = byte;
        matches!(std::str::from_utf8(&bytes[..=scalar.len()]), Err(e) if e.error_len().is_some())
    }

    /// Whether `buffer` ends inside the parameters of a CSI report, where no event
    /// can be complete yet.
    fn in_report_parameters(buffer: &[u8]) -> bool {
        buffer.starts_with(b"\x1B[")
            && !buffer.starts_with(PASTE_START)
            && matches!(buffer.get(2), Some(0x20..=0x3F))
            && matches!(buffer.last(), Some(0x20..=0x3F))
    }

    #[derive(Debug)]
    enum StringReply {
        Osc,
        Osc11(Vec<u8>),
        DcsOrApc,
    }

    fn parse_osc11_channel(part: &[u8]) -> Option<u8> {
        if part.is_empty() || part.len() > 4 || !part.iter().all(u8::is_ascii_hexdigit) {
            return None;
        }
        let s = std::str::from_utf8(part).ok()?;
        let val = u32::from_str_radix(s, 16).ok()?;
        let max = (1u32 << (part.len() * 4)) - 1;
        Some(((val * 255 + max / 2) / max) as u8)
    }

    fn parse_osc11_rgb(buf: &[u8]) -> Option<(u8, u8, u8)> {
        let rest = buf.strip_prefix(b"rgb:")?;
        let mut parts = rest.split(|&b| b == b'/');
        let r = parse_osc11_channel(parts.next()?)?;
        let g = parse_osc11_channel(parts.next()?)?;
        let b = parse_osc11_channel(parts.next()?)?;
        if parts.next().is_some() {
            return None;
        }
        Some((r, g, b))
    }

    //
    // Following `Parser` structure exists for two reasons:
    //
    //  * mimic anes Parser interface
    //  * move the advancing, parsing, ... stuff out of the `try_read` method
    //
    #[derive(Debug)]
    pub(super) struct Parser {
        buffer: Vec<u8>,
        internal_events: VecDeque<InternalEvent>,
        /// Set while the rest of an oversized report is being dropped.
        discarding: bool,
        /// Only the kind and a possible ST prefix are retained, never the body.
        reply: Option<StringReply>,
        #[cfg(feature = "bracketed-paste")]
        dropping_paste: bool,
    }

    impl Default for Parser {
        fn default() -> Self {
            Parser {
                // This buffer is used for -> 1 <- ANSI escape sequence, or one
                // bracketed paste.
                buffer: Vec::with_capacity(MAX_REPORT_LEN),
                // TTY_BUFFER_SIZE is 1_024 bytes. How many ANSI escape sequences can
                // fit? What is an average sequence length? Let's guess here
                // and say that the average ANSI escape sequence length is 8 bytes. Thus
                // the buffer size should be 1024/8=128 to avoid additional allocations
                // when processing large amounts of data.
                internal_events: VecDeque::with_capacity(128),
                discarding: false,
                reply: None,
                #[cfg(feature = "bracketed-paste")]
                dropping_paste: false,
            }
        }
    }

    impl Parser {
        pub(super) fn ready_for_query(&self, fd: &FileDesc<'_>) -> io::Result<bool> {
            #[cfg(feature = "bracketed-paste")]
            if self.dropping_paste {
                return Ok(false);
            }
            Ok(self.reply.is_none() && self.buffer.is_empty() && !self.discarding && !input_pending(fd)?)
        }

        // Recognize only device response headers, not arbitrary Alt keys. If
        // the header fails, replay the short ASCII candidate as ordinary keys.
        fn string_header(&mut self, more: bool) -> bool {
            let candidate = self.buffer.as_slice();
            let reply = match candidate {
                [0x1B, b']' | b'P' | b'_'] => return more,
                [0x1B, b']', digits @ .., b';']
                    if (1..=5).contains(&digits.len()) && digits.iter().all(u8::is_ascii_digit) =>
                {
                    if digits == b"11" {
                        StringReply::Osc11(Vec::with_capacity(32))
                    } else {
                        StringReply::Osc
                    }
                }
                [0x1B, b']', digits @ ..]
                    if digits.len() <= 5 && digits.iter().all(u8::is_ascii_digit) => return true,
                b"\x1BP>" | [0x1B, b'P', b'0' | b'1']
                | [0x1B, b'P', b'0' | b'1', b'$' | b'+'] => return true,
                b"\x1BP>|" | [0x1B, b'P', b'0' | b'1', b'$' | b'+', b'r']
                | b"\x1B_G" => StringReply::DcsOrApc,
                [0x1B, b']' | b'P' | b'_', ..] => {
                    if let Ok(Some(alt)) = parse_event(&candidate[..2], false) {
                        self.internal_events.push_back(alt);
                    }
                    for byte in &candidate[2..candidate.len() - 1] {
                        if let Ok(Some(key)) = parse_event(&[*byte], false) {
                            self.internal_events.push_back(key);
                        }
                    }
                    self.buffer.drain(..candidate.len() - 1);
                    return false;
                }
                _ => return false,
            };
            self.buffer.clear();
            self.reply = Some(reply);
            true
        }

        /// Parses `buffer`. `more` tells whether further input is already waiting,
        /// which decides whether a trailing Esc is a key of its own.
        pub(super) fn advance(&mut self, buffer: &[u8], more: bool) {
            let mut rest = buffer;
            while !rest.is_empty() {
                // Paste bytes are opaque until a possible closing tilde. Keep
                // the prefix in the buffer so a split terminator still matches.
                #[cfg(feature = "bracketed-paste")]
                if self.dropping_paste || self.buffer.starts_with(PASTE_START) {
                    let n = rest.iter().position(|&b| b == b'~').map_or(rest.len(), |i| i + 1);
                    let (chunk, tail) = rest.split_at(n);
                    rest = tail;
                    self.buffer.extend_from_slice(chunk);
                    let complete = self.buffer.ends_with(PASTE_END);
                    let limit = MAX_PASTE + PASTE_START.len() + PASTE_END.len();
                    if self.dropping_paste || self.buffer.len() > limit
                        || (self.buffer.len() == limit && !complete)
                    {
                        self.dropping_paste = !complete;
                        if complete {
                            self.buffer = Vec::with_capacity(MAX_REPORT_LEN);
                        } else {
                            // Keep only a possible prefix of the terminator.
                            let start = self.buffer.len().saturating_sub(PASTE_END.len() - 1);
                            self.buffer.copy_within(start.., 0);
                            self.buffer.truncate(PASTE_END.len() - 1);
                            self.buffer.shrink_to(MAX_REPORT_LEN);
                        }
                        continue;
                    }
                    if complete {
                        let end = self.buffer.len() - PASTE_END.len();
                        self.buffer.truncate(end);
                        self.buffer.drain(..PASTE_START.len());
                        let bytes = std::mem::replace(&mut self.buffer, Vec::with_capacity(MAX_REPORT_LEN));
                        let text = String::from_utf8(bytes)
                            .unwrap_or_else(|error| String::from_utf8_lossy(error.as_bytes()).into_owned());
                        self.internal_events.push_back(InternalEvent::Event(Event::Paste(text)));
                    }
                    continue;
                }
                let byte = rest[0];
                rest = &rest[1..];
                let more = !rest.is_empty() || more;

                if self.reply.is_some() {
                    if !self.buffer.is_empty() {
                        // A pending Esc followed by anything but ST starts the
                        // next sequence; clear it for control bytes so Ctrl+C
                        // is not turned into Alt+Ctrl+C.
                        let finished = self.reply.take();
                        if byte == b'\\' {
                            if let Some(StringReply::Osc11(ref payload)) = finished {
                                if let Some((r, g, b)) = parse_osc11_rgb(payload) {
                                    self.internal_events.push_back(InternalEvent::Event(
                                        Event::BackgroundColor(r, g, b),
                                    ));
                                }
                            }
                            self.buffer.clear();
                            continue;
                        }
                        if byte < 0x20 || byte == 0x7F {
                            if byte != 0x1B {
                                self.buffer.clear();
                            }
                        }
                    } else if byte == 0x1B {
                        self.buffer.push(byte);
                        continue;
                    } else if byte == 7 && matches!(self.reply, Some(StringReply::Osc | StringReply::Osc11(_))) {
                        let finished = self.reply.take();
                        if let Some(StringReply::Osc11(ref payload)) = finished {
                            if let Some((r, g, b)) = parse_osc11_rgb(payload) {
                                self.internal_events.push_back(InternalEvent::Event(
                                    Event::BackgroundColor(r, g, b),
                                ));
                            }
                        }
                        continue;
                    } else if byte >= 0x20 && byte != 0x7F {
                        if let Some(StringReply::Osc11(ref mut payload)) = self.reply {
                            if payload.len() < 64 {
                                payload.push(byte);
                            }
                        }
                        continue;
                    } else {
                        // A control key interrupts a cut-off reply.
                        self.reply = None;
                    }
                }

                if self.discarding {
                    // Parameters and the final byte belong to the dropped report.
                    // Anything else interrupts it and is input of its own.
                    self.discarding = (0x20..=0x3F).contains(&byte);
                    if (0x20..=0x7E).contains(&byte) {
                        continue;
                    }
                }

                let interrupted = !(0x20..=0x7E).contains(&byte)
                    && (self.buffer == b"\x1BO"
                        || (self.buffer.starts_with(b"\x1B[") && self.buffer.get(2) != Some(&b'M')));
                if interrupted
                    || cuts_off_mouse_report(&self.buffer, byte)
                    || breaks_utf8(&self.buffer, byte)
                {
                    self.buffer.clear();
                }
                self.buffer.push(byte);

                if self.buffer.len() >= 2 && self.buffer[0] == 0x1B && self.string_header(more) {
                    continue;
                }

                // Two escapes are two keys, or Esc before a sequence of its own:
                // give the first and go on with the second.
                if self.buffer == b"\x1B\x1B" {
                    let esc = Event::Key(KeyCode::Esc.into());
                    self.internal_events.push_back(InternalEvent::Event(esc));
                    self.buffer.pop();
                }

                if in_report_parameters(&self.buffer) {
                    if self.buffer.len() >= MAX_REPORT_LEN {
                        self.buffer.clear();
                        self.discarding = true;
                    }
                    continue;
                }

                match parse_event(&self.buffer, more) {
                    Ok(Some(ie)) => {
                        self.internal_events.push_back(ie);
                        self.buffer.clear();
                    }
                    Ok(None) => {
                        // Event can't be parsed, because we don't have enough bytes for
                        // the current sequence. Keep the buffer and process next bytes.
                    }
                    Err(_) => {
                        // Event can't be parsed (not enough parameters, parameter is not a number, ...).
                        // Clear the buffer and continue with another sequence.
                        self.buffer.clear();
                    }
                }
            }
        }
    }

    impl Iterator for Parser {
        type Item = InternalEvent;

        fn next(&mut self) -> Option<Self::Item> {
            self.internal_events.pop_front()
        }
    }
}
