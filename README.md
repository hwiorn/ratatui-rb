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
gem install ./ratatui-rb-0.3.0.gem
ruby -rratatui -e 'puts Ratatui.native_version'
```

For the published gem, use `gem install ratatui-rb` or add
`gem "ratatui-rb", "~> 0.2.1"` to your Gemfile and run `bundle install`.

## Your first screen

Run this in a terminal. Press any key to quit. The screen redraws on resize,
and `ensure` restores the terminal even if the block raises.

```ruby
require "ratatui"

message = Ratatui::Widgets::Paragraph.new("Hello, Ruby! Press any key to exit.")
terminal = Ratatui::Terminal.new
begin
  loop do
    terminal.draw { |frame| frame.render_widget(message, frame.area) }
    break if Ratatui::Events.read[:type] == :key
  end
ensure
  terminal.close
end
```

Use `frame.area` inside `draw`. A frame is valid only during its block.
Calling `size`, `buffer`, `clear`, cursor methods, `close` or another `draw` on
the same terminal inside that block raises `RuntimeError`.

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

## Large collections (0.3.0 development build)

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
