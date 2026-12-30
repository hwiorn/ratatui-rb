# ratatui-tui-widgets

The [tui-widgets](https://github.com/ratatui/tui-widgets) collection for
[ratatui-rb](https://github.com/hwiorn/ratatui-rb).

This release carries three of the widgets of the collection, ported to Ruby:

| Widget | Upstream crate | What it does |
|--------|----------------|--------------|
| `Ratatui::Widgets::Card` | `tui-cards` | Draws a playing card with the rank art and the four colour suit symbol |
| `Ratatui::Widgets::Popup` | `tui-popup` | Draws a popup that sizes itself to its body and centers itself |
| `Ratatui::Widgets::Equalizer` | `tui-equalizer` | Draws a vertical bar for every frequency band |
| `Ratatui::Widgets::BoxChar` | `tui-box-text` | Draws one character with line drawing characters |
| `Ratatui::Widgets::BigText` | `tui-big-text` | Draws text in a big 8x8 pixel font |

The collection also holds `tui-prompts` and `tui-qrcode`, and `tui-scrollview`
scrolls a widget. They are not in this release: `tui-prompts` is a prompt
state machine, `tui-qrcode` needs a QR encoder and `tui-scrollview` scrolls a
widget. `tui-bar-graph` and `tui-scrollbar` are left out because `ratatui-rb`
already binds the `BarChart` and the `Scrollbar` of the core library.

## Installation

```sh
gem install ratatui-tui-widgets
```

This gem is pure Ruby, so installing it needs no Rust toolchain. It needs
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
