//! Gives crossterm's input reader a description of the terminal that only it
//! uses, opened non-blocking.
//!
//! crossterm reads again when a chunk completes no event. On a blocking
//! descriptor that read waits for the rest of a paste or escape sequence, past
//! any timeout and interrupt. `O_NONBLOCK` belongs to the open description, so it
//! must not be set on stdin, which the shell shares. crossterm keeps the first
//! terminal it opens: stdin if that is one, else its own `/dev/tty`. With stdin
//! hidden for that moment it opens its own.
//!
//! Without a controlling terminal there is nothing to open, and a terminal on
//! stdin that is not the controlling one is the one to read. In both cases
//! crossterm reads stdin in blocking mode, and a half-received sequence, or a
//! complete one that it drops and so gives no event, can outlast a timeout.

#[cfg(unix)]
pub(crate) use unix::{prepare, reads_without_blocking, Answer};

/// Windows input is not read through a descriptor.
#[cfg(not(unix))]
pub(crate) fn prepare() -> std::io::Result<()> {
    Ok(())
}

#[cfg(unix)]
mod unix {
    use std::ffi::OsStr;
    use std::fs::{self, File};
    use std::io::{self, IsTerminal, Read, Write};
    use std::mem::MaybeUninit;
    use std::os::fd::{AsFd, AsRawFd, OwnedFd, RawFd};
    use std::os::unix::ffi::OsStrExt;
    use std::os::unix::fs::OpenOptionsExt;
    use std::path::PathBuf;
    use std::sync::{Mutex, PoisonError};
    use std::time::{Duration, Instant};

    use ratatui::crossterm::event;

    enum State {
        /// crossterm has no reader yet, so preparing can be tried again.
        Unprepared,
        /// `nonblocking` is true when crossterm's reader is known not to block.
        Ready { nonblocking: bool },
        /// crossterm's reader exists and cannot be made again.
        Failed(String),
    }

    /// Locked only with the GVL held, so a fork never copies it locked.
    static STATE: Mutex<State> = Mutex::new(State::Unprepared);

    /// Call with the GVL held, before anything that creates crossterm's reader.
    pub(crate) fn prepare() -> io::Result<()> {
        let mut state = STATE.lock().unwrap_or_else(PoisonError::into_inner);
        match &*state {
            State::Ready { .. } => return Ok(()),
            State::Failed(message) => return Err(io::Error::other(message.clone())),
            State::Unprepared => {}
        }
        let Some(terminal) = controlling_terminal()? else {
            *state = State::Ready { nonblocking: false };
            return Ok(());
        };
        let on_stdin = io::stdin().is_terminal();
        // Raw mode goes to a terminal on stdin, so keys must be read there too.
        // tcgetpgrp succeeds only on the controlling terminal.
        // SAFETY: tcgetpgrp takes a descriptor number and nothing else.
        if on_stdin && unsafe { libc::tcgetpgrp(libc::STDIN_FILENO) } < 0 {
            *state = State::Ready { nonblocking: false };
            return Ok(());
        }
        let hidden = if on_stdin { Some(HiddenStdin::new()?) } else { None };
        let before = descriptors_on(terminal);
        // Recorded first, so that a panic from here on is not followed by a retry.
        *state = State::Failed("the terminal input reader could not be prepared".into());
        // A zero wait creates the reader and reads nothing.
        let created = event::poll(Duration::ZERO);
        drop(hidden);
        if let Err(error) = created {
            *state = State::Failed(error.to_string());
            return Err(error);
        }
        // The reader works from here on; what is left only decides whether it blocks.
        *state = State::Ready { nonblocking: false };
        let nonblocking = unblock_new(before, terminal)?;
        *state = State::Ready { nonblocking };
        Ok(())
    }

    /// Whether crossterm has a reader that returns when nothing is left to read,
    /// so that it can be drained.
    pub(crate) fn reads_without_blocking() -> bool {
        let state = STATE.lock().unwrap_or_else(PoisonError::into_inner);
        matches!(*state, State::Ready { nonblocking: true })
    }

