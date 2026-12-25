# Backends and the Terminal

The `Terminal` is your interface to the terminal emulator. It owns a backend that manages raw mode,
the alternate screen, and drawing to the screen. ratatui-rb provides two kinds of terminals: a
real terminal for user applications, and a headless test terminal for unit tests.

## Real vs. test terminals

### Real terminal (crossterm backend)

```ruby
terminal = Ratatui::Terminal.new
```

This creates a terminal using the crossterm backend, which:

- Puts the terminal in **raw mode** automatically (disables line buffering, echoing, and CTRL-C
  handling—each keystroke is delivered raw to your app).
- Switches to the **alternate screen** automatically (preserves your shell session; when the app
  closes, the previous terminal content reappears).
- Supports mouse reporting via `terminal.enable_mouse`, which `close` or
  `terminal.disable_mouse` turns off again.

After drawing, the terminal computes and flushes only the changed cells to the screen, so
performance is efficient even though you redraw every frame.

### Test terminal (headless backend)

```ruby
terminal = Ratatui::Terminal.test(width, height)
```

This creates a headless terminal that renders to an in-memory buffer instead of the real terminal.
Useful for:

- **Smoke tests** — Verify your app doesn't crash when rendering a single frame.
- **Widget tests** — Render a widget to a buffer and inspect the output cell by cell.
- **Input-to-output verification** — Simulate a sequence of events, render, and check the result.

The test terminal stores the frame in `terminal.buffer`, which you can inspect:

```ruby
terminal = Ratatui::Terminal.test(80, 24)
terminal.draw do |frame|
  frame.render_widget(my_widget, frame.area)
end

# Inspect the rendered buffer
buffer = terminal.buffer
(0...24).each do |y|
  (0...80).each do |x|
    cell = buffer.cell(x, y)
    puts cell.symbol  # Character rendered at (x, y)
    puts cell.style   # Style (color, modifiers)
  end
end
```

## Terminal lifecycle

All terminals must be closed when done:

```ruby
terminal = Ratatui::Terminal.new
begin
  # Your app loop
ensure
  terminal.close
end
```

`Terminal.new` restores the previous terminal state on close (leaves raw mode and the alternate
screen). `Terminal.test` simply resets its buffer.

`close` also turns off bracketed paste and keyboard enhancement if the program
turned them on. `disable_bracketed_paste` and `disable_keyboard_enhancement` do
so earlier. See [event handling](event-handling.md) for what the modes do.

A `draw` block suspended in a fiber that is never resumed, for example inside an
abandoned `Enumerator`, leaves the terminal busy: `close` raises. The screen is
restored when Ruby frees the terminal, which it does at exit.

Only one open terminal at a time is supported. Every `Terminal.new` uses the same
screen, so when Ruby frees one that was never closed, it gives that screen back,
even while another terminal is using it.

Check if a terminal is closed:

```ruby
terminal.closed? # => true after close, false otherwise
```

Using a closed terminal raises a `RuntimeError`:

```ruby
terminal.close
terminal.draw { |frame| ... } # => RuntimeError: Terminal is closed
```

## Terminal methods

### Drawing

```ruby
terminal.draw { |frame| ... }
```

Hands you a `Frame` for the current backbuffer. Render your widgets inside the block. On return,
the terminal computes the diff and flushes changed cells to the screen.

To keep a large redraw from tearing, ask for synchronized output:

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  terminal.draw(synchronized: true) { |frame| frame.render_full("All at once") }
ensure
  terminal.close
end
```

The frame is sent between the begin and end marks of one synchronized update,
also when the block raises. Terminals without the feature ignore the marks. The
screen does not change while the block runs, so keep the block short.

### Reading and restyling cells

Inside `draw` you can look at what is drawn and change its style, for effects
such as a highlight that moves across a line:

```ruby
require "ratatui"

terminal = Ratatui::Terminal.test(10, 1)
terminal.draw do |frame|
  frame.render_full("Loading...")
  frame.set_cell_style(0, 0, Ratatui::Style.new.fg(:cyan)) if frame.cell(0, 0)
end
puts terminal.cell(0, 0).style.fg
```

`cell` returns a copy, or nil outside the area. `set_cell_style` keeps the
character and raises `ArgumentError` outside the area. A terminal colours a wide
character from its first cell, so restyling its second cell restyles the first
too. The frame cannot be used after the block returns.

### Size and cursor

```ruby
size = terminal.size           # => Ratatui::Size(width, height)
terminal.hide_cursor
terminal.show_cursor
frame.set_cursor_position(x, y) # Position cursor for input fields
```

### Clearing

```ruby
terminal.clear  # Blank the screen
```

### Inspection (test only)

```ruby
buffer = terminal.buffer  # => Ratatui::Buffer
                          # Raises if terminal is not a test backend
```

## Raw mode and alternate screen

Both raw mode and alternate screen are managed by `Terminal.new` and restored on `close`. You do
not need to enable them explicitly.

**Raw mode** means:

- Each keystroke is delivered to your app without waiting for Enter.
- CTRL-C does not terminate the app; your code handles it.
- Input is not echoed to the screen.
- Line editing (cursor keys, backspace) are not handled by the terminal.

**Alternate screen** means:

- Your app renders to a separate buffer, preserving the shell's command history and prompt.
- When your app closes, the terminal switches back, and the previous content reappears.

If you need to understand how these work in the underlying crossterm library, see the [crossterm
documentation](https://github.com/crossterm-rs/crossterm).

## See also

- [Event Handling](event-handling.md) — polling and reading keyboard and mouse events.
- [Rendering](rendering.md) — how the draw cycle works and what you can render.
- [Widgets](widgets.md) — the available widgets and how to compose them.
