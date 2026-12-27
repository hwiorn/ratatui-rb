# Ratatui for Ruby

Build terminal interfaces in Ruby with native [Ratatui](https://ratatui.rs)
widgets, layout and styling. The extension uses Magnus to bind Ratatui 0.30.1
directly. It needs neither a separate Ruby TUI framework nor an external process.

![Ratatui demo showing live gauges, event lists, a bar graph and a scatter plot](docs/assets/ratatui-terminal.png)

Captured from [the Ruby demo](examples/apps/demo.rb) in a 108 × 32 terminal.
Run `ruby examples/apps/demo.rb` after compiling the extension.

## Installation

The **gem name** is `ratatui-rb`; the **require path** is `ratatui`.
Matching binary gems install without Rust. For other targets, use the source gem.
The source gem compiles during installation. You need Ruby 3.1+ with development
headers, Rust 1.88+ with Cargo, and a C toolchain.

From a checkout:

```sh
gem build ratatui-rb.gemspec --strict
gem install ./ratatui-rb-0.5.0.gem
ruby -rratatui -e 'puts Ratatui.native_version'
```

For the published gem, use `gem install ratatui-rb` or add
`gem "ratatui-rb", "~> 0.5.0"` to your Gemfile and run `bundle install`.

## Your first screen

Run this in a terminal. Press any key to quit. The screen redraws on resize,
and `ensure` restores the terminal even if the block raises.

```ruby
require "ratatui"

message = Ratatui::Widgets::Paragraph.new("Hello, Ruby! Press any key to exit.")
terminal = Ratatui::Terminal.new
begin
  loop do
    terminal.draw { |frame| frame.render_full(message) }
    break if Ratatui::Events.read[:type] == :key
  end
ensure
  terminal.close
end
```

Use `frame.area` inside `draw`. A frame is valid only during its block.
Calling `size`, `buffer`, `clear`, cursor methods, `close` or another `draw` on
the same terminal inside that block raises `RuntimeError`.

A terminal belongs to the process that opened it: in a forked child, `close`
and exiting leave it alone.

## Headless example

```ruby
require "ratatui"

terminal = Ratatui::Terminal.test(5, 1)
begin
  terminal.draw do |frame|
    frame.render_widget(Ratatui::Widgets::Paragraph.new("Hello"), frame.area)
  end
  puts terminal.lines.first
  # On 0.3.0, use terminal.line(0) or terminal.cell(0, 0) for a partial snapshot.
ensure
  terminal.close
end
```

This prints `Hello` without a TTY. Read the buffer once per frame: each call
returns a snapshot, not a live view.

## Large collections (0.3.0)

Pass plain strings to a list and cell arrays to a table. Mix in styled
`ListItem` or `Row` objects only where needed. Build widgets once, then
reuse them as the selection changes.

```ruby
require "ratatui"

widgets = Ratatui::Widgets
list = widgets::List.new(["서울", "Busan"])
table = widgets::Table.new([["서울", "1"], ["Busan", "2"]],
                           [Ratatui::Constraint.length(12), Ratatui::Constraint.length(4)])
state = widgets::TableState.new
state.select(1)
state.offset = 1
```

`ListState#offset=` and `TableState#offset=` set the first visible item
or row, not the selection. Use them for large jumps when you know the
viewport. Otherwise call `select` alone and let Ratatui adjust the offset.
Reset a reused standalone buffer before redrawing a whole screen.

## Input, frames and images (0.4.0)

All of this is opt-in. A program that uses none of it sends the terminal the
same bytes as before.

### Paste and Shift+Enter

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  terminal.enable_bracketed_paste
  terminal.enable_keyboard_enhancement # false if the terminal cannot
  typed = +""
  loop do
    terminal.draw { |frame| frame.render_full(typed) }
    event = Ratatui::Events.read
    case event[:type]
    when :paste then typed << event[:text]
    when :key
      next if event[:kind] == :release
      break if event[:key] == "q"

      typed << "\n" if event[:key] == :enter && event[:modifiers].include?(:shift)
    end
  end
ensure
  terminal.close
end
```

Pasted text arrives whole, as one `:paste` event. With keyboard enhancement,
Shift+Enter is told apart from Enter and keys also report `:repeat` and
`:release`, so skip releases when counting key presses. `close` turns both modes
off; `disable_bracketed_paste` and `disable_keyboard_enhancement` do so earlier.
On Windows pasted text arrives as keys, `enable_keyboard_enhancement` returns
false, and releases are reported anyway. See
[event handling](docs/concepts/event-handling.md) for the limits.

On Unix, interrupted CSI and SS3 reports give way to a new control key or
UTF-8 character. Invalid keyboard bytes are discarded, not converted to
commands. Bracketed pastes remain a single event, with invalid UTF-8 replaced
by U+FFFD. On Unix, paste payloads larger than 8 MiB are discarded through
the closing marker, not replayed as keys. CSI reports are limited to 256
bytes. The keyboard capability check shares a two-second budget across both
replies and preserves user input in arrival order.

When a grapheme spans styles in `Line.new` or `push_span`, its first character
determines the style for the whole grapheme. The text is not normalized;
`line.spans` can contain an empty span where a continuation moved to the left.

### Screen and allocation limits

`Buffer.empty`, `Buffer.filled`, `Buffer#resize` and `Terminal.test` raise
`RangeError` above 1,048,576 cells. A fill also rejects more than 64 MiB of
repeated symbol bytes. Failed resizes leave the previous buffer intact.
A real terminal larger than the cell limit raises `RuntimeError` on opening
or drawing; reduce the window size before retrying. These are per-operation
bounds, not a total memory limit for an application.

### Surviving a killed terminal application

From a separate Ruby launcher on a Unix terminal, before opening any terminal:

```ruby
require "ratatui"
status = Ratatui::Terminal.supervise(RbConfig.ruby, "app.rb")
exit(status.exitstatus || 128 + status.termsig)
```

The parent waits for the child and restores the original console settings.
On failure or changed echo it also ends synchronized drawing, disables mouse
and paste reporting, leaves the alternate screen and shows the cursor.
It resumes suspended tty output. If the output queue still has no space,
the display reset is best-effort: shell settings take priority over waiting
for another process to read the screen updates.
Keep using `ensure` and `close` in the child. The launcher cannot recover if
the OS kills both processes or the terminal disconnects. It does not pop an
unknown keyboard enhancement stack. Run it from a normal shell, not a nested
TUI. Interrupts to the waiting Ruby thread are deferred until the child exits.

### Waiting for input while other threads run

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  ticks = 0
  ticker = Thread.new { loop { ticks += 1; sleep 0.05 } }
  loop do
    terminal.draw { |frame| frame.render_full("#{ticks} ticks, q quits") }
    next unless Ratatui::Events.poll(100)
    break if Ratatui::Events.read[:key] == "q"
  end
ensure
  ticker&.kill
  terminal.close
end
```

`Events.poll` and `Events.read` let other Ruby threads run while they wait, and
`Thread#raise`, `Thread#kill`, `Timeout` and signals end a wait within about
50 ms. Without a controlling terminal, or when `$stdin` is another terminal, a
half-received key sequence can make a wait outlast its timeout. A child forked
while a thread waits gets no input.

### Mouse

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  terminal.enable_mouse(motion: :drag)
  status = "click somewhere, q quits"
  loop do
    terminal.draw { |frame| frame.render_full(status) }
    event = Ratatui::Events.read
    break if event[:key] == "q"
    next unless event[:type] == :mouse && event[:action] == :down

    status = "column #{event[:column]}, row #{event[:row]}"
  end
ensure
  terminal.close
end
```

`motion: :drag` reports presses, releases, drags and the wheel; `motion: :all`
adds movement without a button. `close` turns the mouse off, as `disable_mouse`
does earlier. With the mouse on, `close` also discards input not yet read, so
that late mouse reports do not show up in your shell. It waits up to 0.8 s for
the terminal to answer, while other threads run; a terminal that answers later
than that puts its answer into your shell.
With another thread blocked in `Events.read`, `close` often waits the full 0.8 s,
and over a slow link a report that arrives in two parts more than 10 ms apart
can cost typed keys, up to the next `m` or `M`, after a reopen in the same
process.

### Colour scheme (0.4.1)

With mode 2031 set (`$stdout.write("\e[?2031h")`), a terminal that knows it says
when its colour scheme changes, and `Events.read` returns
`{ type: :color_scheme_changed, scheme: :dark }` or `scheme: :light`. See
[event handling](docs/concepts/event-handling.md#colour-scheme). Not on Windows.

Before 0.4.1 such a report, or another `ESC [ ?` answer of the terminal that the
input reader did not know, swallowed the keys typed after it, Ctrl+C included.
The gem is built with the patched crossterm in `crates/crossterm`.

### Waiting Esc presses (0.4.2)

Esc pressed several times while the program is busy now reads as that many `:esc`
keys, and an arrow after Esc stays an arrow. Before, two Esc bytes gave one Esc.
See [event handling](docs/concepts/event-handling.md#key-events). Not on Windows.

### Synchronized drawing

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
begin
  terminal.draw(synchronized: true) { |frame| frame.render_full("No tearing") }
ensure
  terminal.close
end
```

A terminal that supports synchronized output shows the frame at once; others
ignore the request. The old screen stays visible while the block runs.

### Reading and restyling cells

```ruby
require "ratatui"

terminal = Ratatui::Terminal.test(11, 1)
terminal.draw do |frame|
  frame.render_full("hello world")
  yellow = Ratatui::Style.new.fg(:yellow)
  11.times do |x|
    frame.set_cell_style(x, 0, yellow) if frame.cell(x, 0).symbol == "o"
  end
end
puts terminal.line(0)
puts terminal.cell(4, 0).style.fg
```

Inside `draw`, `frame.cell(x, y)` returns what has been drawn there, or nil
outside the area. `set_cell_style` changes the style and keeps the character; it
raises `ArgumentError` outside the area. The second half of a wide character
reads as `" "`, and restyling it restyles the whole character.

### Fitting an image

```ruby
require "ratatui"

image = Ratatui::ImageData.fit(
  File.binread("photo.png"),
  max_width: 2000, max_height: 2000, max_bytes: 4_718_592,
  formats: %w[image/png image/jpeg image/gif image/webp]
)
puts "#{image.original_width}x#{image.original_height} to " \
     "#{image.width}x#{image.height} #{image.mime_type}, #{image.data.bytesize} bytes"
```

`ImageData.fit` takes PNG, JPEG, GIF, WebP or BMP bytes. An image within the
limits comes back byte for byte; otherwise it is resized or encoded again as PNG
or JPEG, until its base64 form is shorter than `max_bytes`. `formats:` lists the
types you can use; leave it out to accept any. Encoding again applies the EXIF
rotation of JPEG and WebP, drops colour profiles and keeps only the first frame
of an animation. JPEG output has no transparency.

It raises `Ratatui::ImageData::Error` for data it cannot decode, for images over
150 megapixels or needing too much memory to decode (512 MiB of pixels, or 1 GiB
for a JPEG in several scans), and when nothing is small enough. Large photos can
need about 1 GB of memory for a moment. Other threads keep running, and an
interrupt takes effect between attempts.

## Explore

- [Installation and troubleshooting](docs/installation.md)
- [Getting started](docs/getting-started.md) · [Guides and recipes](docs/README.md)
- [Runnable examples](examples/) · [RBS signatures](sig/)

## Types and completion

Both source and binary gems carry [RBS declarations](sig/ratatui.rbs).
In an RBS-aware editor, include the installed gem's `sig/` directory in the
language server's signature paths. For Steep, add
`signature File.join(Gem::Specification.find_by_name("ratatui-rb").full_gem_path, "sig")`
inside your target when the signatures are not already loaded.
`Terminal#draw` yields a typed `Frame`; stateful calls pair lists, tables and
scrollbars with their respective state classes. Since 0.2.0,
`terminal.buffer.lines` returns an array of cell-symbol rows, including padding.

## Native builds

Run **Actions → Native gems → Run workflow** or push a version tag.
Download the matching `gem-<platform>` artifact from a successful run,
unzip it and run `gem install --local ./<filename>.gem`. Each contains
CRuby 3.1–3.4 and 4.0 extensions. Targets are Linux glibc (x86_64, aarch64),
macOS (Intel, Apple Silicon) and Windows x64 UCRT. Other targets need the
source gem. For debugging, use the matching `symbols-<platform>-<ruby>`
artifact from the same run (dSYM on macOS, .debug elsewhere).
These builds do not publish to RubyGems.

## Development

```sh
bundle install
bundle exec rake          # compile the extension and run RSpec
bundle exec ruby examples/tutorials/hello_ratatui.rb
```

## Profiling

In 0.3.0, use `frame.render_full(widget)` or `frame.render_full(widget, state)`
to draw over the current frame without allocating a Ruby `Rect`. Keep using
`render_widget` and `render_stateful_widget` for subregions.

In 0.3.0, an integer in layout constraints or table widths means a fixed
length in cells (0–65,535). For example, `Ratatui::Layout.horizontal([12, Ratatui::Constraint.fill(1)])`
reserves 12 columns and lets the second pane fill the rest.

After compiling, run on the same machine and Ruby build:

```sh
ruby -Ilib benchmark/profile.rb > baseline.json
# Rebuild the extension after making a change.
ruby -Ilib benchmark/profile.rb baseline.json > current.json
# Class, microseconds/draw, Ruby objects/draw, output digest (30x16 test terminal).
ruby -Ilib benchmark/frames.rb explicit
ruby -Ilib benchmark/frames.rb full
# Element styling: case, ns/op, Ruby objects/op (includes fresh style construction).
ruby -Ilib benchmark/elements.rb
# Snapshot exports: case, microseconds/op, shallow Ruby array bytes.
ruby -Ilib benchmark/arrays.rb
# Build 64 fixed lengths: microseconds/op and Ruby objects/op, excluding layout solving.
ruby -Ilib benchmark/lengths.rb
# 200x60 test terminal: single-cell and single-row reads (µs/op, Ruby objects/op).
ruby -Ilib benchmark/snapshots.rb
# 1,000 calendar events and 100,000 sparkline values: microseconds/redraw and output digest.
ruby -Ilib benchmark/redraw.rb
# Retain 64 selections over 10,000 titles or build 10,000 bars (0.3.0).
# Compose 10,000 strings directly or wrap each in Span.raw / Line.raw first.
for kind in line text; do
  ruby -Ilib benchmark/compose.rb "$kind" wrapped
  ruby -Ilib benchmark/compose.rb "$kind" direct
done
ruby -Ilib benchmark/builders.rb tabs
for kind in chart group; do
  ruby -Ilib benchmark/builders.rb "$kind" wrapped
  ruby -Ilib benchmark/builders.rb "$kind" direct
done
ruby -Ilib benchmark/reuse.rb
# Compare equivalent 10,000-row inputs in separate processes.
for kind in list table; do
  ruby -Ilib benchmark/collections.rb "$kind" wrapped
  ruby -Ilib benchmark/collections.rb "$kind" direct
done
# Measure 64 retained scroll positions on a 10,000-line paragraph.
# Use /usr/bin/time -v on Linux instead of -l (macOS).
/usr/bin/time -l ruby -Ilib benchmark/scroll.rb
# Derive 64 viewports over 100,000 points. Timing excludes input and rendering.
/usr/bin/time -l ruby -Ilib benchmark/chart.rb chart
/usr/bin/time -l ruby -Ilib benchmark/chart.rb series # 1,000 named series
/usr/bin/time -l ruby -Ilib benchmark/chart.rb canvas
```

The table on stderr ranks headless workloads by p95. Each sample averages
10 operations; p50 and p95 use 31 samples after warmup. Ruby objects/op
excludes Rust allocations. A p50 ratio below 1 is faster. Recheck noisy
results before drawing conclusions. Different outputs invalidate comparison.
The suite measures rendering, not terminal I/O. Use `terminal.lines` on the
development branch for a text snapshot of a test terminal without cloning
the complete styled buffer; use `terminal.buffer` when you need styles.

## License

[MIT](LICENSE) © 2026 Tim Lee.

The native gems also hold compiled Rust crates; [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES)
has their notices. `ruby script/third_party_licenses.rb` makes it again after
`Cargo.lock` changes.
