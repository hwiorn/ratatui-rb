# Event Handling

In `ratatui-rb`, rendering and event handling are separate concerns. The `Terminal` owns the draw
cycle; you own the polling and input loop.

## The render-poll-update cycle

A typical ratatui-rb application follows this pattern:

```ruby
terminal = Ratatui::Terminal.new

loop do
  # 1. Draw the current state
  terminal.draw do |frame|
    # Render widgets based on app state
  end

  # 2. Poll for events (non-blocking, with timeout)
  if Ratatui::Events.poll(200) # milliseconds
    # 3. Read and handle the event
    event = Ratatui::Events.read
    break if should_quit(event)
    handle_event(app_state, event)
  end
ensure
  terminal.close
end
```

This cycle repeats: draw, poll with a timeout, read events, update state, and repeat. The timeout
(in milliseconds) controls your frame rate and responsiveness—lower values (e.g., 33 ms) for ~30
fps animations; higher values (e.g., 200 ms) for idle applications that only respond to input.

## Polling for events

`Ratatui::Events.poll(timeout_ms)` checks whether an event is available without blocking for longer
than `timeout_ms`. It returns `true` if an event is ready, `false` if the timeout expired.

This is useful for:

- **Animated apps** — Redraw on a steady cadence (e.g., every 33 ms) so animations stay smooth
  even if no input arrives.
- **Responsive apps** — Quit immediately when the user presses a key, without waiting for the next
  animation frame.

Use a **tight loop** (small timeout) only if you need high frame rate or low input latency. For
idle apps that wait for user input, use a higher timeout to reduce CPU usage.

## Reading events

`Ratatui::Events.read` blocks until an event arrives (or a signal is received), then returns the
event as a plain `Hash` keyed by Symbols.

### Key events

```ruby
{
  type: :key,
  key: "a",           # Single character (e.g., "q", "1") or named Symbol (e.g., :enter, :backspace)
  modifiers: [:ctrl], # Array of [:ctrl, :shift, :alt], empty if none
  kind: :press        # :press, :repeat, or :release
}
```

Single characters and printable symbols are returned as strings (e.g., `"a"`, `" "` for space).
Special keys are returned as Symbols: `:enter`, `:esc`, `:backspace`, `:tab`, `:delete`, `:home`,
`:end`, `:page_up`, `:page_down`, `:up`, `:down`, `:left`, `:right`, `:f1` through `:f12`, etc.

Handle keys by type and content:

```ruby
handle = lambda do |event|
  next unless event[:type] == :key

  key = event[:key]
  modifiers = event[:modifiers]

  # Check for specific keys
  case key
  when "q"      then quit = true
  when :enter   then submit_input
  when :up      then move_up
  when :backspace then delete_char
  else
    # Handle single-character input
    if key.is_a?(String) && key.length == 1
      input_buffer << key
    end
  end
end
```

### Mouse events

First, enable mouse capture:

```ruby
Ratatui::Events.enable_mouse
```

Then, mouse events arrive in the same `read` stream:

```ruby
{
  type: :mouse,
  action: :down,              # :down, :up, :drag, :scroll_down, :scroll_up, :scroll_left, :scroll_right
  button: :left,              # :left, :middle, :right (not all actions use button)
  column: 10,                 # x coordinate in cells
  row: 5,                     # y coordinate in cells
  modifiers: [:ctrl]          # Array of modifiers
}
```

Handle mouse events:

```ruby
handle = lambda do |event|
  case event[:type]
  when :key
    # Handle keyboard
  when :mouse
    case event[:action]
    when :down, :drag
      draw_at(event[:column], event[:row])
    when :scroll_down
      scroll_down
    when :scroll_up
      scroll_up
    end
  end
end
```

After your app exits, disable mouse capture to restore normal terminal behavior:

```ruby
Ratatui::Events.disable_mouse
```

## Handling multiple event sources

Because `Events.read` is blocking, apps with multiple inputs (network, timers, file I/O) typically
use one of these approaches:

- **Multiplexed polling** — Use a non-blocking read with a select/poll mechanism on the file
  descriptor returned by the backend's event source.
- **Multiple threads** — Spawn a thread that reads events and sends them to the main loop via a
  message queue; the main thread wakes on a timeout or message arrival.
- **Integration with an event loop** — Embed the render-poll-update cycle in a larger async runtime
  or event reactor.

This is backend-dependent and beyond the scope of ratatui-rb itself; see your terminal library's
documentation.

## A complete example

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
input = ""
messages = []

Ratatui::Events.enable_mouse

begin
  loop do
    terminal.draw do |frame|
      # Render input box and message list
      input_widget = Ratatui::Widgets::Paragraph.new(input)
                      .block(Ratatui::Widgets::Block.bordered.title("Input"))
      frame.render_widget(input_widget, frame.area)
    end

    if Ratatui::Events.poll(100)
      event = Ratatui::Events.read

      case event[:type]
      when :key
        case event[:key]
        when "q" then break
        when :enter
          messages << input
          input = ""
        when :backspace
          input.chomp!
        else
          input += event[:key] if event[:key].is_a?(String) && event[:key].length == 1
        end
      when :mouse
        if event[:action] == :down
          # Respond to clicks
        end
      end
    end
  end
ensure
  Ratatui::Events.disable_mouse
  terminal.close
end
```

## See also

- [Rendering](rendering.md) — the draw cycle and how to structure your render function.
- [Widgets](widgets.md) — what you can render in response to events.
- [Backends and the Terminal](backends.md) — how the terminal and events are initialized.
