# Counter App

This tutorial covers building an interactive counter application. You will learn how to manage application state, respond to keyboard events, and use custom layouts to arrange your UI.

## What you'll build

An app that displays a counter value and allows the user to increment or decrement it with the arrow keys. The layout uses a thick-bordered block with a centered title and instructions.

```
┏━━━━━━━━━━━ Counter App Tutorial ━━━━━━━━━━━┓
┃                                             ┃
┃              Value: 0                       ┃
┃                                             ┃
┡━━ Decrement <Left> Increment <Right> Quit <Q> ━┩
```

## Prerequisites

- Ruby 3.1+ installed
- The `ratatui` gem installed (see [Installation](../installation.md))
- Familiarity with [Hello ratatui](hello-ratatui.md)

## The complete code

```ruby
require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { counter: 0 }

view = lambda do |frame|
  title = Ratatui::Line.new([Ratatui::Span.styled(" Counter App Tutorial ", S.new.add_modifier(:bold))]).centered
  instructions = Ratatui::Line.new([
    Ratatui::Span.raw(" Decrement "),
    Ratatui::Span.styled("<Left>", S.new.fg(:blue).add_modifier(:bold)),
    Ratatui::Span.raw(" Increment "),
    Ratatui::Span.styled("<Right>", S.new.fg(:blue).add_modifier(:bold)),
    Ratatui::Span.raw(" Quit "),
    Ratatui::Span.styled("<Q> ", S.new.fg(:blue).add_modifier(:bold)),
  ]).centered

  block = W::Block.bordered.title(title).title_bottom(instructions).border_type(:thick)
  counter_text = Ratatui::Text.new([Ratatui::Line.new([
    Ratatui::Span.raw("Value: "),
    Ratatui::Span.styled(state[:counter].to_s, S.new.fg(:yellow)),
  ])])
  frame.render_widget(W::Paragraph.new(counter_text).centered.block(block), frame.area)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when :left then state[:counter] -= 1
  when :right then state[:counter] += 1
  end
end

ExampleHelper.run(view: view, handle: handle)
```

Save this as `counter.rb` and run:

```sh
ruby counter.rb
```

Use **Left** and **Right** arrow keys to change the counter. Press **Q** to quit.

## Breaking it down

### Application state

```ruby
state = { counter: 0 }
```

This hash holds the application state — in this case, just the counter value. In the immediate-mode model, the view is always redrawn from this state, so the screen is always consistent with the data.

### Building styled text

The title and instructions use a combination of `Span`, `Line`, and `Text` to compose complex text with colors and modifiers.

```ruby
title = Ratatui::Line.new([Ratatui::Span.styled(" Counter App Tutorial ", S.new.add_modifier(:bold))]).centered
```

This creates a `Line` (a row of text) containing a single bold `Span`, then centers it.

The instructions are more complex:

```ruby
instructions = Ratatui::Line.new([
  Ratatui::Span.raw(" Decrement "),
  Ratatui::Span.styled("<Left>", S.new.fg(:blue).add_modifier(:bold)),
  Ratatui::Span.raw(" Increment "),
  Ratatui::Span.styled("<Right>", S.new.fg(:blue).add_modifier(:bold)),
  Ratatui::Span.raw(" Quit "),
  Ratatui::Span.styled("<Q> ", S.new.fg(:blue).add_modifier(:bold)),
]).centered
```

This mixes unstyled text (`raw`) with styled text (blue bold keys), then centers the whole line.

### The block

```ruby
block = W::Block.bordered.title(title).title_bottom(instructions).border_type(:thick)
```

The `Block` is a container widget that draws a border and optional titles. Here we use:

- `.bordered` — draw a border
- `.title(title)` — place the title at the top
- `.title_bottom(instructions)` — place instructions at the bottom
- `.border_type(:thick)` — use thick border characters (`┏ ━ ┓` etc.)

### The view

```ruby
counter_text = Ratatui::Text.new([Ratatui::Line.new([
  Ratatui::Span.raw("Value: "),
  Ratatui::Span.styled(state[:counter].to_s, S.new.fg(:yellow)),
])])
frame.render_widget(W::Paragraph.new(counter_text).centered.block(block), frame.area)
```

The counter value is rendered as:

1. A `Span` containing the label "Value: " (unstyled)
2. A `Span` containing the counter value in yellow (`fg(:yellow)`)
3. These are combined into a `Line`
4. The line is wrapped in a `Text` (a multi-line piece of content)
5. The `Text` goes into a `Paragraph` (a text widget)
6. The paragraph is centered and placed inside the block
7. The whole thing is rendered to the full screen

### Event handling

```ruby
handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when :left then state[:counter] -= 1
  when :right then state[:counter] += 1
  end
end
```

The **handle** lambda is called once per event. Here we:

1. Ignore non-key events (`next unless event[:type] == :key`)
2. Match on the key symbol (`:left`, `:right`, etc.)
3. Update the state directly

On the next draw cycle, the view will see the updated `state[:counter]` and render the new value.

The default quit behavior (inherited from `ExampleHelper.run`) quits on **Q** or **Esc**.

## Key points

- **Immediate mode**: The view is rebuilt from state every frame. To show different content, change state and the next draw will reflect it.
- **Composition**: Build complex text by composing `Span` → `Line` → `Text` → `Paragraph`.
- **Styling**: Use `Style.new.fg(:color).add_modifier(:bold)` etc. to style text.
- **Event-driven updates**: The handle lambda responds to keyboard input and updates state.
- **Builders**: Widgets like `Block` and `Paragraph` use a fluent builder API — each method returns a configured copy of the widget.

## Running headless

To test with synthetic keyboard events:

```sh
RATATUI_RB_SCRIPT="right,right,left,left,q" ruby counter.rb
```

This simulates pressing Right twice, Left twice, then Q, then renders the final frame.

## See also

- [Rendering](../concepts/rendering.md) — the draw loop and immediate-mode rendering
- [Event Handling](../concepts/event-handling.md) — keyboard and mouse input
- [Widgets](../concepts/widgets.md) — available widgets and their configuration
- [Layout](../concepts/layout.md) — dividing the screen into regions
- [JSON Editor tutorial](json-editor.md) — multi-screen applications and state machines
