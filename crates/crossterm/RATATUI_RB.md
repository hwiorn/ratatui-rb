# crossterm 0.29.0, patched for ratatui-rb

This folder is the published crossterm 0.29.0 (`Cargo.toml`, `LICENSE` and
`src/`), with the changes in `ratatui-rb.patch` and no others. The root
`Cargo.toml` puts it in place of the published crate. crossterm is under the MIT
License (`LICENSE`).

## Why

A terminal report such as `ESC [ ? 997 ; 1 n` (the colour scheme changed) made
the published parser wait for a final `u` or `c`, and every key typed meanwhile
was lost, Ctrl+C included. Upstream has fixed the loss
(https://github.com/crossterm-rs/crossterm/pull/1106) and proposed the event
(https://github.com/crossterm-rs/crossterm/pull/1052); neither is in a published
release.

## What changed

- `ESC [ ? 997 ; 1 n` and `; 2 n` give the new `Event::ColorSchemeChanged` with a
  new `ColorScheme` (`Dark` or `Light`).
- Every other `ESC [ ?` sequence without a parser ends at its final byte
  (0x40 to 0x7E) and is dropped. So does `ESC [ ? u`, which has no flags.
- `ESC [ >` sequences end at their final byte and are dropped. Before, the parser
  gave up at `>` and read the rest as typed keys. The limit: typed input looks the
  same, so after Alt+[ and then `>`, every byte from 0x20 to 0x3F, and the byte
  that ends the sequence, is taken as part of it (`Alt+[ > space / h i` gives only
  `i`).
- A byte that no such sequence can hold (outside 0x20 to 0x7E), such as Ctrl+C,
  ends it and is read as input of its own.
- Two waiting escapes give one Esc key, and the second starts the next input, so
  `ESC ESC` is two Esc keys and `ESC ESC [ A` is Esc and Up. Before, `ESC ESC`
  gave one Esc, and `ESC ESC [ A` gave Esc, `[` and Shift+A. `ESC` and then another
  byte is still Alt and that key. The limit: a terminal that sends `ESC ESC` for
  Alt+Esc or Alt+arrow gives Esc and then the key. `spec/terminal_input_spec.rb`
  says what must still hold.

- TTY and Mio share one parser. It resynchronizes interrupted UTF-8, CSI and
  SS3, validates modifiers and event kinds, and discards overlong CSI parameters.
  The 256-byte CSI limit includes the final byte. Pastes above 8 MiB are
  discarded through their terminator. X10 coordinates remain raw bytes.
- The keyboard probe drops stale replies, retains other events in order and
  uses one deadline. It yields to incomplete input or a large backlog rather
  than reading into an unbounded queue. Windows surrogate pairing is scoped to
  the input stream.
- Screen dimensions are checked on the same size query used by automatic
  resize. The Unix query writer targets the input terminal without changing
  the blocking mode of the application's descriptors.

- Known device string replies (`ESC ] <1..5 digits> ;` OSC, `ESC P>|` /
  `ESC P[01][$+]r` DCS, and `ESC _G` APC) are discarded without retaining their
  bodies until BEL (for OSC) or ST (`ESC \`), except OSC 11: its RGB payload
  retains at most 64 bytes and produces `Event::BackgroundColor` for valid
  replies terminated by BEL or ST. Other replies interrupt cleanly on control
  bytes or a non-ST escape. Non-matching short prefixes replay as Alt keys and
  ordinary characters.

## Check

    ruby script/check_crossterm.rb

It takes the published crate from cargo's cache or crates.io, checks it against
the checksum `Cargo.lock` held, and compares the difference with
`ratatui-rb.patch`.

## Dropping it

First replace the vendored `terminal::MAX_SCREEN_CELLS` guard used by
`ext/ratatui_rb/src/buffer.rs` and the Unix `event::query_output` helper used by
`ext/ratatui_rb/src/terminal.rs`. Verify input, query, resize, paste, hangup and
Windows surrogate handling as well as colour-scheme reports against the new
release. Then delete this folder, the `[patch]` and
`exclude` lines in the root `Cargo.toml`, `script/check_crossterm.rb` with its CI
step, and the `crates` lines in the gemspec; run `cargo update -p crossterm`; and
match the event's names in `ext/ratatui_rb/src/events.rs`.
`spec/terminal_reports_spec.rb` says what must still hold.