    /// The terminal's input, to read a device attributes answer away from.
    pub(crate) struct Answer {
        terminal: File,
        /// How much of the answer's start, `ESC [ ?`, has arrived.
        matched: u8,
    }

    impl Answer {
        /// `None` where neither the terminal's own path nor `/dev/tty` opens.
        pub(crate) fn open() -> Option<Self> {
            Some(Self { terminal: open_input()?, matched: 0 })
        }

        /// Reads one byte at a time, discarding, up to the end of the answer
        /// (`ESC [ ? ... c`), and takes nothing after it. `false` means `until`
        /// passed first; the call can then be made again. Raw mode must be on.
        pub(crate) fn discard(&mut self, until: Instant) -> io::Result<bool> {
            let mut byte = [0_u8];
            while Instant::now() < until {
                match self.terminal.read(&mut byte) {
                    Ok(0) => return Ok(true),
                    Ok(_) => match (self.matched, byte[0]) {
                        (_, 0x1b) => self.matched = 1,
                        (1, b'[') => self.matched = 2,
                        (2, b'?') => self.matched = 3,
                        (3, b'0'..=b'9' | b';') => {}
                        (3, b'c') => return Ok(true),
                        _ => self.matched = 0,
                    },
                    Err(error) if error.kind() == io::ErrorKind::WouldBlock => {
                        let left = until.saturating_duration_since(Instant::now());
                        wait_readable(&self.terminal, left)?;
                    }
                    Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
                    Err(error) => return Err(error),
                }
            }
            Ok(false)
        }
    }

    /// A non-blocking descriptor of its own on the terminal that input is read
    /// from: the one on stdin if that is a terminal, as raw mode is set there,
    /// else the controlling terminal.
    ///
    /// The path of a terminal on stdin can be closed to this process, as after
    /// `su`; `/dev/tty` then reaches it if it is the controlling terminal. A
    /// failure to open is not an error: the caller then asks the terminal nothing.
    fn open_input() -> Option<File> {
        let open = |path: PathBuf| {
            File::options().read(true).custom_flags(libc::O_NONBLOCK | libc::O_NOCTTY).open(path)
        };
        if !io::stdin().is_terminal() {
            return open("/dev/tty".into()).ok();
        }
        stdin_path().and_then(open).ok().or_else(|| {
            // SAFETY: tcgetpgrp takes a descriptor number and nothing else.
            let controlling = unsafe { libc::tcgetpgrp(libc::STDIN_FILENO) } >= 0;
            controlling.then(|| open("/dev/tty".into()).ok()).flatten()
        })
    }

    /// The path of the terminal on stdin.
    fn stdin_path() -> io::Result<PathBuf> {
        let mut name = [0_u8; 256];
        // SAFETY: ttyname_r writes at most `name.len()` bytes into `name`.
        let failed =
            unsafe { libc::ttyname_r(libc::STDIN_FILENO, name.as_mut_ptr().cast(), name.len()) };
        if failed != 0 {
            return Err(io::Error::from_raw_os_error(failed));
        }
        let length = name.iter().position(|&byte| byte == 0).unwrap_or(name.len());
        Ok(PathBuf::from(OsStr::from_bytes(&name[..length])))
    }

    /// Returns once `file` has something to read, or `limit` has passed.
    fn wait_readable(file: &File, limit: Duration) -> io::Result<()> {
        let mut waiting = libc::pollfd { fd: file.as_raw_fd(), events: libc::POLLIN, revents: 0 };
        // Rounded up, so that a wait below a millisecond does not spin.
        let millis =
            libc::c_int::try_from(limit.as_micros().div_ceil(1000)).unwrap_or(libc::c_int::MAX);
        // SAFETY: `waiting` is one pollfd, as the count of 1 says.
        match checked(unsafe { libc::poll(&mut waiting, 1, millis) }) {
            Err(error) if error.kind() != io::ErrorKind::Interrupted => Err(error),
            _ => Ok(()),
        }
    }

