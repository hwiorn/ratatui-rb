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

Esc presses that wait while your program is busy arrive as one `:esc` each, and an arrow key
pressed after them stays an arrow. A terminal without the extended key protocol sends Alt and a
key as Esc followed by that key, so Esc and then `/` waiting together read as Alt+`/`. Such a
terminal that sends two Esc bytes for Alt+Esc or Alt+arrow gives `:esc` and then the key.
This holds since 0.4.2, and not on Windows.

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

### Pasted text

A terminal normally types pasted text as if each character were a key, so a
pasted newline looks like Enter. With bracketed paste enabled the whole text
arrives as one event, `{ type: :paste, text: "..." }`:

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  terminal.enable_bracketed_paste
  text = +""
  loop do
    terminal.draw { |frame| frame.render_full(text) }
    event = Ratatui::Events.read
    break if event[:key] == "q"

    text << event[:text] if event[:type] == :paste
  end
ensure
  terminal.close
end
```

The terminal must remove the paste end marker (`ESC[201~`) from the pasted text;
one left in ends the paste there. Windows reports pasted text as keys.

### Shift+Enter and key releases

`enable_keyboard_enhancement` asks the terminal for its extended key protocol and
returns whether it has one:

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  status = terminal.enable_keyboard_enhancement ? "Shift+Enter works" : "No Shift+Enter"
  loop do
    terminal.draw { |frame| frame.render_full("#{status}, q quits") }
    event = Ratatui::Events.read
    next unless event[:type] == :key && event[:kind] != :release
    break if event[:key] == "q"

    status = "New line" if event[:key] == :enter && event[:modifiers].include?(:shift)
  end
ensure
  terminal.close
end
```

With the protocol, keys also report `:repeat` and `:release`. Request it before
starting other readers or drawing. On Unix a single two-second deadline covers
the keyboard flags and device attributes. A missing or partial reply no longer
leaves a reader waiting forever. Keys received during the query are delivered
in order, and old replies do not enable the mode. Windows returns false.

An unfinished paste or partial character takes priority over the probe. If
the application has not drained its input, the probe stops reading ahead after
4,096 events or 1 MiB of queued paste storage. A single paste stays intact
even if it crosses this read-ahead budget. Read the input before retrying.
Keep the same terminal open until the query returns.

Unix CSI sequences are limited to 256 bytes including the final byte. Unknown,
malformed and oversized reports do not generate a fallback key press. A
bracketed paste of up to 8 MiB is returned as one event, with invalid UTF-8
replaced by U+FFFD. Larger pastes are discarded through the closing marker;
control bytes inside are not interpreted as commands.

### Mouse events

First, turn mouse reporting on for the terminal:

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  terminal.enable_mouse(motion: :drag)
  seen = "move the wheel, q quits"
  loop do
    terminal.draw { |frame| frame.render_full(seen) }
    event = Ratatui::Events.read
    break if event[:key] == "q"

    seen = event[:action].to_s if event[:type] == :mouse
  end
ensure
  terminal.close
end
```

`motion: :drag`, the default, reports presses, releases, drags and the wheel.
`motion: :all` also reports movement without a button. On Windows both report all
movement. Then, mouse events arrive in the same `read` stream:

```ruby
{
  type: :mouse,
  action: :down,              # :down, :up, :drag, :moved, :scroll_down, :scroll_up, :scroll_left, :scroll_right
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

`terminal.close` turns the mouse off, and `terminal.disable_mouse` does so
earlier. The terminal may already have sent reports when it learns of that, and a
shell would print them. So with the mouse on, `close` asks the terminal for its
device attributes and discards what arrives up to the answer, which comes after
every report. That includes keys typed but not yet read. To keep those, call
`disable_mouse`, read events until none arrive, and then close. `close` waits at
most 0.8 seconds for the answer, and skips this after a panic.
With another thread blocked in `Events.read`, `close` often waits the full 0.8 s,
and over a slow link a report that arrives in two parts more than 10 ms apart
can cost typed keys, up to the next `m` or `M`, after a reopen in the same
process.

The older `Ratatui::Events.enable_mouse` and `disable_mouse` still work. `close`
knows nothing of them, so a program that uses them must call `disable_mouse`
itself.

### Colour scheme

A terminal that knows mode 2031 can say when its colour scheme changes. Set the
mode to be told, and reset it before the program ends:

```ruby
$stdout.write("\e[?2031h") # tell me about changes
$stdout.write("\e[?996n")  # and what the scheme is now
$stdout.flush

loop do
  case Ratatui::Events.read
  in { type: :color_scheme_changed, scheme: } then apply_theme(scheme) # :dark or :light
  in { type: :key, key: "q" } then break
  else # other events
  end
end

$stdout.write("\e[?2031l")
$stdout.flush
```

`Terminal#close` does not reset the mode. A terminal that does not know these
sequences sends nothing. Windows sends no such event.

Other private sequences from the terminal (`ESC [ ?` or `ESC [ >` up to the
final byte) that have no event are dropped. Typed input can look like one: after
Alt+[ and then `>`, every byte from 0x20 to 0x3F (space, digits and most
punctuation), and the byte that ends the sequence, is taken as part of it
(`Alt+[ > space / h i` gives only `i`).

On Unix, numeric OSC replies (`ESC ] number ;`, one to five digits), DCS
version and status replies (`ESC P > |`, `ESC P 0 $ r`, `ESC P 1 + r` and
the corresponding success/failure forms), and Kitty graphics responses
(`ESC _ G`) are skipped through ST (`ESC \`). OSC also accepts BEL. Their
bodies are not buffered or reported as keys. A new escape sequence or a
control key such as Ctrl+C interrupts a truncated response. Bracketed paste
contents are never interpreted this way.

A standalone Alt+], Alt+P or Alt+_ remains a key when no further bytes are
waiting. If a terminal pauses immediately after one of those two-byte
introducers, the later bytes cannot be distinguished from typing. Conversely,
typing a complete response prefix can hide subsequent text until its
terminator or an interrupting control key.

## Handling multiple event sources

`Events.poll` and `Events.read` release Ruby's global lock while they wait, so
threads that do network, timer or file work keep running. Poll with a timeout
and collect their results between frames:

```ruby
require "ratatui"

results = Thread::Queue.new
terminal = Ratatui::Terminal.new
begin
  worker = Thread.new { sleep 0.2; results << "done" }
  status = "working"
  loop do
    status = results.pop unless results.empty?
    terminal.draw { |frame| frame.render_full("#{status}, q quits") }
    next unless Ratatui::Events.poll(100)
    break if Ratatui::Events.read[:key] == "q"
  end
ensure
  worker&.kill
  terminal.close
end
```

`Thread#raise`, `Thread#kill`, `Timeout` and signals end a wait within about
50 ms. There are limits:

- Without a controlling terminal (after `setsid`, in some containers), when
  `$stdin` is another terminal, or when the input's file descriptor cannot be
  identified at first use (no `/dev/fd`), a half-received key sequence can make a
  wait outlast its timeout.
- With no input, `poll(0)` may wait up to 1 ms.
- A child forked while a thread waits gets no input.
- While one thread waits, another thread's `poll` may answer false for input the
  first is about to take.
- `read` and `poll` block the calling thread as a whole, so under a fiber
  scheduler they stop every fiber on it. There, wait with
  `$stdin.wait_readable(timeout)` and then `read` while `poll(0)` is true. Give
  the wait a timeout, because a resize does not make `$stdin` readable.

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
