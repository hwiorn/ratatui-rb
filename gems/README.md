# Extension gems

Each directory here is a gem that extends `ratatui-rb`. They live in this
repository so the core binding and the extensions release together and share
one contract, one review and one CI workflow.

| Gem | Upstream | Kind | Draws with | State |
|-----|----------|------|------------|-------|
| `ratatui-spinner` | `ratatui/ratatui-spinner` | pure Ruby | `Frame#set_cell` | done |
| `ratatui-textarea` | `ratatui/ratatui-textarea` | pure Ruby | `Frame#set_string` | done |
| `ratatui-tui-widgets` | `ratatui/tui-widgets` | pure Ruby | `Frame#set_cell`, `Frame#set_string` | initial subset (Card, Popup, Equalizer, BoxChar, BigText, TextPrompt, ScrollView, QRCode) |
| `ratatui-interact` | `Brainwires/ratatui-interact` | pure Ruby | core cells/strings for controls | initial focus/mouse/router and control subset |
| `ratatui-tachyonfx` | `tachyonfx/tachyonfx` | native | value-based core Frame bridge | initial foreground FadeTo |
| `ratatui-image` | `ratatui/ratatui-image` | native | value-based core Frame bridge | initial PNG/JPEG Kitty/Sixel |

A pure Ruby extension needs no Rust toolchain to install. An extension that
has to be native (tachyonfx, ratatui-image) uses its own gem-local Cargo workspace and needs Rust plus Ruby development
headers for source installation. Native gems do not depend on the monorepo root
at installation time and do not share Rust ABI with core. These are scoped
initial APIs, not complete upstream ports.

## The seam an extension draws with

`ratatui-rb` 0.6.0 adds three methods to `Ratatui::Frame`:

```ruby
frame.set_cell(x, y, Ratatui::Cell.new("⠋"))  # one cell, absolute position
frame.set_string(x, y, "loading", style)      # a string, absolute position
frame.content                                   # the cells of the frame, in row order
```

They take the same arguments and raise the same errors as
`Ratatui::Buffer#set_cell`, so an extension can draw into a frame during a
draw block and into a buffer in a test with the same code.

## What a native extension may not do

Two shared objects do not share Rust types, even when they link the same
`ratatui-core` version and the same `Cargo.lock`. A native extension
therefore does not hand a Rust type pointer to Ruby as an object. It crosses
the boundary with basic types and JSON serializable values only, and returns
a `String`, an `Array` or a `Hash`.

The contract is `docs/requirements/native-extension-bridge.allium`.

## The contracts

The contract of the extensions is `docs/requirements/extension-gems.allium`,
the design is `docs/requirements/extension-gems-design.md` and the ledger is
`docs/requirements/extension-gems.ledger.json`.
