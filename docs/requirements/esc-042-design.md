# esc-042: waiting Esc presses are separate keys (0.4.2)

Contract: `docs/requirements/esc-042.allium`.

## Design

`parse_event` answers `ESC ESC` with one Esc and `advance` then clears both
bytes. In `Parser::advance` of `source/unix/tty.rs` (compiled) and `mio.rs`
(not compiled, kept the same), when the buffer is exactly `ESC ESC`, queue one
Esc and keep the second escape as the start of the next input.

- `ESC ESC` gives two Esc, `ESC ESC ESC` three, `ESC ESC [ A` Esc and Up.
- `ESC /` and `ESC a` stay Alt: a terminal sends these bytes for Alt, and the
  time between them is lost once they wait together.
- A terminal that sends `ESC ESC` for Alt+Esc or Alt+arrow gives Esc and the
  key. The kitty keyboard protocol sends neither form.

## Promise ledger

| Requirement | Task |
|-------------|------|
| Each waiting Esc is a key; arrows after it survive; Alt kept | 1 |
| Vendored patch, its note, docs, version 0.4.2 | 1 |

## Verification

Run the terminal input and report examples, all specs, and the alternate `mio` source check. Rebuild the vendored sources from the published crate and patch. Test rapid Esc, Alt and arrows with a pseudo-terminal. The generated Bundler lock and the local proof harness are verification inputs, not library sources.
