# ratatui-tui-widgets

The [tui-widgets](https://github.com/ratatui/tui-widgets) collection for
[ratatui-rb](https://github.com/hwiorn/ratatui-rb).

This release carries eight of the widgets of the collection, ported to Ruby:

| Widget | Upstream crate | What it does |
|--------|----------------|--------------|
| `Ratatui::Widgets::Card` | `tui-cards` | Draws a playing card with the rank art and the four colour suit symbol |
| `Ratatui::Widgets::Popup` | `tui-popup` | Draws a popup that sizes itself to its body and centers itself |
| `Ratatui::Widgets::Equalizer` | `tui-equalizer` | Draws a vertical bar for every frequency band |
| `Ratatui::Widgets::BoxChar` | `tui-box-text` | Draws one character with line drawing characters |
| `Ratatui::Widgets::BigText` | `tui-big-text` | Draws text in a big 8x8 pixel font |
| `Ratatui::Widgets::QRCode` | `tui-qrcode` concepts | Encodes text with rqrcode and draws a complete matrix with quiet zone |
| `Ratatui::Widgets::TextPrompt` | `tui-prompts` concepts | Single-line grapheme editing and submit/cancel lifecycle |
| `Ratatui::Widgets::ScrollView` | `tui-scrollview` concepts | Views an off-screen buffer with two-axis scrolling |

`Ratatui::Widgets::ScrollView` owns an off-screen buffer. Draw into `view.buffer`, then call `view.render(frame, area, state)` with a `ScrollViewState.new(x: 0, y: 0)`. Offsets clamp to the content; call render explicitly rather than native widget dispatch. Scrollbar decoration is not included.

`TextPrompt` is a text-only subset, not full upstream prompt API parity. Use
`prompt.handle(event)`, inspect `prompt.value` and `prompt.status`, and call
`prompt.render(frame, area)` explicitly. Pasted newlines become spaces.
`reset` restores the initial value.

`QRCode.new(text)` uses rqrcode 2.2 (Ruby 3.1 compatible). `code.size` includes
a four-module quiet zone. Render with `code.render(frame, area)`; an area
smaller than `code.size` in either dimension is rejected before any writes.
One terminal cell represents each module. Terminal cell aspect ratios vary,
so this is a cell rendering API, not a guarantee of scanner readability. `tui-bar-graph` and `tui-scrollbar` are left out because `ratatui-rb`
already binds the `BarChart` and the `Scrollbar` of the core library.

## Installation

```sh
gem install ratatui-tui-widgets
```

This extension gem and rqrcode are pure Ruby. Installing the native
ratatui-rb dependency from source still requires a Rust toolchain. It needs
ratatui-rb 0.6.0 or newer for the frame seam it draws with.

## Usage

```ruby
require "ratatui"
require "ratatui/tui_widgets"

terminal = Ratatui::Terminal.new
begin
  loop do
    terminal.draw do |frame|
      frame.render_widget(Ratatui::Widgets::Card.new(rank: :ace, suit: :spades), frame.area)
      frame.render_widget(Ratatui::Widgets::Popup.new("press any key"), frame.area)
    end
    break if Ratatui::Events.read[:key] == "q"
  end
ensure
  terminal.close
end
```

## Testing

Every widget draws into anything that takes a cell, so a test can read the
cells back from a buffer.

```ruby
buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 14, 9))
Ratatui::Widgets::Card.new(rank: :ace, suit: :spades).render(buffer, buffer.area)
buffer.cell(0, 0).symbol # => "╭"
```

The pixel glyphs of `BigText` come from the font8x8 crate. Its license and the
license of the tui-widgets collection are in
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

## License

[MIT](LICENSE) © 2026 Tim Lee.

The widget behaviour follows the tui-widgets collection, which is published
under the MIT license or the Apache License 2.0 at your option.