    /// The device number of `/dev/tty`, or `None` without a controlling terminal.
    fn controlling_terminal() -> io::Result<Option<libc::dev_t>> {
        match File::options().read(true).write(true).open("/dev/tty") {
            Ok(terminal) => device(terminal.as_raw_fd()).map(Some),
            Err(error) if matches!(error.raw_os_error(), Some(libc::ENXIO | libc::ENOENT)) => {
                Ok(None)
            }
            Err(error) => Err(error),
        }
    }

    /// Makes non-blocking the one descriptor on `terminal` that is open now and
    /// was not `before`: the one the reader opened.
    ///
    /// Ruby releases the GVL around `open`, so other threads can open files while
    /// the reader is created. With none or several new ones, or no list of them,
    /// which is the reader's is unknown: nothing is changed and it stays blocking.
    fn unblock_new(before: Option<Vec<RawFd>>, terminal: libc::dev_t) -> io::Result<bool> {
        let (Some(before), Some(after)) = (before, descriptors_on(terminal)) else {
            return Ok(false);
        };
        let mut new = after.into_iter().filter(|fd| !before.contains(fd));
        let (Some(reader), None) = (new.next(), new.next()) else {
            return Ok(false);
        };
        // SAFETY: F_GETFL takes no argument and is defined for any number.
        let flags = checked(unsafe { libc::fcntl(reader, libc::F_GETFL) })?;
        // SAFETY: F_SETFL takes an integer, and `reader` was just found to be open
        // on this terminal.
        checked(unsafe { libc::fcntl(reader, libc::F_SETFL, flags | libc::O_NONBLOCK) })?;
        Ok(true)
    }

    /// The open descriptors on the device `terminal`, where they can be listed.
    fn descriptors_on(terminal: libc::dev_t) -> Option<Vec<RawFd>> {
        let listed = fs::read_dir("/dev/fd").ok()?;
        Some(
            listed
                .filter_map(|entry| entry.ok()?.file_name().to_str()?.parse().ok())
                .filter(|&fd| device(fd).is_ok_and(|found| found == terminal))
                .collect(),
        )
    }

    /// The device a descriptor is open on. `fd` may be any number: one that is
    /// not open is reported as an error.
    fn device(fd: RawFd) -> io::Result<libc::dev_t> {
        let mut status = MaybeUninit::<libc::stat>::uninit();
        // SAFETY: fstat is defined for any number and writes only into `status`,
        // which is large enough.
        checked(unsafe { libc::fstat(fd, status.as_mut_ptr()) })?;
        // SAFETY: fstat succeeded, so it filled `status`.
        Ok(unsafe { status.assume_init() }.st_rdev)
    }

    fn checked(result: libc::c_int) -> io::Result<libc::c_int> {
        if result < 0 {
            Err(io::Error::last_os_error())
        } else {
            Ok(result)
        }
    }

    /// Stdin replaced by `/dev/null` until this is dropped.
    struct HiddenStdin(OwnedFd);

    impl HiddenStdin {
        fn new() -> io::Result<Self> {
            let saved = io::stdin().as_fd().try_clone_to_owned()?;
            replace_stdin(File::open("/dev/null")?.as_raw_fd())?;
            Ok(Self(saved))
        }
    }

    impl Drop for HiddenStdin {
        fn drop(&mut self) {
            if let Err(error) = replace_stdin(self.0.as_raw_fd()) {
                // Not eprintln!: it panics if stderr fails, and a panic in drop
                // may abort. There is nowhere else to report.
                let _ = writeln!(io::stderr(), "ratatui-rb: stdin restore failed: {error}");
            }
        }
    }

    fn replace_stdin(source: RawFd) -> io::Result<()> {
        loop {
            // SAFETY: dup2 takes two numbers and is defined for any of them;
            // std keeps no state about which file descriptor 0 is open on.
            match checked(unsafe { libc::dup2(source, libc::STDIN_FILENO) }) {
                Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
                result => return result.map(|_| ()),
            }
        }
    }
}
