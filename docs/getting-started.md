# Getting Started

This walks through a minimal `ratatui-rb` program so you can see the core pieces
— the `Terminal`, the `draw` loop, a widget, and event handling — before diving
into the [concepts](concepts/rendering.md).

If you have not installed the gem yet, see [Installation](installation.md).

## Hello, ratatui-rb

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new # raw mode + alternate screen

loop do
  terminal.draw do |frame|
    paragraph = Ratatui::Widgets::Paragraph.new("Hello, ratatui-rb! (press q to quit)")
                  .block(Ratatui::Widgets::Block.bordered.title("Greeting"))
    frame.render_widget(paragraph, frame.area)
  end

  break if Ratatui::Events.poll(250) &&
           (event = Ratatui::Events.read) &&
           event[:type] == :key && event[:key] == "q"
ensure
  terminal.close # restore the terminal
end
```

Run it with plain Ruby:

```sh
ruby hello.rb
```

## The pieces

- **`Ratatui::Terminal`** owns the backend and the screen. `Terminal.new` puts
  the real terminal into raw mode and switches to the alternate screen;
  `terminal.close` restores it. For tests, `Terminal.test(width, height)` uses a
  headless backend you can inspect — see [Backends](concepts/backends.md).

- **`terminal.draw { |frame| ... }`** renders one frame. ratatui is
  *immediate-mode*: you redraw the whole UI from your application state every
  frame rather than mutating retained widgets. See [Rendering](concepts/rendering.md).

- **`frame.area`** is the full `Rect` of the screen. Split it into regions with
  [Layout](concepts/layout.md), then `frame.render_widget(widget, rect)` (or
  `frame.render_stateful_widget(widget, rect, state)`) to draw into each region.

- **Widgets** live under `Ratatui::Widgets::` — `Paragraph`, `Block`, `List`,
  `Table`, `Gauge`, `Chart`, and more. They are immutable builders: each setter
  returns a new, configured widget. See [Widgets](concepts/widgets.md).

- **`Ratatui::Events`** reads input: `Events.poll(timeout_ms)` waits for an
  event, `Events.read` returns it as a Hash (`{ type: :key, key: "q", ... }`).
  See [Event Handling](concepts/event-handling.md).

## A small layout

Most apps split the screen and render several widgets. `Layout` turns a `Rect`
into sub-rectangles according to a list of `Constraint`s:

```ruby
terminal.draw do |frame|
  top, body = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(3), Ratatui::Constraint.min(0)]
  ).split(frame.area)

  frame.render_widget(
    Ratatui::Widgets::Paragraph.new("Title").block(Ratatui::Widgets::Block.bordered),
    top
  )
  frame.render_widget(Ratatui::Widgets::Paragraph.new("Body"), body)
end
```

From here, read [Rendering](concepts/rendering.md) to understand the draw loop,
or jump into the [Counter App tutorial](tutorials/counter-app.md).
