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
//! crossterm reads stdin in blocking mode and a half-received sequence can
//! outlast a timeout.

#[cfg(unix)]
pub(crate) use unix::prepare;

/// Windows input is not read through a descriptor.
#[cfg(not(unix))]
pub(crate) fn prepare() -> std::io::Result<()> {
    Ok(())
}

#[cfg(unix)]
mod unix {
    use std::fs::{self, File};
    use std::io::{self, IsTerminal, Write};
    use std::mem::MaybeUninit;
    use std::os::fd::{AsFd, AsRawFd, OwnedFd, RawFd};
    use std::sync::{Mutex, PoisonError};
    use std::time::Duration;

    use ratatui::crossterm::event;

    enum State {
        /// crossterm has no reader yet, so preparing can be tried again.
        Unprepared,
        Ready,
        /// crossterm's reader exists and cannot be made again.
        Failed(String),
    }

    /// Locked only with the GVL held, so a fork never copies it locked.
    static STATE: Mutex<State> = Mutex::new(State::Unprepared);

    /// Call with the GVL held, before anything that creates crossterm's reader.
    pub(crate) fn prepare() -> io::Result<()> {
        let mut state = STATE.lock().unwrap_or_else(PoisonError::into_inner);
        match &*state {
            State::Ready => return Ok(()),
            State::Failed(message) => return Err(io::Error::other(message.clone())),
            State::Unprepared => {}
        }
        let Some(terminal) = controlling_terminal()? else {
            *state = State::Ready;
            return Ok(());
        };
        let on_stdin = io::stdin().is_terminal();
        // Raw mode goes to a terminal on stdin, so keys must be read there too.
        // tcgetpgrp succeeds only on the controlling terminal.
        // SAFETY: tcgetpgrp takes a descriptor number and nothing else.
        if on_stdin && unsafe { libc::tcgetpgrp(libc::STDIN_FILENO) } < 0 {
            *state = State::Ready;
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
        *state = State::Ready;
        unblock_new(before, terminal)
    }

    /// The device number of `/dev/tty`, or `None` without a controlling terminal.
    fn controlling_terminal() -> io::Result<Option<libc::dev_t>> {
        match File::options().read(true).write(true).open("/dev/tty") {
            Ok(terminal) => device(terminal.as_raw_fd()).map(Some),
            Err(error) if matches!(error.raw_os_error(), Some(libc::ENXIO | libc::ENOENT)) => Ok(None),
            Err(error) => Err(error),
        }
    }

    /// Makes non-blocking the one descriptor on `terminal` that is open now and
    /// was not `before`: the one the reader opened.
    ///
    /// Ruby releases the GVL around `open`, so other threads can open files while
    /// the reader is created. With none or several new ones, or no list of them,
    /// which is the reader's is unknown: nothing is changed and it stays blocking.
    fn unblock_new(before: Option<Vec<RawFd>>, terminal: libc::dev_t) -> io::Result<()> {
        let (Some(before), Some(after)) = (before, descriptors_on(terminal)) else {
            return Ok(());
        };
        let mut new = after.into_iter().filter(|fd| !before.contains(fd));
        let (Some(reader), None) = (new.next(), new.next()) else {
            return Ok(());
        };
        // SAFETY: F_GETFL takes no argument and is defined for any number.
        let flags = checked(unsafe { libc::fcntl(reader, libc::F_GETFL) })?;
        // SAFETY: F_SETFL takes an integer, and `reader` was just found to be open
        // on this terminal.
        checked(unsafe { libc::fcntl(reader, libc::F_SETFL, flags | libc::O_NONBLOCK) })?;
        Ok(())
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
