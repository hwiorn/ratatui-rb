# Extension gems

Each directory here is a gem that extends `ratatui-rb`. They live in this
repository so the core binding and the extensions release together and share
one contract, one review and one CI workflow.

| Gem | Upstream | Kind | Draws with |
|-----|----------|------|------------|
| `ratatui-spinner` | `ratatui/ratatui-spinner` | pure Ruby | `Frame#set_cell` |

A pure Ruby extension needs no Rust toolchain to install. An extension that
has to be native (tachyonfx, ratatui-image) is built from the Cargo workspace
at the repository root, so it links the same `ratatui-core` version as the
core binding.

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

The contract is `docs/requirements/extension-gems.allium` and the design is
`docs/requirements/extension-gems-design.md`.
