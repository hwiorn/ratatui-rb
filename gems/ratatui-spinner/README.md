# ratatui-spinner

Spinner animations for [ratatui-rb](https://github.com/hwiorn/ratatui-rb).

The spinner owns the tick, so the application decides when the animation
advances. It draws into anything that takes a cell: a frame during a draw
block, or a buffer built for a test.

## Installation

```sh
gem install ratatui-spinner
```

This gem is pure Ruby, so installing it needs no Rust toolchain. It needs
ratatui-rb 0.6.0 or newer for the frame seam it draws with.

## Usage

```ruby
require "ratatui"
require "ratatui/spinner"

spinner = Ratatui::Spinner.new
terminal = Ratatui::Terminal.new
begin
  loop do
    terminal.draw do |frame|
      spinner.tick!
      spinner.render(frame, frame.area)
    end
    sleep 0.1
  end
ensure
  terminal.close
end
```

Styles: `:dots` (the default braille dots), `:line` and `:bounce`. A style
name that is not known raises an `ArgumentError` that lists the known ones.

```ruby
Ratatui::Spinner.new(name: :line, style: Ratatui::Style.new.fg(:cyan))
```

## Testing

The spinner draws into a buffer, so a test can read the cell back.

```ruby
buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 1))
Ratatui::Spinner.new.render(buffer, Ratatui::Rect.new(0, 0, 4, 1))
buffer.cell(0, 0).symbol # => "⠋"
```

## License

[MIT](LICENSE) © 2026 Tim Lee.
